-- db/upgrade-1-shares.sql (was db/upgrade.sql) - brings the live database (the version with Relay) to the
-- final version in db/: Relay is taken out and a tool can be shared with a
-- second space. It works whether or not the upgrades of the two deliveries
-- before (shortcuts; need to know in Relay) were run.
--   1. Shortcuts, if they are not there yet.
--   2. Relay is removed: its four tables and all its functions. THIS DELETES
--      the Relay flows and items (sample data of the demo). Nothing else is
--      deleted: people, spaces, tools, uploaded pages and rows all stay.
--      Relay itself is kept in the repository on the branch relay-parked.
--   3. Shared tools: one new table (core.tool_shares), one new access rule
--      (core.share_rank), two new functions, five functions that now know
--      about shares.
-- Serves: contracts 2 (Structure), 3 (Access), 7 (Audit).
-- Must not change: only for the live database; never for a new database
-- (db/install.sql has it). After it, run db/upgrade-2-fields.sql and db/upgrade-3-retire.sql: only then db/check.sql says yes.
--
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows. The last result says no until db/upgrade-2-fields.sql and db/upgrade-3-retire.sql have run too.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regclass('core.tool_shares') is not null then
    raise exception 'This upgrade was already run. db/check.sql says whether the database is final.';
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 1. Shortcuts (an earlier delivery), only if missing
-- ---------------------------------------------------------------------------
do $$
begin
  if pg_catalog.to_regclass('core.shortcuts') is null then
    execute $sql$
create table core.shortcuts (
  user_id   uuid not null references core.profiles (id),
  space     text not null,
  tool      text not null,
  added_at  timestamptz not null default pg_catalog.now(),
  primary key (user_id, space, tool),
  foreign key (space, tool) references core.tools (space, id) on delete cascade
);
    $sql$;
    alter table core.shortcuts enable row level security;
    alter table core.shortcuts force row level security;
    revoke all on table core.shortcuts from public, anon, authenticated;
  end if;
end $$;

-- SHORTCUTS-BEGIN
-- The caller's shortcuts, oldest first. A tool he can no longer open is left out.
create or replace function public.dame_shortcuts_list() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_user();
begin
  return (select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
            'space', t.space, 'space_name', sp.name, 'id', t.id, 'name', t.name,
            'icon', t.icon, 'colour', t.colour) order by s.added_at, t.name), '[]'::jsonb)
            from core.shortcuts s
            join core.tools t on t.space = s.space and t.id = s.tool
            join core.spaces sp on sp.id = t.space
           where s.user_id = v_uid and core.tool_level(v_uid, t.space, t.id) is not null);
end $$;

-- Pins a tool to the caller's hub, or takes the pin away. Only a tool he can open; at most 12.
create or replace function public.dame_shortcut_set(p_space text, p_tool text, p_on boolean) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_user();
begin
  if p_on is null then
    perform core.fail('bad_request', 'Pin or unpin?', 400);
  end if;
  if not p_on then
    delete from core.shortcuts where user_id = v_uid and space = p_space and tool = p_tool;
    return pg_catalog.jsonb_build_object('on', false);
  end if;
  if not core.has_tool(v_uid, p_space, p_tool, 'read') then
    perform core.fail('not_allowed', 'You do not have this tool. Ask its manager.');
  end if;
  if (select count(*) from core.shortcuts s where s.user_id = v_uid) >= 12
     and not exists (select 1 from core.shortcuts s where s.user_id = v_uid and s.space = p_space and s.tool = p_tool) then
    perform core.fail('quota_full', 'You have 12 shortcuts. Take one away first.', 400);
  end if;
  insert into core.shortcuts (user_id, space, tool) values (v_uid, p_space, p_tool) on conflict do nothing;
  return pg_catalog.jsonb_build_object('on', true);
end $$;
-- SHORTCUTS-END

-- ---------------------------------------------------------------------------
-- 2. Relay is removed: every function named relay, then its four tables
-- ---------------------------------------------------------------------------
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where (n.nspname = 'public' and p.proname like 'dame\_relay\_%')
              or (n.nspname = 'core' and p.proname like 'relay\_%')
  loop
    execute pg_catalog.format('drop function %s cascade', f.sig);
  end loop;
