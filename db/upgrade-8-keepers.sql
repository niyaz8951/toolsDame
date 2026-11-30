-- db/upgrade-8-keepers.sql - for the live database only: a tool shared with
-- picked people of another space, and its keepers (2026-11-30).
--   1. A share now says who of the other space gets the tool: everyone in it
--      (as before; every share that exists stays like that) or only the
--      people picked by their side. One new column: core.tool_shares.mode.
--   2. Two new tables: core.share_keepers (the people of the other space who
--      pick) and core.share_people (the people they picked, with their level).
--   3. A tool's manager may now share his tool and end a share (before: only
--      the space admin and IT).
--   4. New: dame_share_keeper_set, dame_share_get, dame_share_person_set.
--      Changed: dame_tool_share_set (one more value), dame_tool_share_end,
--      dame_space_get, dame_space_admin_get, dame_tool_admin_get,
--      dame_space_member_remove, core.share_rank.
-- No data is deleted and nobody loses or gains a level by running it.
-- Serves: contracts 3 (Access), 7 (Audit).
-- Must not change: only for the live database; a new database gets this from
-- db/install.sql. It can be run twice without harm.
--
-- Before this file: the live database must be the version of 2026-11-30 before
-- this delivery (db/check.sql said yes with f1386e32...; upgrade files 1 to 7,
-- since removed from the repo, had run). This file says so if not.
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows, and the last result (the question of db/check.sql) must say yes.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regprocedure('public.dame_health_site()') is null then
    raise exception 'This database is older than the version this file expects (upgrade files 1 to 7 of 2026-11-30 are missing). Send this message: the database needs the earlier steps first.';
  end if;
end $$;

alter table core.tool_shares
  add column if not exists mode text not null default 'all' check (mode in ('all', 'picked'));

create table if not exists core.share_keepers (
  space       text not null,
  tool        text not null,
  with_space  text not null,
  user_id     uuid not null references core.profiles (id),
  added_at    timestamptz not null default pg_catalog.now(),
  added_by    uuid not null references core.profiles (id),
  primary key (space, tool, with_space, user_id),
  foreign key (space, tool, with_space) references core.tool_shares (space, tool, with_space) on delete cascade
);
create index if not exists share_keepers_user on core.share_keepers (user_id);

create table if not exists core.share_people (
  space       text not null,
  tool        text not null,
  with_space  text not null,
  user_id     uuid not null references core.profiles (id),
  level       text not null check (level in ('read', 'contribute')),
  added_at    timestamptz not null default pg_catalog.now(),
  added_by    uuid not null references core.profiles (id),
  primary key (space, tool, with_space, user_id),
  foreign key (space, tool, with_space) references core.tool_shares (space, tool, with_space) on delete cascade
);
create index if not exists share_people_user on core.share_people (user_id);

-- row security on and forced, no policies, no rights: as on every core table
do $$
declare t text;
begin
  foreach t in array array['core.share_keepers', 'core.share_people'] loop
    execute pg_catalog.format('alter table %s enable row level security', t);
    execute pg_catalog.format('alter table %s force row level security', t);
    execute pg_catalog.format('revoke all on table %s from public, anon, authenticated', t);
  end loop;
end $$;

-- Does this person belong to this space, as member or as named admin?
create or replace function core.in_space(p_uid uuid, p_space text) returns boolean
language sql stable set search_path = '' as $$
  select exists (select 1 from core.space_members m where m.space = p_space and m.user_id = p_uid)
      or exists (select 1 from core.space_admins a where a.space = p_space and a.user_id = p_uid);
$$;

-- Is this person a keeper of this share? Only a share of the kind "picked"
-- has keepers: whoever may act as admin of the other space, and the people of
-- that space named as keeper by the tool's own side.
create or replace function core.is_share_keeper(p_uid uuid, p_space text, p_tool text, p_with text) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1 from core.tool_shares h
     where h.space = p_space and h.tool = p_tool and h.with_space = p_with and h.mode = 'picked'
       and (core.can_admin_space(p_uid, p_with)
            or (core.in_space(p_uid, p_with)
                and exists (select 1 from core.share_keepers k
                             where k.space = h.space and k.tool = h.tool and k.with_space = h.with_space
                               and k.user_id = p_uid))));
$$;

