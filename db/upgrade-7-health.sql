-- db/upgrade-7-health.sql - for the live database only: health at a glance
-- (2026-11-30).
--   1. New: dame_health_site (IT: the whole site) and dame_health_space (a
--      space admin: his space), with one helper. They read only: counts and
--      states, no saved record, no email.
--   2. Two sentences reworded: a refusal now says "field" where it said
--      "column", and no longer says that tables are made under Data.
-- No table is changed and no data is touched.
-- Serves: contracts 3 (Access), 7 (Audit).
-- Must not change: only for the live database; a new database gets this from
-- db/install.sql. It can be run twice without harm.
--
-- Before this file: db/upgrade-1-shares.sql to db/upgrade-6-records.sql must
-- have run. This file says so if they have not.
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows. The last result says no until db/upgrade-8-keepers.sql has run too.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regprocedure('public.dame_data_rows(text,text,text,jsonb,boolean)') is null then
    raise exception 'Run db/upgrade-1-shares.sql to db/upgrade-6-records.sql first, in number order, then this file.';
  end if;
end $$;

create or replace function core.health_space_json(p_space text) returns jsonb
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
      'shared_with', (select count(*) from core.tool_shares h where h.space = p_space and h.tool = t.id));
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

create or replace function public.dame_health_space(p_space text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_space(p_space);
begin
  return core.health_space_json(p_space) || pg_catalog.jsonb_build_object('checked_at', pg_catalog.now());
end $$;

create or replace function public.dame_health_site() returns jsonb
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

create or replace function core.table_def(p_space text, p_tool text, p_table text) returns core.tool_tables
language plpgsql stable set search_path = '' as $$
declare
  v_def core.tool_tables;
begin
  if core.name_ok(p_table) then
    select * into v_def from core.tool_tables t where t.space = p_space and t.tool = p_tool and t.name = p_table;
  end if;
  if v_def.name is null then
    perform core.fail('bad_request', 'This tool has no table named ' || coalesce(pg_catalog.left(p_table, 50), '(none)') || '. Its tables: '
      || coalesce((select pg_catalog.string_agg(t.name, ', ' order by t.name) from core.tool_tables t where t.space = p_space and t.tool = p_tool), 'none yet')
      || '. A table comes from the tool''s page: its manager brings a page that lists it, under Build.', 400);
  end if;
  return v_def;
end $$;

create or replace function core.row_clean(p_columns jsonb, p_in jsonb) returns jsonb
language plpgsql volatile set search_path = '' as $$
declare
  v_out  jsonb := '{}'::jsonb;
  v_key  text;
  v_val  jsonb;
  v_col  jsonb;
  v_kind text;
  v_text text;
  v_ok   boolean;
begin
  if p_in is null or pg_catalog.jsonb_typeof(p_in) <> 'object' then
    perform core.fail('bad_request', 'A row is given as { "column": value }.', 400);
  end if;
  if pg_catalog.length(p_in::text) > 300000 then
    perform core.fail('bad_request', 'This row is too large to save.', 400);
  end if;
  for v_key, v_val in select * from pg_catalog.jsonb_each(p_in) loop
    if core.is_standard_column(v_key) then
      continue;
    end if;
    select c into v_col from pg_catalog.jsonb_array_elements(p_columns) c where c ->> 'name' = v_key;
    if v_col is null then
      -- The name the column had before it was renamed: taken as the column, unless the new name was sent too.
      select c into v_col from pg_catalog.jsonb_array_elements(p_columns) c where c ->> 'was' = v_key;
      if v_col is not null then
        if p_in ? (v_col ->> 'name') then
          continue;
        end if;
        v_key := v_col ->> 'name';
      end if;
    end if;
    if v_col is null then
      perform core.fail('bad_request', 'This table has no field named ' || pg_catalog.left(v_key, 50) || '. Its fields: '
        || (select pg_catalog.string_agg(c ->> 'name', ', ') from pg_catalog.jsonb_array_elements(p_columns) c) || '.', 400);
    end if;
    v_kind := pg_catalog.jsonb_typeof(v_val);
    if v_kind = 'null' then
      v_out := v_out || pg_catalog.jsonb_build_object(v_key, null);
      continue;
    end if;
    v_text := v_val #>> '{}';
    case v_col ->> 'type'
      when 'text' then v_ok := v_kind = 'string' and pg_catalog.length(v_text) <= 1000;
      when 'longtext' then v_ok := v_kind = 'string' and pg_catalog.length(v_text) <= 20000;
      when 'number' then v_ok := v_kind = 'number';
      when 'bool' then v_ok := v_kind = 'boolean';
      when 'choice' then v_ok := v_kind = 'string' and (v_col -> 'choices') ? v_text;
      when 'json' then v_ok := pg_catalog.length(v_val::text) <= 100000;
      when 'date' then
        v_ok := v_kind = 'string' and v_text ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$';
        if v_ok then
          begin
            perform v_text::date;
          exception when others then
            v_ok := false;
          end;
        end if;
      when 'person' then
        v_ok := v_kind = 'string' and v_text ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                and exists (select 1 from core.profiles p where p.id = v_text::uuid);
      else v_ok := false;
    end case;
    if not v_ok then
      perform core.fail('bad_request', 'The value for ' || v_key || ' does not fit. It must be ' || case v_col ->> 'type'
        when 'text' then 'text of at most 1000 characters'
        when 'longtext' then 'text of at most 20000 characters'
        when 'number' then 'a number'
        when 'bool' then 'true or false'
        when 'date' then 'a date written as 2026-12-31'
        when 'choice' then 'one of: ' || (select pg_catalog.string_agg(x, ', ') from pg_catalog.jsonb_array_elements_text(v_col -> 'choices') x)
        when 'person' then 'the id of a person on this site'
        else 'smaller' end || '.', 400);
    end if;
    v_out := v_out || pg_catalog.jsonb_build_object(v_key, v_val);
  end loop;
  return v_out;
end $$;

do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('dame_health_site', 'dame_health_space')
  loop
    execute pg_catalog.format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute pg_catalog.format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;

commit;

-- Must show no rows.
select * from core.security_check();

-- Must say yes (the question of db/check.sql).
select case when t.fingerprint = '02ef8fdd3164c6c35fb4ae8514515dec' then 'yes' else 'no' end as final_version,
       t.fingerprint, '02ef8fdd3164c6c35fb4ae8514515dec' as expected, t.parts
  from (select pg_catalog.md5(pg_catalog.string_agg(x, '|' order by x)) as fingerprint, pg_catalog.count(*) as parts
          from (select 'f ' || n.nspname || '.' || p.proname || '(' || pg_catalog.pg_get_function_identity_arguments(p.oid) || ')' as x
                  from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'core' or (n.nspname = 'public' and p.proname like 'dame\_%')
                union all
                select 'c ' || c.relname || '.' || a.attname || ' ' || pg_catalog.format_type(a.atttypid, a.atttypmod)
                  from pg_catalog.pg_attribute a join pg_catalog.pg_class c on c.oid = a.attrelid
                  join pg_catalog.pg_namespace n on n.oid = c.relnamespace
                 where n.nspname = 'core' and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped
                union all
                select 's ' || s.key from core.settings s) parts) t;