end $$;
drop table if exists core.relay_events;
drop table if exists core.relay_items;
drop table if exists core.relay_stages;
drop table if exists core.relay_flows;

do $$
begin
  perform core.audit_add(null, 'site.upgraded', null,
    pg_catalog.jsonb_build_object('change', 'Relay removed; tools can be shared with a second space'));
end $$;

-- ---------------------------------------------------------------------------
-- 3. Shared tools: the table
-- ---------------------------------------------------------------------------
-- A tool shown in a second space as well: one tool, one database, two tiles.
-- The tool stays with its own space (space, tool); the people of with_space
-- get the level written here on it. Deleting the tool takes its shares with it.
create table core.tool_shares (
  space       text not null,
  tool        text not null,
  with_space  text not null references core.spaces (id),
  level       text not null check (level in ('read', 'contribute')),
  added_at    timestamptz not null default pg_catalog.now(),
  added_by    uuid not null references core.profiles (id),
  primary key (space, tool, with_space),
  foreign key (space, tool) references core.tools (space, id) on delete cascade,
  check (with_space <> space)
);
create index tool_shares_with on core.tool_shares (with_space);
alter table core.tool_shares enable row level security;
alter table core.tool_shares force row level security;
revoke all on table core.tool_shares from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. Shared tools: the functions, as in db/03_access.sql and db/05_spaces_tools.sql (word for word)
-- ---------------------------------------------------------------------------
-- The level a person has on a tool through the spaces it is shared with: he is
-- admin or member of such a space and that space is on. 0 = none.
create or replace function core.share_rank(p_uid uuid, p_space text, p_tool text) returns integer
language sql stable set search_path = '' as $$
  select coalesce(max(core.level_rank(h.level)), 0)
    from core.tool_shares h join core.spaces w on w.id = h.with_space and w.active
   where h.space = p_space and h.tool = p_tool
     and (exists (select 1 from core.space_members m where m.space = h.with_space and m.user_id = p_uid)
       or exists (select 1 from core.space_admins a where a.space = h.with_space and a.user_id = p_uid));
$$;

-- The highest level a user has on a tool by being named, or null: as named
-- admin of the space, as the tool's manager, by access, as a member of a
-- space whose tool is open to it, or as admin or member of another space the
-- tool is shared with (the level of that share; the other space must be on).
-- Leaves IT out (for the account card).
create or replace function core.named_tool_level(p_uid uuid, p_space text, p_tool text) returns text
language plpgsql stable set search_path = '' as $$
declare
  v_tool   core.tools;
  v_space  boolean;
  v_rank   integer := 0;
begin
  if not exists (select 1 from core.profiles p where p.id = p_uid and p.status = 'active') then
    return null;
  end if;
  select * into v_tool from core.tools t where t.space = p_space and t.id = p_tool;
  if v_tool.id is null then
    return null;
  end if;
  if core.is_space_admin(p_uid, p_space)
     or exists (select 1 from core.tool_managers m
                where m.space = p_space and m.tool = p_tool and m.user_id = p_uid) then
    return 'approve';
  end if;
  select s.active into v_space from core.spaces s where s.id = p_space;
  if not v_space or not v_tool.active then
    return null;
  end if;
  select coalesce(max(core.level_rank(a.level)), 0) into v_rank from core.tool_access a
   where a.space = p_space and a.tool = p_tool and a.user_id = p_uid;
  if v_tool.open_to_space
     and exists (select 1 from core.space_members m where m.space = p_space and m.user_id = p_uid) then
    v_rank := greatest(v_rank, core.level_rank(v_tool.open_level));
  end if;
  v_rank := greatest(v_rank, core.share_rank(p_uid, p_space, p_tool));
  return case v_rank when 1 then 'read' when 2 then 'contribute'
                     when 3 then 'edit' when 4 then 'approve' end;
end $$;