-- The level a person has on a tool through the spaces it is shared with. He
-- must belong to such a space and that space must be on. A share for
-- everyone gives its level to all of them. A share of the kind "picked" gives
-- its level to the admins and keepers of that space, and to a picked person
-- the level he was picked at, never more than the level of the share. 0 = none.
create or replace function core.share_rank(p_uid uuid, p_space text, p_tool text) returns integer
language sql stable set search_path = '' as $$
  select coalesce(max(case
           when h.mode = 'all'
                or core.is_space_admin(p_uid, h.with_space)
                or exists (select 1 from core.share_keepers k
                            where k.space = h.space and k.tool = h.tool and k.with_space = h.with_space
                              and k.user_id = p_uid)
             then core.level_rank(h.level)
           else coalesce((select case when core.level_rank(x.level) < core.level_rank(h.level)
                                      then core.level_rank(x.level) else core.level_rank(h.level) end
                            from core.share_people x
                           where x.space = h.space and x.tool = h.tool and x.with_space = h.with_space
                             and x.user_id = p_uid), 0)
         end), 0)
    from core.tool_shares h join core.spaces w on w.id = h.with_space and w.active
   where h.space = p_space and h.tool = p_tool and core.in_space(p_uid, h.with_space);
$$;

-- Signed in, approved, and allowed to say who of the other space gets a
-- shared tool: a keeper of this share, or whoever looks after the tool.
create or replace function core.require_share_keeper(p_space text, p_tool text, p_with text) returns uuid
language plpgsql volatile set search_path = '' as $$
declare
  v_uid uuid := core.require_user();
begin
  if not exists (select 1 from core.tool_shares h
                  where h.space = p_space and h.tool = p_tool and h.with_space = p_with)
     or not (core.is_share_keeper(v_uid, p_space, p_tool, p_with)
             or core.is_tool_manager(v_uid, p_space, p_tool)) then
    perform core.fail('not_allowed', 'You do not hand out this tool in this space. Ask the space admin.');
  end if;
  return v_uid;
end $$;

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
               'share_level', h.level, 'share_mode', h.mode,
               'keeper', core.is_share_keeper(v_uid, t.space, t.id, p_space))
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
                             'icon', t.icon, 'colour', t.colour, 'level', h.level, 'mode', h.mode,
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

create or replace function public.dame_space_member_remove(p_space text, p_user uuid) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid     uuid := core.require_space(p_space, 'admin');
  v_removed integer;
begin
  delete from core.space_members where space = p_space and user_id = p_user;
  get diagnostics v_removed = row_count;
  if v_removed > 0 then
    -- what he had through tools shared with this space goes with him
    if not core.is_space_admin(p_user, p_space) then
      delete from core.share_people where with_space = p_space and user_id = p_user;
      delete from core.share_keepers where with_space = p_space and user_id = p_user;
    end if;
    perform core.audit_add(v_uid, 'space.member_removed', p_user::text, '{}'::jsonb, p_space);
  end if;
end $$;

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
      -- the other spaces, by name only, to pick from when sharing the tool
      'spaces', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', o.id, 'name', o.name) order by o.name)
                            from core.spaces o where o.id <> t.space and o.active), '[]'::jsonb),
      'managers', coalesce((select pg_catalog.jsonb_agg(core.person_json(g.user_id) order by g.added_at)
                              from core.tool_managers g where g.space = t.space and g.tool = t.id), '[]'::jsonb),
      'access', coalesce((select pg_catalog.jsonb_agg(core.person_json(x.user_id) || pg_catalog.jsonb_build_object('level', x.level)
                                                       order by x.added_at)
                            from core.tool_access x where x.space = t.space and x.tool = t.id), '[]'::jsonb))
      from core.tools t join core.spaces s on s.id = t.space
     where t.space = p_space and t.id = p_tool);
end $$;

-- the old one took four values; the new one takes a fifth (who gets it)
drop function if exists public.dame_tool_share_set(text, text, text, text);

