-- db/08_health.sql - health at a glance: for IT the whole site, for a space
-- admin his space.
-- Counts and states only: how many people, spaces, tools, records; what is
-- live, what waits, what is near its limit; whether the security check finds
-- anything. No saved record, no email and no setting is given out here.
-- Serves: contract 3 (Access: IT sees the site, a space admin his space),
-- contract 7 (Audit: read, never written by these functions).
-- Must not change: these functions read only. What to make of the numbers
-- ("look at this") is said by the pages, in words; the numbers come from here.
-- How to run: as part of db/install.sql (psql), or pasted in number
-- order. Only into an empty database; see db/README.md.

-- One space as health sees it: its tools with their state and their records,
-- what the space uses of its limits, its people.
create function core.health_space_json(p_space text) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  l        record := core.quota_limits(p_space);
  v_space  core.spaces;
  v_tools  jsonb := '[]'::jsonb;
  t        core.tools;
  x        core.tool_tables;
  v_n      bigint;
  v_last   timestamptz;
  v_rows   bigint;
  v_saved  timestamptz;
begin
  select * into v_space from core.spaces s where s.id = p_space;
  for t in select * from core.tools y where y.space = p_space order by y.name loop
    v_rows := 0;
    v_saved := null;
    for x in select * from core.tool_tables y where y.space = p_space and y.tool = t.id loop
      execute pg_catalog.format('select count(*), max(updated_at) from %I.%I', core.tool_schema(p_space, t.id, false), x.name) into v_n, v_last;
      v_rows := v_rows + v_n;
      if v_last is not null and (v_saved is null or v_last > v_saved) then
        v_saved := v_last;
      end if;
    end loop;
    v_tools := v_tools || pg_catalog.jsonb_build_object(
      'id', t.id, 'name', t.name, 'icon', t.icon, 'active', t.active, 'created_at', t.created_at,
      'live', t.live_version, 'preview', t.preview_version,
      'live_at', (select v.sealed_at from core.tool_versions v where v.space = p_space and v.tool = t.id and v.version = t.live_version),
      'preview_at', (select v.sealed_at from core.tool_versions v where v.space = p_space and v.tool = t.id and v.version = t.preview_version),
      'versions', (select count(*) from core.tool_versions v where v.space = p_space and v.tool = t.id and v.state = 'ready'),
      -- Was the live version uploaded since the site records what a page uses? Without it nothing of the tool can be retired.
      'recorded', (select v.tables is not null from core.tool_versions v where v.space = p_space and v.tool = t.id and v.version = t.live_version),
      'tables', (select count(*) from core.tool_tables y where y.space = p_space and y.tool = t.id and y.retired_at is null),
      'retired', (select count(*) from core.tool_tables y where y.space = p_space and y.tool = t.id and y.retired_at is not null)
               + (select count(*) from core.tool_tables y, pg_catalog.jsonb_array_elements(y.columns) c where y.space = p_space and y.tool = t.id and c ? 'retired'),
      'records', v_rows, 'last_saved', v_saved,
      'managers', (select count(*) from core.tool_managers m where m.space = p_space and m.tool = t.id),
      'shared_with', (select count(*) from core.tool_shares h where h.space = p_space and h.tool = t.id),
      -- The guard (10_guard.sql): paused or not, where the live and the preview version stand with the check, recent reports.
      'guard', core.guard_tool_json(p_space, t.id));
  end loop;
  return pg_catalog.jsonb_build_object(
    'space', p_space, 'name', v_space.name, 'icon', v_space.icon, 'colour', v_space.colour, 'active', v_space.active,
    'admins', (select count(*) from core.space_admins a join core.profiles p on p.id = a.user_id where a.space = p_space and p.status = 'active'),
    'members', (select count(*) from core.space_members m join core.profiles p on p.id = m.user_id where m.space = p_space and p.status = 'active'),
    'rows_used', coalesce((select q.rows_used from core.space_quotas q where q.space = p_space), 0),
    'max_rows', l.max_rows, 'max_tools', l.max_tools,
    'request_open', exists (select 1 from core.quota_requests r where r.space = p_space and r.status = 'open'),
    'shared_in', (select count(*) from core.tool_shares h where h.with_space = p_space),
    'last_change', (select max(a.at) from core.audit a where a.space = p_space),
    'tools', v_tools);
end $$;

-- A space's health, for its admins (and IT, which acts as admin of every space).
create function public.dame_health_space(p_space text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_space(p_space);
begin
  return core.health_space_json(p_space) || pg_catalog.jsonb_build_object('checked_at', pg_catalog.now());
end $$;

-- The whole site's health, for IT: people, every space, the security check,
-- what happened lately.
create function public.dame_health_site() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_it();
begin
  return pg_catalog.jsonb_build_object(
    'checked_at', pg_catalog.now(),
    'security', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('problem', c.problem, 'object', c.object))
                            from (select * from core.security_check() limit 20) c), '[]'::jsonb),
    'people', pg_catalog.jsonb_build_object(
      'active', (select count(*) from core.profiles p where p.status = 'active'),
      'pending', (select count(*) from core.profiles p where p.status = 'pending'),
      'disabled', (select count(*) from core.profiles p where p.status = 'disabled'),
      'it_admins', (select count(*) from core.profiles p where p.is_it),
      'temp_waiting', (select count(*) from core.profiles p where p.must_change and p.status = 'active'),
      'temp_expired', (select count(*) from core.profiles p where p.must_change and p.status = 'active'
                          and p.temp_set_at < pg_catalog.now() - interval '7 days'),
      'signed_in_7d', (select count(distinct a.actor) from core.audit a
                        where a.action = 'user.signed_in' and a.at > pg_catalog.now() - interval '7 days')),
    'requests_open', (select count(*) from core.quota_requests r where r.status = 'open'),
    'guard', pg_catalog.jsonb_build_object(
      'rules', core.guard_rules_version(),
      'changes', (select s.value::integer from core.settings s where s.key = 'guard_changes'),
      'harms', (select s.value::integer from core.settings s where s.key = 'guard_harms'),
      'paused', (select count(*) from core.tools t where t.paused_at is not null),
      'refused_7d', (select count(*) from core.audit a where a.action = 'version.check_refused' and a.at > pg_catalog.now() - interval '7 days'),
      'cuts_7d', (select count(*) from core.audit a where a.action = 'tool.cut' and a.at > pg_catalog.now() - interval '7 days')),
    'audit', pg_catalog.jsonb_build_object(
      'last_24h', (select count(*) from core.audit a where a.at > pg_catalog.now() - interval '24 hours'),
      'last_7d', (select count(*) from core.audit a where a.at > pg_catalog.now() - interval '7 days'),
      'uploads_7d', (select count(*) from core.audit a where a.action = 'version.uploaded' and a.at > pg_catalog.now() - interval '7 days'),
      'live_7d', (select count(*) from core.audit a where a.action in ('version.made_live', 'version.rolled_back') and a.at > pg_catalog.now() - interval '7 days'),
      'exports_7d', (select count(*) from core.audit a where a.action = 'data.exported' and a.at > pg_catalog.now() - interval '7 days'),
      'last_at', (select max(a.at) from core.audit a)),
    'spaces', coalesce((select pg_catalog.jsonb_agg(core.health_space_json(s.id) order by s.name)
                          from (select y.id, y.name from core.spaces y order by y.name limit 300) s), '[]'::jsonb));
end $$;