-- Deletes a tool with everything it has: its two schemas (live and preview
-- tables), table list, versions, access, managers, shares. Its id is retired for good
-- and the space's row count is taken again.
create or replace function core.tool_remove(p_space text, p_tool text) returns void
language plpgsql volatile set search_path = '' as $$
begin
  execute pg_catalog.format('drop schema if exists %I cascade', core.tool_schema(p_space, p_tool, false));
  execute pg_catalog.format('drop schema if exists %I cascade', core.tool_schema(p_space, p_tool, true));
  delete from core.tool_tables where space = p_space and tool = p_tool;
  delete from core.tool_versions where space = p_space and tool = p_tool;
  delete from core.tool_access where space = p_space and tool = p_tool;
  delete from core.tool_managers where space = p_space and tool = p_tool;
  delete from core.tool_shares where space = p_space and tool = p_tool;
  delete from core.tools where space = p_space and id = p_tool;
  insert into core.retired_ids (kind, space, id) values ('tool', p_space, p_tool);
  perform core.quota_recount(p_space);
end $$;

-- The space and the tools the caller may open, with his level on each. Under
-- "shared": the tools of other spaces shown here as well, for the people of
-- this space (its admins and members) and for whoever acts as its admin.
create or replace function public.dame_space_get(p_space text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_user();
  v_space core.spaces;
  v_admin boolean;
  v_tools jsonb;
  v_shared jsonb := '[]'::jsonb;
begin
  select * into v_space from core.spaces s where s.id = p_space;
  v_admin := v_space.id is not null and core.can_admin_space(v_uid, p_space);
  if v_space.id is not null and (v_admin or v_space.active) then
    select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'id', t.id, 'name', t.name, 'description', t.description, 'icon', t.icon, 'colour', t.colour,
             'active', t.active, 'level', core.tool_level(v_uid, t.space, t.id),
             'is_manager', v_admin or exists (select 1 from core.tool_managers g
                                              where g.space = t.space and g.tool = t.id and g.user_id = v_uid))
           order by t.name), '[]'::jsonb)
      into v_tools
      from core.tools t
     where t.space = p_space and core.tool_level(v_uid, t.space, t.id) is not null;
    if v_admin or exists (select 1 from core.space_members m where m.space = p_space and m.user_id = v_uid) then
      select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'space', t.space, 'space_name', o.name, 'id', t.id, 'name', t.name, 'description', t.description,
               'icon', t.icon, 'colour', t.colour, 'level', core.tool_level(v_uid, t.space, t.id),
               'share_level', h.level)
             order by t.name, t.space), '[]'::jsonb)
        into v_shared
        from core.tool_shares h
        join core.tools t on t.space = h.space and t.id = h.tool
        join core.spaces o on o.id = t.space
       where h.with_space = p_space and v_space.active and o.active and t.active
         and core.tool_level(v_uid, t.space, t.id) is not null;
    end if;
  end if;
  if v_space.id is null
     or not (v_admin
             or (v_space.active and (pg_catalog.jsonb_array_length(v_tools) > 0
                 or exists (select 1 from core.space_members m where m.space = p_space and m.user_id = v_uid)))) then
    perform core.fail('not_allowed', 'You do not have this space. Ask its admin.');
  end if;
  return pg_catalog.jsonb_build_object(
    'id', v_space.id, 'name', v_space.name, 'description', v_space.description,
    'active', v_space.active, 'is_admin', v_admin, 'tools', v_tools, 'shared', v_shared);
end $$;