-- The spaces a tool is shared with, by name: the level, who gets it ("all" or
-- "picked"), the named keepers and how many people were picked.
create or replace function core.tool_shares_json(p_space text, p_tool text) returns jsonb
language sql stable set search_path = '' as $$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'space', h.with_space, 'name', w.name, 'level', h.level, 'mode', h.mode, 'active', w.active, 'at', h.added_at,
           'by', (select p.name from core.profiles p where p.id = h.added_by),
           'keepers', coalesce((select pg_catalog.jsonb_agg(core.person_json(k.user_id) order by k.added_at)
                                  from core.share_keepers k
                                 where k.space = h.space and k.tool = h.tool and k.with_space = h.with_space), '[]'::jsonb),
           'picked', (select count(*) from core.share_people x
                       where x.space = h.space and x.tool = h.tool and x.with_space = h.with_space))
         order by w.name), '[]'::jsonb)
    from core.tool_shares h join core.spaces w on w.id = h.with_space
   where h.space = p_space and h.tool = p_tool;
$$;

-- Shows a tool of this space in another space as well, or changes that share.
-- Whoever looks after the tool: its managers, the admins of its space, an IT
-- admin. p_level is the most the people of the other space can get: read or
-- contribute. p_mode says who of them gets it: 'all' = everyone in that space;
-- 'picked' = only the people its keepers pick (null = as it is; a new share is
-- for all). Going back to 'all' clears the keepers and the picked people. The
-- tool, its pages, its tables and its rows stay where they are: one tool, one
-- database. At most 20 spaces a tool.
create or replace function public.dame_tool_share_set(p_space text, p_tool text, p_with text, p_level text, p_mode text default null) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_tool_manager(p_space, p_tool);
  v_with  core.spaces;
  v_old   core.tool_shares;
  v_mode  text;
begin
  if p_level is null or p_level not in ('read', 'contribute') then
    perform core.fail('bad_request', 'Choose what the other space may do: read or contribute.', 400);
  end if;
  if p_mode is not null and p_mode not in ('all', 'picked') then
    perform core.fail('bad_request', 'Choose who gets the tool: everyone in that space, or only people picked by their side.', 400);
  end if;
  if p_with is not distinct from p_space then
    perform core.fail('bad_request', 'The tool is already in this space. Pick another space.', 400);
  end if;
  select * into v_with from core.spaces s where s.id = p_with;
  if v_with.id is null then
    perform core.fail('bad_request', 'This space was not found. Pick one from the list.', 400);
  end if;
  select * into v_old from core.tool_shares h
   where h.space = p_space and h.tool = p_tool and h.with_space = p_with for update;
  v_mode := coalesce(p_mode, v_old.mode, 'all');
  if v_old.level is not distinct from p_level and v_old.mode is not distinct from v_mode then
    return;
  end if;
  if v_old.space is null then
    if not v_with.active then
      perform core.fail('bad_request', 'This space is switched off. Pick another space.', 400);
    end if;
    if (select count(*) from core.tool_shares h where h.space = p_space and h.tool = p_tool) >= 20 then
      perform core.fail('quota_full', 'A tool can be shared with 20 spaces. End a share first.', 400);
    end if;
  end if;
  insert into core.tool_shares (space, tool, with_space, level, mode, added_by)
  values (p_space, p_tool, p_with, p_level, v_mode, v_uid)
  on conflict (space, tool, with_space) do update set level = excluded.level, mode = excluded.mode;
  if v_old.mode = 'picked' and v_mode = 'all' then
    delete from core.share_people where space = p_space and tool = p_tool and with_space = p_with;
    delete from core.share_keepers where space = p_space and tool = p_tool and with_space = p_with;
  end if;
  -- one line in the audit of each of the two spaces
  perform core.audit_add(v_uid, 'tool.shared', p_with,
    pg_catalog.jsonb_build_object('with', v_with.name, 'from', coalesce(v_old.level, 'none'), 'to', p_level, 'who', v_mode), p_space, p_tool);
  perform core.audit_add(v_uid, 'tool.shared_in', p_space || '/' || p_tool,
    pg_catalog.jsonb_build_object('from', coalesce(v_old.level, 'none'), 'to', p_level, 'who', v_mode), p_with);
end $$;