-- p_confirm must be the id of the space, typed by the IT admin.
create or replace function public.dame_space_delete(p_space text, p_confirm text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_it();
  v_name  text;
  v_tools integer := 0;
  t       record;
begin
  select s.name into v_name from core.spaces s where s.id = p_space for update;
  if v_name is null then
    perform core.fail('bad_request', 'This space was not found. Reload the page.', 400);
  end if;
  if p_confirm is distinct from p_space then
    perform core.fail('bad_request', 'To delete, type the id of the space exactly: ' || p_space, 400);
  end if;
  for t in select id from core.tools where space = p_space loop
    perform core.tool_remove(p_space, t.id);
    v_tools := v_tools + 1;
  end loop;
  delete from core.tool_shares where with_space = p_space;
  delete from core.space_members where space = p_space;
  delete from core.space_admins where space = p_space;
  delete from core.spaces where id = p_space;
  insert into core.retired_ids (kind, space) values ('space', p_space);
  perform core.audit_add(v_uid, 'space.deleted', null,
                         pg_catalog.jsonb_build_object('name', v_name, 'tools', v_tools), p_space);
end $$;

-- Everything the space admin page shows.
create or replace function public.dame_space_admin_get(p_space text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_space(p_space, 'admin');
begin
  return (
    select pg_catalog.jsonb_build_object(
      'id', s.id, 'name', s.name, 'description', s.description, 'active', s.active, 'me', v_uid,
      'admins', coalesce((select pg_catalog.jsonb_agg(core.person_json(a.user_id) order by a.added_at)
                            from core.space_admins a where a.space = s.id), '[]'::jsonb),
      'members', coalesce((select pg_catalog.jsonb_agg(core.person_json(m.user_id) order by m.added_at)
                             from core.space_members m where m.space = s.id), '[]'::jsonb),
      'tools', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                             'id', t.id, 'name', t.name, 'description', t.description, 'icon', t.icon,
                             'colour', t.colour, 'active', t.active,
                             'open_to_space', t.open_to_space, 'open_level', t.open_level,
                             'managers', coalesce((select pg_catalog.jsonb_agg(core.person_json(g.user_id) order by g.added_at)
                                                     from core.tool_managers g where g.space = t.space and g.tool = t.id), '[]'::jsonb),
                             'people', (select count(*) from core.tool_access x where x.space = t.space and x.tool = t.id),
                             'shares', core.tool_shares_json(t.space, t.id))
                           order by t.name)
                           from core.tools t where t.space = s.id), '[]'::jsonb),
      -- tools of other spaces shown in this one
      'shared_in', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                             'space', t.space, 'space_name', o.name, 'id', t.id, 'name', t.name,
                             'icon', t.icon, 'colour', t.colour, 'level', h.level,
                             'active', t.active and o.active, 'at', h.added_at,
                             'by', (select p.name from core.profiles p where p.id = h.added_by))
                           order by t.name, t.space)
                           from core.tool_shares h
                           join core.tools t on t.space = h.space and t.id = h.tool
                           join core.spaces o on o.id = t.space
                          where h.with_space = s.id), '[]'::jsonb),
      -- the other spaces, to pick from when sharing a tool
      'spaces', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', o.id, 'name', o.name) order by o.name)
                            from core.spaces o where o.id <> s.id and o.active), '[]'::jsonb))
      from core.spaces s where s.id = p_space);
end $$;

-- The tool's managers and space admins: the tool, its managers and who has which level.
create or replace function public.dame_tool_admin_get(p_space text, p_tool text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
begin
  return (
    select pg_catalog.jsonb_build_object(
      'space', t.space, 'space_name', s.name, 'id', t.id, 'name', t.name, 'description', t.description,
      'icon', t.icon, 'colour', t.colour, 'active', t.active, 'space_active', s.active,
      'open_to_space', t.open_to_space, 'open_level', t.open_level,
      'is_space_admin', core.can_admin_space(v_uid, t.space),
      'shares', core.tool_shares_json(t.space, t.id),
      'managers', coalesce((select pg_catalog.jsonb_agg(core.person_json(g.user_id) order by g.added_at)
                              from core.tool_managers g where g.space = t.space and g.tool = t.id), '[]'::jsonb),
      'access', coalesce((select pg_catalog.jsonb_agg(core.person_json(x.user_id) || pg_catalog.jsonb_build_object('level', x.level)
                                                       order by x.added_at)
                            from core.tool_access x where x.space = t.space and x.tool = t.id), '[]'::jsonb))
      from core.tools t join core.spaces s on s.id = t.space
     where t.space = p_space and t.id = p_tool);
end $$;

-- SHARES-BEGIN
-- The spaces a tool is shared with, by name, with the level their people get.
create or replace function core.tool_shares_json(p_space text, p_tool text) returns jsonb
language sql stable set search_path = '' as $$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'space', h.with_space, 'name', w.name, 'level', h.level, 'active', w.active, 'at', h.added_at,
           'by', (select p.name from core.profiles p where p.id = h.added_by)) order by w.name), '[]'::jsonb)
    from core.tool_shares h join core.spaces w on w.id = h.with_space
   where h.space = p_space and h.tool = p_tool;
$$;