-- Ends a share: the tile leaves the other space and its people lose what the
-- share gave them, the picked people and the keepers too. Whoever looks after
-- the tool, or may act as admin of the space it is shown in. Nothing is
-- deleted: the tool and its rows stay.
create or replace function public.dame_tool_share_end(p_space text, p_tool text, p_with text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_user();
  v_n    integer;
begin
  if not ((exists (select 1 from core.tools t where t.space = p_space and t.id = p_tool)
           and core.is_tool_manager(v_uid, p_space, p_tool))
          or core.can_admin_space(v_uid, p_with)) then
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

-- Names a person of the other space as keeper of a share, or takes that away.
-- Whoever looks after the tool. Only a share of the kind "picked" has keepers.
-- A keeper picks who in his own space gets the tool, up to the level of the
-- share. He cannot change the tool, its pages, its fields or its settings and
-- cannot see or export its records beyond his own level. At most 10 a share.
create or replace function public.dame_share_keeper_set(p_space text, p_tool text, p_with text, p_user uuid, p_on boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_tool_manager(p_space, p_tool);
  v_share core.tool_shares;
  v_n     integer;
begin
  select * into v_share from core.tool_shares h
   where h.space = p_space and h.tool = p_tool and h.with_space = p_with for update;
  if v_share.space is null then
    perform core.fail('bad_request', 'This tool is not shared with this space. Reload the page.', 400);
  end if;
  if not coalesce(p_on, false) then
    delete from core.share_keepers where space = p_space and tool = p_tool and with_space = p_with and user_id = p_user;
    get diagnostics v_n = row_count;
    if v_n > 0 then
      perform core.audit_add(v_uid, 'tool.keeper_removed', p_user::text,
        pg_catalog.jsonb_build_object('with', (select s.name from core.spaces s where s.id = p_with)), p_space, p_tool);
      perform core.audit_add(v_uid, 'tool.keeper_removed_in', p_space || '/' || p_tool,
        pg_catalog.jsonb_build_object('person', p_user), p_with);
    end if;
    return;
  end if;
  if v_share.mode <> 'picked' then
    perform core.fail('bad_request', 'Everyone in that space has this tool already. Change the share to "only people picked by their side" first.', 400);
  end if;
  perform core.require_person(p_user);
  if not core.in_space(p_user, p_with) then
    perform core.fail('bad_request', 'This person is not in that space. Its admin adds people to it.', 400);
  end if;
  if exists (select 1 from core.share_keepers k
              where k.space = p_space and k.tool = p_tool and k.with_space = p_with and k.user_id = p_user) then
    return;
  end if;
  if (select count(*) from core.share_keepers k
       where k.space = p_space and k.tool = p_tool and k.with_space = p_with) >= 10 then
    perform core.fail('quota_full', 'A share can have 10 keepers. Take one away first.', 400);
  end if;
  insert into core.share_keepers (space, tool, with_space, user_id, added_by)
  values (p_space, p_tool, p_with, p_user, v_uid);
  perform core.audit_add(v_uid, 'tool.keeper_added', p_user::text,
    pg_catalog.jsonb_build_object('with', (select s.name from core.spaces s where s.id = p_with)), p_space, p_tool);
  perform core.audit_add(v_uid, 'tool.keeper_added_in', p_space || '/' || p_tool,
    pg_catalog.jsonb_build_object('person', p_user), p_with);
end $$;

-- What the "Who has this tool" window shows: the share, its keepers and the
-- picked people. For a keeper of the share and for whoever looks after the
-- tool. A keeper also gets the people of his own space to pick from; the
-- tool's own side does not get that list.
create or replace function public.dame_share_get(p_space text, p_tool text, p_with text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid    uuid := core.require_share_keeper(p_space, p_tool, p_with);
  v_keeper boolean := core.is_share_keeper(v_uid, p_space, p_tool, p_with);
begin
  return (
    select pg_catalog.jsonb_build_object(
      'space', t.space, 'space_name', o.name, 'tool', t.id, 'name', t.name, 'icon', t.icon,
      'with', h.with_space, 'with_name', w.name, 'level', h.level, 'mode', h.mode, 'keeper', v_keeper,
      'admins', coalesce((select pg_catalog.jsonb_agg(core.person_json(a.user_id) order by a.added_at)
                            from core.space_admins a where a.space = h.with_space), '[]'::jsonb),
      'keepers', coalesce((select pg_catalog.jsonb_agg(core.person_json(k.user_id) order by k.added_at)
                             from core.share_keepers k
                            where k.space = h.space and k.tool = h.tool and k.with_space = h.with_space), '[]'::jsonb),
      'people', coalesce((select pg_catalog.jsonb_agg(core.person_json(x.user_id) || pg_catalog.jsonb_build_object('level', x.level)
                                                       order by x.added_at)
                            from core.share_people x
                           where x.space = h.space and x.tool = h.tool and x.with_space = h.with_space), '[]'::jsonb),
      'members', case when v_keeper then
                   coalesce((select pg_catalog.jsonb_agg(core.person_json(m.user_id) order by p.name)
                               from core.space_members m join core.profiles p on p.id = m.user_id
                              where m.space = h.with_space and p.status = 'active'), '[]'::jsonb)
                 else '[]'::jsonb end)
      from core.tool_shares h
      join core.tools t on t.space = h.space and t.id = h.tool
      join core.spaces o on o.id = t.space
      join core.spaces w on w.id = h.with_space
     where h.space = p_space and h.tool = p_tool and h.with_space = p_with);
end $$;

-- Gives a person of the other space the shared tool, changes his level, or
-- (p_level null) takes it away. A keeper of the share, or whoever looks after
-- the tool. The person must belong to that space. The level is read or
-- contribute and never above the level of the share. At most 2,000 a share.
create or replace function public.dame_share_person_set(p_space text, p_tool text, p_with text, p_user uuid, p_level text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_share_keeper(p_space, p_tool, p_with);
  v_share core.tool_shares;
  v_old   text;
begin
  select * into v_share from core.tool_shares h
   where h.space = p_space and h.tool = p_tool and h.with_space = p_with for update;
  select x.level into v_old from core.share_people x
   where x.space = p_space and x.tool = p_tool and x.with_space = p_with and x.user_id = p_user;
  if p_level is null then
    if v_old is null then
      return;
    end if;
    delete from core.share_people where space = p_space and tool = p_tool and with_space = p_with and user_id = p_user;
    perform core.audit_add(v_uid, 'tool.share_person_removed', p_user::text,
      pg_catalog.jsonb_build_object('with', (select s.name from core.spaces s where s.id = p_with), 'from', v_old, 'to', 'none'), p_space, p_tool);
    perform core.audit_add(v_uid, 'tool.share_person_removed_in', p_space || '/' || p_tool,
      pg_catalog.jsonb_build_object('person', p_user, 'from', v_old, 'to', 'none'), p_with);
    return;
  end if;
  if v_share.mode <> 'picked' then
    perform core.fail('bad_request', 'Everyone in this space has this tool already. Nobody needs to be picked.', 400);
  end if;
  if p_level not in ('read', 'contribute') then
    perform core.fail('bad_request', 'Choose the level: read or contribute.', 400);
  end if;
  if core.level_rank(p_level) > core.level_rank(v_share.level) then
    perform core.fail('not_allowed', 'The tool''s own space allows at most "' || v_share.level || '" here. Ask the people who look after the tool for more.');
  end if;
  perform core.require_person(p_user);
  if not core.in_space(p_user, p_with) then
    perform core.fail('bad_request', 'This person is not in this space. The space admin adds people to it first.', 400);
  end if;
  if v_old is not distinct from p_level then
    return;
  end if;
  if v_old is null and (select count(*) from core.share_people x
                         where x.space = p_space and x.tool = p_tool and x.with_space = p_with) >= 2000 then
    perform core.fail('quota_full', '2,000 people can be picked for one share. Share with everyone in the space instead.', 400);
  end if;
  insert into core.share_people (space, tool, with_space, user_id, level, added_by)
  values (p_space, p_tool, p_with, p_user, p_level, v_uid)
  on conflict (space, tool, with_space, user_id) do update set level = excluded.level, added_by = excluded.added_by, added_at = pg_catalog.now();
  perform core.audit_add(v_uid, 'tool.share_person_set', p_user::text,
    pg_catalog.jsonb_build_object('with', (select s.name from core.spaces s where s.id = p_with), 'from', coalesce(v_old, 'none'), 'to', p_level), p_space, p_tool);
  perform core.audit_add(v_uid, 'tool.share_person_set_in', p_space || '/' || p_tool,
    pg_catalog.jsonb_build_object('person', p_user, 'from', coalesce(v_old, 'none'), 'to', p_level), p_with);
end $$;

do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('dame_tool_share_set', 'dame_tool_share_end', 'dame_share_keeper_set',
                                                        'dame_share_get', 'dame_share_person_set', 'dame_space_get', 'dame_space_member_remove',
                                                        'dame_space_admin_get', 'dame_tool_admin_get')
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