-- Shows a tool of this space in another space as well, or changes the level
-- of that share. Whoever may act as admin of the tool's own space (its admins,
-- an IT admin). The people of the other space (admins and members) get p_level
-- on the tool: read or contribute. The tool, its pages, its tables and its
-- rows stay where they are: one tool, one database. At most 20 spaces a tool.
create or replace function public.dame_tool_share_set(p_space text, p_tool text, p_with text, p_level text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_tool_of_space(p_space, p_tool);
  v_with  core.spaces;
  v_old   text;
begin
  if p_level is null or p_level not in ('read', 'contribute') then
    perform core.fail('bad_request', 'Choose what the other space may do: read or contribute.', 400);
  end if;
  if p_with is not distinct from p_space then
    perform core.fail('bad_request', 'The tool is already in this space. Pick another space.', 400);
  end if;
  select * into v_with from core.spaces s where s.id = p_with;
  if v_with.id is null then
    perform core.fail('bad_request', 'This space was not found. Pick one from the list.', 400);
  end if;
  select h.level into v_old from core.tool_shares h
   where h.space = p_space and h.tool = p_tool and h.with_space = p_with for update;
  if v_old is not distinct from p_level then
    return;
  end if;
  if v_old is null then
    if not v_with.active then
      perform core.fail('bad_request', 'This space is switched off. Pick another space.', 400);
    end if;
    if (select count(*) from core.tool_shares h where h.space = p_space and h.tool = p_tool) >= 20 then
      perform core.fail('quota_full', 'A tool can be shared with 20 spaces. End a share first.', 400);
    end if;
  end if;
  insert into core.tool_shares (space, tool, with_space, level, added_by)
  values (p_space, p_tool, p_with, p_level, v_uid)
  on conflict (space, tool, with_space) do update set level = excluded.level;
  -- one line in the audit of each of the two spaces
  perform core.audit_add(v_uid, 'tool.shared', p_with,
    pg_catalog.jsonb_build_object('with', v_with.name, 'from', coalesce(v_old, 'none'), 'to', p_level), p_space, p_tool);
  perform core.audit_add(v_uid, 'tool.shared_in', p_space || '/' || p_tool,
    pg_catalog.jsonb_build_object('from', coalesce(v_old, 'none'), 'to', p_level), p_with);
end $$;

-- Ends a share: the tile leaves the other space and its people lose what the
-- share gave them. Whoever may act as admin of the tool's own space, or of the
-- space it is shown in. Nothing is deleted: the tool and its rows stay.
create or replace function public.dame_tool_share_end(p_space text, p_tool text, p_with text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_user();
  v_n    integer;
begin
  if not (core.can_admin_space(v_uid, p_space) or core.can_admin_space(v_uid, p_with)) then
    perform core.fail('not_allowed', 'You do not have this space. Ask its admin.');
  end if;
  delete from core.tool_shares h where h.space = p_space and h.tool = p_tool and h.with_space = p_with;
  get diagnostics v_n = row_count;
  if v_n = 0 then
    perform core.fail('bad_request', 'This tool is not shared with this space. Reload the page.', 400);
  end if;
  perform core.audit_add(v_uid, 'tool.share_ended', p_with,
    pg_catalog.jsonb_build_object('with', (select s.name from core.spaces s where s.id = p_with)), p_space, p_tool);
  perform core.audit_add(v_uid, 'tool.share_ended_in', p_space || '/' || p_tool, '{}'::jsonb, p_with);
end $$;
-- SHARES-END

-- ---------------------------------------------------------------------------
-- 5. Rights: nobody by default, then each dame_* function by name (as in db/09_rights.sql)
-- ---------------------------------------------------------------------------
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig, p.proname from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname like 'dame\_%'
  loop
    execute pg_catalog.format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute pg_catalog.format('grant execute on function %s to authenticated', f.sig);
    if f.proname = 'dame_site_info' then
      execute pg_catalog.format('grant execute on function %s to anon', f.sig);
    end if;
  end loop;
end $$;

commit;

-- Must show no rows.
select * from core.security_check();

-- Says yes only after db/upgrade-2-fields.sql and db/upgrade-3-retire.sql have run as well.
select case when t.fingerprint = '1d7e82ef7c3527494bf31052278deb8d' then 'yes' else 'no' end as final_version,
       t.fingerprint, '1d7e82ef7c3527494bf31052278deb8d' as expected, t.parts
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
