-- db/upgrade-3-retire.sql - for the live database only: retire instead of
-- delete, and versions that know what their page uses (review step R3,
-- 2026-11-30).
--   1. Two new columns, both empty at first: core.tool_tables.retired_at and
--      core.tool_versions.tables. No data is touched.
--   2. New: retiring and bringing back a field or a table
--      (dame_table_retire_column, dame_table_restore_column,
--      dame_table_retire, dame_table_restore) and their helpers.
--   3. Changed: a field or table is deleted for good only after it was
--      retired; tools do not see what is retired; an upload records what its
--      page uses (dame_version_begin gets one more argument); preview and
--      Make live bring back what the version needs, or refuse in words.
-- Serves: contracts 5 (Data), 6 (Releases), 7 (Audit).
-- Must not change: only for the live database; a new database gets all of
-- this from db/install.sql. It can be run twice without harm.
--
-- Before this file: db/upgrade-1-shares.sql and db/upgrade-2-fields.sql must
-- have run. This file says so if they have not.
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows. The last result says no until db/upgrade-4-rename.sql has run too.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regclass('core.tool_shares') is null then
    raise exception 'Run db/upgrade-1-shares.sql first, then db/upgrade-2-fields.sql, then this file.';
  end if;
  if pg_catalog.to_regprocedure('public.dame_fields(text,text,text,boolean)') is null then
    raise exception 'Run db/upgrade-2-fields.sql first, then this file.';
  end if;
end $$;

alter table core.tool_tables add column if not exists retired_at timestamptz;
alter table core.tool_versions add column if not exists tables jsonb;

-- The upload gets one more argument, so the function is made anew.
drop function if exists public.dame_version_begin(text, text, jsonb, text);

create or replace function core.columns_live(p_columns jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select coalesce(pg_catalog.jsonb_agg(x.c order by x.o), '[]'::jsonb)
    from pg_catalog.jsonb_array_elements(p_columns) with ordinality x (c, o)
   where not (x.c ? 'retired');
$$;

create or replace function core.retired_names(p_space text, p_tool text, p_table text) returns text[]
language sql stable set search_path = '' as $$
  select coalesce(pg_catalog.array_agg(c ->> 'name'), '{}'::text[])
    from core.tool_tables t, pg_catalog.jsonb_array_elements(t.columns) c
   where t.space = p_space and t.tool = p_tool and t.name = p_table and c ? 'retired';
$$;

create or replace function core.table_live(p_space text, p_tool text, p_table text) returns core.tool_tables
language plpgsql stable set search_path = '' as $$
declare
  v_def core.tool_tables := core.table_def(p_space, p_tool, p_table);
begin
  if v_def.retired_at is not null then
    perform core.fail('bad_request', 'The table ' || v_def.name || ' was retired by the tool''s manager. Its records are kept. '
      || 'A manager can bring it back on the tool''s admin page, under Data.', 400);
  end if;
  v_def.columns := core.columns_live(v_def.columns);
  return v_def;
end $$;

create or replace function core.live_uses(p_space text, p_tool text, p_table text, p_column text) returns text
language plpgsql stable set search_path = '' as $$
declare
  v_live   integer;
  v_tables jsonb;
begin
  select t.live_version into v_live from core.tools t where t.space = p_space and t.id = p_tool;
  if v_live is null then
    return 'no';
  end if;
  select v.tables into v_tables from core.tool_versions v where v.space = p_space and v.tool = p_tool and v.version = v_live;
  if v_tables is null then
    return 'unknown';
  end if;
  if not (v_tables ? p_table) then
    return 'no';
  end if;
  if p_column is null or pg_catalog.jsonb_typeof(v_tables -> p_table) <> 'array' or (v_tables -> p_table) ? p_column then
    return 'yes';
  end if;
  return 'no';
end $$;

create or replace function core.version_fits(p_uid uuid, p_space text, p_tool text, p_version integer) returns void
language plpgsql volatile set search_path = '' as $$
declare
  v_tables jsonb;
  v_def    core.tool_tables;
  v_name   text;
  v_col    text;
  v_entry  jsonb;
begin
  select v.tables into v_tables from core.tool_versions v where v.space = p_space and v.tool = p_tool and v.version = p_version;
  if v_tables is null then
    return;
  end if;
  for v_name in select pg_catalog.jsonb_object_keys(v_tables) loop
    select * into v_def from core.tool_tables t where t.space = p_space and t.tool = p_tool and t.name = v_name;
    if v_def.name is null then
      perform core.fail('bad_request', 'Version ' || p_version || ' saves into the table ' || v_name || ', which is no longer there: it was deleted for good. '
        || 'This version cannot be used as it is. Upload its page again under Build: the site then makes the table, empty.', 400);
    end if;
    if v_def.retired_at is not null then
      update core.tool_tables set retired_at = null where space = p_space and tool = p_tool and name = v_name;
      perform core.audit_add(p_uid, 'table.restored', null, pg_catalog.jsonb_build_object('table', v_name, 'for_version', p_version), p_space, p_tool);
    end if;
    if pg_catalog.jsonb_typeof(v_tables -> v_name) = 'array' then
      for v_col in select pg_catalog.jsonb_array_elements_text(v_tables -> v_name) loop
        select c into v_entry from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = v_col;
        if v_entry is null then
          perform core.fail('bad_request', 'Version ' || p_version || ' uses the field ' || v_col || ' of ' || v_name || ', which is no longer there: it was deleted for good. '
            || 'This version cannot be used as it is. Upload its page again under Build: the site then adds the field, empty.', 400);
        end if;
        if v_entry ? 'retired' then
          update core.tool_tables t
             set columns = (select pg_catalog.jsonb_agg(case when x.c ->> 'name' = v_col then x.c - 'retired' else x.c end order by x.o)
                              from pg_catalog.jsonb_array_elements(t.columns) with ordinality x (c, o))
           where t.space = p_space and t.tool = p_tool and t.name = v_name
          returning t.columns into v_def.columns;
          perform core.audit_add(p_uid, 'table.column_restored', null,
            pg_catalog.jsonb_build_object('table', v_name, 'column', v_col, 'for_version', p_version), p_space, p_tool);
        end if;
      end loop;
    end if;
  end loop;
end $$;

create or replace function public.dame_table_add_column(p_space text, p_tool text, p_table text, p_column jsonb) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
  l     record := core.quota_limits(p_space);
  v_def core.tool_tables;
  v_col jsonb;
  s     text;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  v_col := core.column_clean(p_column);
  if exists (select 1 from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = v_col ->> 'name' and c ? 'retired') then
    perform core.fail('bad_request', 'This table has a retired field named ' || (v_col ->> 'name') || '. Bring it back under Data (its values are kept), or delete it for good first.', 400);
  end if;
  if core.column_sql(v_def.columns, v_col ->> 'name') is not null then
    perform core.fail('bad_request', 'This table already has a column named ' || (v_col ->> 'name') || '.', 400);
  end if;
  if pg_catalog.jsonb_array_length(v_def.columns) >= l.max_columns then
    perform core.fail('quota_full', 'This table has ' || l.max_columns || ' columns of its own, the limit IT set for this space. '
      || 'Ask the admin of the space to ask IT for more.', 400);
  end if;
  foreach s in array array[core.tool_schema(p_space, p_tool, false), core.tool_schema(p_space, p_tool, true)] loop
    execute pg_catalog.format('alter table %I.%I add column %I %s', s, v_def.name, v_col ->> 'name', core.type_sql(v_col ->> 'type'));
  end loop;
  update core.tool_tables set columns = columns || v_col where space = p_space and tool = p_tool and name = v_def.name;
  perform core.audit_add(v_uid, 'table.column_added', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'column', v_col ->> 'name', 'type', v_col ->> 'type'), p_space, p_tool);
end $$;

create or replace function public.dame_table_drop_column(p_space text, p_tool text, p_table text, p_column text, p_confirm text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid    uuid := core.require_tool_manager(p_space, p_tool);
  v_def    core.tool_tables;
  v_col    jsonb;
  v_filled bigint;
  s        text;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  if core.is_standard_column(p_column) then
    perform core.fail('bad_request', 'The five columns the site fills by itself (id, owner, created_at, updated_at, updated_by) cannot be removed.', 400);
  end if;
  select c into v_col from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = p_column;
  if v_col is null then
    perform core.fail('bad_request', 'The table ' || v_def.name || ' has no column named ' || coalesce(pg_catalog.left(p_column, 50), '(none)')
      || '. Its columns: ' || (select pg_catalog.string_agg(c ->> 'name', ', ') from pg_catalog.jsonb_array_elements(v_def.columns) c) || '.', 400);
  end if;
  if pg_catalog.jsonb_array_length(v_def.columns) <= 1 then
    perform core.fail('bad_request', 'A table keeps at least one column of its own. Add the new column first, then remove this one; or delete the whole table.', 400);
  end if;
  if not (v_col ? 'retired') then
    perform core.fail('bad_request', 'Retire the field ' || (v_col ->> 'name') || ' first. Only a retired field can be deleted for good.', 400);
  end if;
  if p_confirm is distinct from (v_col ->> 'name') then
    perform core.fail('bad_request', 'To remove the column and everything saved in it, type its name exactly: ' || (v_col ->> 'name'), 400);
  end if;

  execute pg_catalog.format('select count(*) from %I.%I where %I is not null',
    core.tool_schema(p_space, p_tool, false), v_def.name, v_col ->> 'name') into v_filled;
  foreach s in array array[core.tool_schema(p_space, p_tool, false), core.tool_schema(p_space, p_tool, true)] loop
    execute pg_catalog.format('alter table %I.%I drop column %I', s, v_def.name, v_col ->> 'name');
  end loop;
  update core.tool_tables t
     set columns = (select pg_catalog.jsonb_agg(x.c order by x.o)
                      from pg_catalog.jsonb_array_elements(t.columns) with ordinality x (c, o)
                     where x.c ->> 'name' <> (v_col ->> 'name'))
   where t.space = p_space and t.tool = p_tool and t.name = v_def.name;
  perform core.audit_add(v_uid, 'table.column_removed', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'column', v_col ->> 'name', 'type', v_col ->> 'type', 'filled_rows', v_filled), p_space, p_tool);
end $$;

create or replace function public.dame_table_drop(p_space text, p_tool text, p_table text, p_confirm text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_tool_manager(p_space, p_tool);
  v_def  core.tool_tables;
  v_rows bigint;
  s      text;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  if v_def.retired_at is null then
    perform core.fail('bad_request', 'Retire the table ' || v_def.name || ' first. Only a retired table can be deleted for good.', 400);
  end if;
  if p_confirm is distinct from v_def.name then
    perform core.fail('bad_request', 'To delete the table and all its rows, type its name exactly: ' || v_def.name, 400);
  end if;
  execute pg_catalog.format('select count(*) from %I.%I', core.tool_schema(p_space, p_tool, false), v_def.name) into v_rows;
  foreach s in array array[core.tool_schema(p_space, p_tool, false), core.tool_schema(p_space, p_tool, true)] loop
    execute pg_catalog.format('drop table %I.%I', s, v_def.name);
  end loop;
  delete from core.tool_tables where space = p_space and tool = p_tool and name = v_def.name;
  perform core.quota_recount(p_space);
  perform core.audit_add(v_uid, 'table.deleted', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'rows', v_rows), p_space, p_tool);
end $$;

create or replace function public.dame_table_retire_column(p_space text, p_tool text, p_table text, p_column text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_tool_manager(p_space, p_tool);
  v_def  core.tool_tables;
  v_col  jsonb;
  v_uses text;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  select c into v_col from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = p_column and not (c ? 'retired');
  if v_col is null then
    perform core.fail('bad_request', 'The table ' || v_def.name || ' has no field named ' || coalesce(pg_catalog.left(p_column, 50), '(none)') || ' that could be retired.', 400);
  end if;
  if pg_catalog.jsonb_array_length(core.columns_live(v_def.columns)) <= 1 then
    perform core.fail('bad_request', 'A table keeps at least one field. Retire the whole table instead.', 400);
  end if;
  v_uses := core.live_uses(p_space, p_tool, v_def.name, p_column);
  if v_uses = 'yes' then
    perform core.fail('bad_request', 'The live page uses the field ' || p_column || '. Retiring it now would stop people from saving. '
      || 'First make a version live that no longer uses it, then retire it.', 400);
  end if;
  if v_uses = 'unknown' then
    perform core.fail('bad_request', 'The live version was uploaded before the site recorded which fields a page uses. '
      || 'Upload the page once more under Build (the same file will do) and make it live; then this can be retired safely.', 400);
  end if;
  update core.tool_tables t
     set columns = (select pg_catalog.jsonb_agg(case when x.c ->> 'name' = p_column
                             then x.c - 'required' || pg_catalog.jsonb_build_object('retired', pg_catalog.to_char(pg_catalog.now() at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))
                             else x.c end order by x.o)
                      from pg_catalog.jsonb_array_elements(t.columns) with ordinality x (c, o))
   where t.space = p_space and t.tool = p_tool and t.name = v_def.name;
  perform core.audit_add(v_uid, 'table.column_retired', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'column', p_column), p_space, p_tool);
end $$;

create or replace function public.dame_table_restore_column(p_space text, p_tool text, p_table text, p_column text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
  v_def core.tool_tables;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  if not exists (select 1 from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = p_column and c ? 'retired') then
    perform core.fail('bad_request', 'The table ' || v_def.name || ' has no retired field named ' || coalesce(pg_catalog.left(p_column, 50), '(none)') || '.', 400);
  end if;
  update core.tool_tables t
     set columns = (select pg_catalog.jsonb_agg(case when x.c ->> 'name' = p_column then x.c - 'retired' else x.c end order by x.o)
                      from pg_catalog.jsonb_array_elements(t.columns) with ordinality x (c, o))
   where t.space = p_space and t.tool = p_tool and t.name = v_def.name;
  perform core.audit_add(v_uid, 'table.column_restored', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'column', p_column), p_space, p_tool);
end $$;

create or replace function public.dame_table_retire(p_space text, p_tool text, p_table text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_tool_manager(p_space, p_tool);
  v_def  core.tool_tables;
  v_uses text;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  if v_def.retired_at is not null then
    return;
  end if;
  v_uses := core.live_uses(p_space, p_tool, v_def.name, null);
  if v_uses = 'yes' then
    perform core.fail('bad_request', 'The live page saves into the table ' || v_def.name || '. Retiring it now would stop the tool. '
      || 'First make a version live that no longer uses it, then retire it.', 400);
  end if;
  if v_uses = 'unknown' then
    perform core.fail('bad_request', 'The live version was uploaded before the site recorded which tables a page uses. '
      || 'Upload the page once more under Build (the same file will do) and make it live; then this can be retired safely.', 400);
  end if;
  update core.tool_tables set retired_at = pg_catalog.now() where space = p_space and tool = p_tool and name = v_def.name;
  perform core.audit_add(v_uid, 'table.retired', null, pg_catalog.jsonb_build_object('table', v_def.name), p_space, p_tool);
end $$;

create or replace function public.dame_table_restore(p_space text, p_tool text, p_table text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
  v_def core.tool_tables;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  if v_def.retired_at is null then
    return;
  end if;
  update core.tool_tables set retired_at = null where space = p_space and tool = p_tool and name = v_def.name;
  perform core.audit_add(v_uid, 'table.restored', null, pg_catalog.jsonb_build_object('table', v_def.name), p_space, p_tool);
end $$;

create or replace function public.dame_tables_list(p_space text, p_tool text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_tool_manager(p_space, p_tool);
  v_out  jsonb := '[]'::jsonb;
  v_live bigint;
  v_prev bigint;
  t      core.tool_tables;
begin
  for t in select * from core.tool_tables x where x.space = p_space and x.tool = p_tool order by x.name loop
    execute pg_catalog.format('select count(*) from %I.%I', core.tool_schema(p_space, p_tool, false), t.name) into v_live;
    execute pg_catalog.format('select count(*) from %I.%I', core.tool_schema(p_space, p_tool, true), t.name) into v_prev;
    v_out := v_out || pg_catalog.jsonb_build_object('name', t.name, 'sharing', t.sharing, 'columns', t.columns,
                                                    'rows', v_live, 'preview_rows', v_prev, 'retired_at', t.retired_at);
  end loop;
  return v_out;
end $$;

create or replace function public.dame_table_fields_set(p_space text, p_tool text, p_table text, p_fields jsonb) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_tool_manager(p_space, p_tool);
  v_def   core.tool_tables;
  v_new   jsonb := '[]'::jsonb;
  v_all   jsonb;
  v_names text[] := '{}';
  v_old   jsonb;
  v_col   jsonb;
  f       jsonb;
  v_label text;
  v_help  text;
  v_shown integer := 0;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  v_all := v_def.columns;
  v_def.columns := core.columns_live(v_all);
  if p_fields is null or pg_catalog.jsonb_typeof(p_fields) <> 'array'
     or pg_catalog.jsonb_array_length(p_fields) <> pg_catalog.jsonb_array_length(v_def.columns) then
    perform core.fail('bad_request', 'Give every field of the table once, in the order they should show: '
      || (select pg_catalog.string_agg(c ->> 'name', ', ') from pg_catalog.jsonb_array_elements(v_def.columns) c) || '.', 400);
  end if;
  for f in select * from pg_catalog.jsonb_array_elements(p_fields) loop
    if pg_catalog.jsonb_typeof(f) <> 'object' or pg_catalog.jsonb_typeof(f -> 'name') is distinct from 'string' then
      perform core.fail('bad_request', 'A field is given as { "name": ..., "label": ..., "hidden": ..., "required": ... }.', 400);
    end if;
    select c into v_old from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = f ->> 'name';
    if v_old is null then
      perform core.fail('bad_request', 'This table has no field named ' || pg_catalog.left(f ->> 'name', 50) || '.', 400);
    end if;
    if (f ->> 'name') = any (v_names) then
      perform core.fail('bad_request', 'The field ' || (f ->> 'name') || ' is given twice.', 400);
    end if;
    v_names := v_names || (f ->> 'name');
    -- Name and type never change here. The choices of a list may: checked like those of a new column.
    v_col := pg_catalog.jsonb_build_object('name', v_old ->> 'name', 'type', v_old ->> 'type');
    if v_old ->> 'type' = 'choice' then
      v_col := core.column_clean(v_col || pg_catalog.jsonb_build_object('choices', coalesce(f -> 'choices', v_old -> 'choices')));
    end if;
    if (f ? 'label' and pg_catalog.jsonb_typeof(f -> 'label') not in ('string', 'null'))
       or (f ? 'help' and pg_catalog.jsonb_typeof(f -> 'help') not in ('string', 'null'))
       or (f ? 'hidden' and pg_catalog.jsonb_typeof(f -> 'hidden') not in ('boolean', 'null'))
       or (f ? 'required' and pg_catalog.jsonb_typeof(f -> 'required') not in ('boolean', 'null')) then
      perform core.fail('bad_request', 'For ' || (f ->> 'name') || ': label and help are text, hidden and required are true or false.', 400);
    end if;
    v_label := pg_catalog.btrim(coalesce(f ->> 'label', ''));
    v_help := pg_catalog.btrim(coalesce(f ->> 'help', ''));
    if pg_catalog.length(v_label) > 60 or v_label ~ '[[:cntrl:]]' then
      perform core.fail('bad_request', 'The label of ' || (f ->> 'name') || ' is one line of at most 60 characters.', 400);
    end if;
    if pg_catalog.length(v_help) > 200 or v_help ~ '[[:cntrl:]]' then
      perform core.fail('bad_request', 'The help line of ' || (f ->> 'name') || ' is one line of at most 200 characters.', 400);
    end if;
    if coalesce((f ->> 'hidden')::boolean, false) and coalesce((f ->> 'required')::boolean, false) then
      perform core.fail('bad_request', 'The field ' || (f ->> 'name') || ' cannot be hidden and required at once: nobody could fill it in.', 400);
    end if;
    if v_label <> '' then v_col := v_col || pg_catalog.jsonb_build_object('label', v_label); end if;
    if v_help <> '' then v_col := v_col || pg_catalog.jsonb_build_object('help', v_help); end if;
    if coalesce((f ->> 'hidden')::boolean, false) then
      v_col := v_col || pg_catalog.jsonb_build_object('hidden', true);
    else
      v_shown := v_shown + 1;
    end if;
    if coalesce((f ->> 'required')::boolean, false) then v_col := v_col || pg_catalog.jsonb_build_object('required', true); end if;
    v_new := v_new || v_col;
  end loop;
  if v_shown = 0 then
    perform core.fail('bad_request', 'At least one field stays visible.', 400);
  end if;
  if v_new = v_def.columns then
    return;
  end if;
  -- Retired fields are not shown here: they keep their place at the end, untouched.
  update core.tool_tables
     set columns = v_new || coalesce((select pg_catalog.jsonb_agg(x.c order by x.o)
                                        from pg_catalog.jsonb_array_elements(v_all) with ordinality x (c, o) where x.c ? 'retired'), '[]'::jsonb)
   where space = p_space and tool = p_tool and name = v_def.name;
  perform core.audit_add(v_uid, 'table.fields_set', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'order', pg_catalog.array_to_string(v_names, ', '),
      'required', coalesce((select pg_catalog.string_agg(c ->> 'name', ', ') from pg_catalog.jsonb_array_elements(v_new) c where (c ->> 'required')::boolean), ''),
      'hidden', coalesce((select pg_catalog.string_agg(c ->> 'name', ', ') from pg_catalog.jsonb_array_elements(v_new) c where (c ->> 'hidden')::boolean), '')),
    p_space, p_tool);
end $$;

create or replace function public.dame_fields(p_space text, p_tool text, p_table text, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g     record := core.rows_gate(p_space, p_tool, p_preview);
  v_def core.tool_tables := core.table_live(p_space, p_tool, p_table);
begin
  return pg_catalog.jsonb_build_object('table', v_def.name, 'sharing', v_def.sharing, 'fields', v_def.columns);
end $$;

create or replace function public.dame_rows_list(p_space text, p_tool text, p_table text,
                                      p_options jsonb default '{}'::jsonb, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g        record := core.rows_gate(p_space, p_tool, p_preview);
  v_def    core.tool_tables := core.table_live(p_space, p_tool, p_table);
  v_gone   text[] := core.retired_names(p_space, p_tool, p_table);
  v_opts   jsonb := coalesce(p_options, '{}'::jsonb);
  v_where  text := '';
  v_sort   text;
  v_dir    text := 'asc';
  v_limit  integer := 100;
  v_offset integer := 0;
  v_key    text;
  v_type   text;
  v_out    jsonb;
begin
  if pg_catalog.jsonb_typeof(v_opts) <> 'object' then
    perform core.fail('bad_request', 'The options of a list are given as { "where": ..., "sort": ..., "limit": ... }.', 400);
  end if;
  if v_opts ? 'where' and pg_catalog.jsonb_typeof(v_opts -> 'where') <> 'null' then
    if pg_catalog.jsonb_typeof(v_opts -> 'where') <> 'object' then
      perform core.fail('bad_request', 'A filter is given as { "column": value }.', 400);
    end if;
    for v_key in select pg_catalog.jsonb_object_keys(v_opts -> 'where') loop
      v_type := core.column_sql(v_def.columns, v_key);
      if v_type is null or v_type = 'jsonb' or pg_catalog.jsonb_typeof(v_opts -> 'where' -> v_key) in ('object', 'array') then
        perform core.fail('bad_request', 'The list cannot be filtered on ' || pg_catalog.left(v_key, 50) || '. Filter on a column of the table, with one plain value.', 400);
      end if;
      -- The column name was just found in the table's definition; the value stays a parameter ($1).
      v_where := v_where || pg_catalog.format(' and t.%I is not distinct from ($1 ->> %L)::%s', v_key, v_key, v_type);
    end loop;
  end if;

  v_sort := coalesce(v_opts ->> 'sort', '-created_at');
  if pg_catalog.left(v_sort, 1) = '-' then
    v_dir := 'desc';
    v_sort := pg_catalog.substr(v_sort, 2);
  end if;
  if core.column_sql(v_def.columns, v_sort) is null or core.column_sql(v_def.columns, v_sort) = 'jsonb' then
    perform core.fail('bad_request', 'The list cannot be sorted on ' || pg_catalog.left(v_sort, 50) || '. Sort on a column of the table.', 400);
  end if;
  if (v_opts ? 'limit' and pg_catalog.jsonb_typeof(v_opts -> 'limit') <> 'number')
     or (v_opts ? 'offset' and pg_catalog.jsonb_typeof(v_opts -> 'offset') <> 'number') then
    perform core.fail('bad_request', 'limit and offset are numbers.', 400);
  end if;
  v_limit := least(greatest(coalesce((v_opts ->> 'limit')::numeric, 100), 1), 1000)::integer;
  v_offset := least(greatest(coalesce((v_opts ->> 'offset')::numeric, 0), 0), 10000000)::integer;

  if v_def.sharing = 'private' then
    v_where := v_where || ' and t.owner = $2';
  end if;
  begin
    execute pg_catalog.format(
      'select coalesce(pg_catalog.jsonb_agg(q.j order by q.n), ''[]''::jsonb) from ('
      || 'select pg_catalog.to_jsonb(t) - $5 as j, pg_catalog.row_number() over (order by t.%I %s nulls last, t.id) as n '
      || 'from %I.%I t where true%s order by t.%I %s nulls last, t.id limit $3 offset $4) q',
      v_sort, v_dir, core.tool_schema(p_space, p_tool, coalesce(p_preview, false)), v_def.name, v_where, v_sort, v_dir)
      into v_out using v_opts -> 'where', g.uid, v_limit, v_offset, v_gone;
  exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow or numeric_value_out_of_range then
    perform core.fail('bad_request', 'A filter value does not fit its column (for example text where a number is expected).', 400);
  end;
  return v_out;
end $$;

create or replace function public.dame_rows_get(p_space text, p_tool text, p_table text, p_id uuid, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g     record := core.rows_gate(p_space, p_tool, p_preview);
  v_def core.tool_tables := core.table_live(p_space, p_tool, p_table);
  v_gone   text[] := core.retired_names(p_space, p_tool, p_table);
  v_row jsonb;
begin
  execute pg_catalog.format('select pg_catalog.to_jsonb(t) from %I.%I t where t.id = $1',
                            core.tool_schema(p_space, p_tool, coalesce(p_preview, false)), v_def.name)
    into v_row using p_id;
  if v_row is null or (v_def.sharing = 'private' and (v_row ->> 'owner')::uuid <> g.uid) then
    perform core.fail('bad_request', 'This row was not found. It may have been deleted: reload the list.', 400);
  end if;
  return v_row - v_gone;
end $$;

create or replace function public.dame_rows_add(p_space text, p_tool text, p_table text, p_row jsonb, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g      record := core.rows_gate(p_space, p_tool, p_preview);
  v_def  core.tool_tables := core.table_live(p_space, p_tool, p_table);
  v_gone   text[] := core.retired_names(p_space, p_tool, p_table);
  v_max  bigint;
  v_used bigint;
  v_new  jsonb;
  v_row  jsonb;
begin
  if v_def.sharing = 'reference' and not g.manager then
    perform core.fail('not_allowed', 'Only the tool''s managers can change this table.');
  end if;
  if g.rank < 2 then
    perform core.fail('not_allowed', 'Your level on this tool lets you read, not add. Ask the tool''s manager for the level "contribute".');
  end if;
  v_new := core.row_clean(v_def.columns, p_row)
        || pg_catalog.jsonb_build_object('id', pg_catalog.gen_random_uuid(), 'owner', g.uid,
             'created_at', pg_catalog.now(), 'updated_at', pg_catalog.now(), 'updated_by', g.uid);
  perform core.row_required(v_def.columns, v_new);

  -- One statement counts and checks, so two people adding at once cannot both take the last free row.
  v_max := (core.quota_limits(p_space)).max_rows;
  insert into core.space_quotas (space) values (p_space) on conflict (space) do nothing;
  update core.space_quotas q set rows_used = q.rows_used + 1
   where q.space = p_space and q.rows_used < v_max returning q.rows_used into v_used;
  if v_used is null then
    perform core.fail('quota_full', 'This cannot be saved: the space has reached its limit of ' || v_max || ' rows in the database. '
      || 'Nothing is lost. Tell the admin of the space: he can delete rows that are not needed, or ask IT for more.', 400);
  end if;

  execute pg_catalog.format(
    'insert into %1$I.%2$I as t select * from pg_catalog.jsonb_populate_record(null::%1$I.%2$I, $1) returning pg_catalog.to_jsonb(t)',
    core.tool_schema(p_space, p_tool, coalesce(p_preview, false)), v_def.name)
    into v_row using v_new;
  return v_row - v_gone;
end $$;

create or replace function public.dame_rows_update(p_space text, p_tool text, p_table text, p_id uuid, p_patch jsonb, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g        record := core.rows_gate(p_space, p_tool, p_preview);
  v_def    core.tool_tables := core.table_live(p_space, p_tool, p_table);
  v_gone   text[] := core.retired_names(p_space, p_tool, p_table);
  v_schema text := core.tool_schema(p_space, p_tool, coalesce(p_preview, false));
  v_old    jsonb;
  v_patch  jsonb;
  v_mine   boolean;
  v_set    text;
  v_row    jsonb;
begin
  execute pg_catalog.format('select pg_catalog.to_jsonb(t) from %I.%I t where t.id = $1 for update', v_schema, v_def.name)
    into v_old using p_id;
  v_mine := v_old is not null and (v_old ->> 'owner')::uuid = g.uid;
  if v_old is null or (v_def.sharing = 'private' and not v_mine) then
    perform core.fail('bad_request', 'This row was not found. It may have been deleted: reload the list.', 400);
  end if;
  if v_def.sharing = 'reference' and not g.manager then
    perform core.fail('not_allowed', 'Only the tool''s managers can change this table.');
  end if;
  if g.rank < 2 then
    perform core.fail('not_allowed', 'Your level on this tool lets you read, not change. Ask the tool''s manager for the level "contribute".');
  end if;
  if v_def.sharing = 'team' and not v_mine and g.rank < 3 then
    perform core.fail('not_allowed', 'Your level lets you change your own rows only. Changing another person''s row needs the level "edit".');
  end if;

  v_patch := core.row_clean(v_def.columns, p_patch);
  if v_patch = '{}'::jsonb then
    return v_old - v_gone;
  end if;
  perform core.row_required(v_def.columns, v_old || v_patch);
  select pg_catalog.string_agg(pg_catalog.format('%1$I = n.%1$I', k), ', ') into v_set
    from pg_catalog.jsonb_object_keys(v_patch) k;
  execute pg_catalog.format(
    'update %1$I.%2$I t set %3$s, updated_at = pg_catalog.now(), updated_by = $3 '
    || 'from pg_catalog.jsonb_populate_record(null::%1$I.%2$I, $1) n where t.id = $2 returning pg_catalog.to_jsonb(t)',
    v_schema, v_def.name, v_set)
    into v_row using v_old || v_patch, p_id, g.uid;
  return v_row - v_gone;
end $$;

create or replace function public.dame_rows_remove(p_space text, p_tool text, p_table text, p_id uuid, p_preview boolean default false) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  g        record := core.rows_gate(p_space, p_tool, p_preview);
  v_def    core.tool_tables := core.table_live(p_space, p_tool, p_table);
  v_gone   text[] := core.retired_names(p_space, p_tool, p_table);
  v_schema text := core.tool_schema(p_space, p_tool, coalesce(p_preview, false));
  v_owner  uuid;
begin
  execute pg_catalog.format('select t.owner from %I.%I t where t.id = $1 for update', v_schema, v_def.name)
    into v_owner using p_id;
  if v_owner is null or (v_def.sharing = 'private' and v_owner <> g.uid) then
    perform core.fail('bad_request', 'This row was not found. It may have been deleted already: reload the list.', 400);
  end if;
  if v_def.sharing = 'reference' and not g.manager then
    perform core.fail('not_allowed', 'Only the tool''s managers can change this table.');
  end if;
  if v_def.sharing = 'private' and g.rank < 2 then
    perform core.fail('not_allowed', 'Your level on this tool lets you read, not delete. Ask the tool''s manager for the level "contribute".');
  end if;
  if v_def.sharing = 'team' and g.rank < 4 then
    perform core.fail('not_allowed', 'Deleting a row needs the level "approve". Ask the tool''s manager.');
  end if;
  execute pg_catalog.format('delete from %I.%I t where t.id = $1', v_schema, v_def.name) using p_id;
  update core.space_quotas q set rows_used = case when q.rows_used > 0 then q.rows_used - 1 else 0 end where q.space = p_space;
end $$;

create or replace function public.dame_version_begin(p_space text, p_tool text, p_files jsonb, p_note text, p_tables jsonb default null) returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid     uuid := core.require_tool_manager(p_space, p_tool);
  v_total   bigint := 0;
  v_clean   jsonb := '[]'::jsonb;
  v_names   text[] := '{}';
  v_version integer;
  f         jsonb;
  v_size    bigint;
begin
  if p_files is null or pg_catalog.jsonb_typeof(p_files) <> 'array'
     or pg_catalog.jsonb_array_length(p_files) not between 1 and 50 then
    perform core.fail('bad_request', 'A version has 1 to 50 pages.', 400);
  end if;
  for f in select * from pg_catalog.jsonb_array_elements(p_files) loop
    if pg_catalog.jsonb_typeof(f) <> 'object' or not core.page_ok(f ->> 'name') then
      perform core.fail('bad_request', 'A page name uses small letters, digits, dot, dash or underscore and ends in .html.', 400);
    end if;
    if (f ->> 'name') = any (v_names) then
      perform core.fail('bad_request', 'Two pages have the same name: ' || (f ->> 'name'), 400);
    end if;
    if coalesce(f ->> 'sha256', '') !~ '^[0-9a-f]{64}$' or coalesce(f ->> 'size', '') !~ '^[0-9]{1,12}$' then
      perform core.fail('bad_request', 'The upload is not in the expected form. Reload the page and try again.', 400);
    end if;
    v_size := (f ->> 'size')::bigint;
    if v_size < 1 or v_size > 20971520 then
      perform core.fail('bad_request', 'The page ' || (f ->> 'name') || ' is larger than 20 MB.', 400);
    end if;
    v_total := v_total + v_size;
    v_names := v_names || (f ->> 'name');
    v_clean := v_clean || pg_catalog.jsonb_build_object('name', f ->> 'name', 'size', v_size, 'sha256', f ->> 'sha256');
  end loop;
  if not ('index.html' = any (v_names)) then
    perform core.fail('bad_request', 'A tool needs a page named index.html.', 400);
  end if;
  if v_total > 209715200 then
    perform core.fail('bad_request', 'The version is larger than 200 MB.', 400);
  end if;

  -- What the page declares it uses: { "table": ["column", ...] } (null instead of the list = the columns are not known).
  -- Kept with the version, so that retiring a field and rolling back know what each version needs.
  if p_tables is not null then
    if pg_catalog.jsonb_typeof(p_tables) <> 'object' or pg_catalog.length(p_tables::text) > 60000
       or exists (select 1 from pg_catalog.jsonb_each(p_tables) e
                   where not core.name_ok(e.key) or pg_catalog.jsonb_typeof(e.value) not in ('array', 'null')
                      or (pg_catalog.jsonb_typeof(e.value) = 'array' and exists (
                            select 1 from pg_catalog.jsonb_array_elements(e.value) c
                             where pg_catalog.jsonb_typeof(c) <> 'string' or not core.name_ok(c #>> '{}')))) then
      perform core.fail('bad_request', 'The list of tables of this upload is not in the expected form. Reload the page and try again.', 400);
    end if;
  end if;

  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  -- An upload that was started and never finished is given up.
  update core.tool_versions set state = 'discarded'
   where space = p_space and tool = p_tool and state = 'uploading';
  select coalesce(max(v.version), 0) + 1 into v_version from core.tool_versions v
   where v.space = p_space and v.tool = p_tool;
  insert into core.tool_versions (space, tool, version, note, files, total_bytes, created_by, tables)
  values (p_space, p_tool, v_version, core.clean_text(p_note, 200), v_clean, v_total, v_uid, p_tables);
  return v_version;
end $$;

create or replace function public.dame_version_seal(p_space text, p_tool text, p_version integer) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid     uuid := core.require_tool_manager(p_space, p_tool);
  v_row     core.tool_versions;
  v_missing text;
begin
  select * into v_row from core.tool_versions v
   where v.space = p_space and v.tool = p_tool and v.version = p_version for update;
  if v_row.version is null or v_row.state <> 'uploading' or v_row.created_by <> v_uid then
    perform core.fail('bad_request', 'This upload was not found or was replaced by a newer one. Upload again.', 400);
  end if;
  select pg_catalog.string_agg(f ->> 'name', ', ') into v_missing
    from pg_catalog.jsonb_array_elements(v_row.files) f
   where not exists (
     select 1 from storage.objects o
      where o.bucket_id = 'tools'
        and o.name = p_space || '/' || p_tool || '/' || p_version::text || '/' || (f ->> 'name')
        and coalesce(o.metadata ->> 'size', f ->> 'size') = (f ->> 'size'));
  if v_missing is not null then
    perform core.fail('bad_request', 'These pages did not arrive completely: ' || v_missing || '. Upload again.', 400);
  end if;
  -- It becomes the preview: what its page uses must be there (retired fields and tables come back).
  perform core.version_fits(v_uid, p_space, p_tool, p_version);
  update core.tool_versions set state = 'ready', sealed_at = pg_catalog.now()
   where space = p_space and tool = p_tool and version = p_version;
  update core.tools set preview_version = p_version where space = p_space and id = p_tool;
  perform core.audit_add(v_uid, 'version.uploaded', null,
    pg_catalog.jsonb_build_object('version', p_version, 'pages', pg_catalog.jsonb_array_length(v_row.files),
                                  'note', v_row.note), p_space, p_tool);
end $$;

create or replace function public.dame_version_preview(p_space text, p_tool text, p_version integer) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
begin
  if p_version is not null and not exists (
       select 1 from core.tool_versions v
        where v.space = p_space and v.tool = p_tool and v.version = p_version and v.state = 'ready') then
    perform core.fail('bad_request', 'This version was not found. Reload the page.', 400);
  end if;
  if p_version is not null then
    perform core.version_fits(v_uid, p_space, p_tool, p_version);
  end if;
  update core.tools set preview_version = p_version where space = p_space and id = p_tool;
end $$;

create or replace function public.dame_version_make_live(p_space text, p_tool text, p_version integer) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
  v_old integer;
begin
  select t.live_version into v_old from core.tools t where t.space = p_space and t.id = p_tool for update;
  if p_version is null or not exists (
       select 1 from core.tool_versions v
        where v.space = p_space and v.tool = p_tool and v.version = p_version and v.state = 'ready') then
    perform core.fail('bad_request', 'This version was not found. Reload the page.', 400);
  end if;
  if v_old is not distinct from p_version then
    return;
  end if;
  -- What this version needs must be there: retired fields and tables come back, deleted ones stop the step.
  perform core.version_fits(v_uid, p_space, p_tool, p_version);
  update core.tools
     set live_version = p_version,
         preview_version = case when preview_version = p_version then null else preview_version end
   where space = p_space and id = p_tool;
  perform core.audit_add(v_uid,
    case when v_old is not null and p_version < v_old then 'version.rolled_back' else 'version.made_live' end,
    null, pg_catalog.jsonb_build_object('from', coalesce(v_old::text, 'none'), 'to', p_version::text), p_space, p_tool);
end $$;

create or replace function public.dame_tool_help_get(p_space text, p_tool text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_tool(p_space, p_tool, 'read');
  v_tool core.tools;
begin
  select * into v_tool from core.tools t where t.space = p_space and t.id = p_tool;
  return pg_catalog.jsonb_build_object(
    'name', v_tool.name,
    'description', v_tool.description,
    'text', v_tool.help_text,
    'by', (select p.name from core.profiles p where p.id = v_tool.help_by),
    'at', v_tool.help_at,
    'live', v_tool.live_version is not null,
    'level', core.tool_level(v_uid, p_space, p_tool),
    'tables', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('name', tt.name, 'sharing', tt.sharing) order by tt.name)
                          from core.tool_tables tt where tt.space = p_space and tt.tool = p_tool and tt.retired_at is null), '[]'::jsonb));
end $$;

-- Rights: nobody by default, then signed-in people, as for every dame_* function.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('dame_version_begin', 'dame_table_retire_column',
             'dame_table_restore_column', 'dame_table_retire', 'dame_table_restore')
  loop
    execute pg_catalog.format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute pg_catalog.format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;

commit;

-- Must show no rows.
select * from core.security_check();

-- Says yes only after db/upgrade-4-rename.sql has run as well.
select case when t.fingerprint = '05bbc8799943100e8eaa213f7eba10b8' then 'yes' else 'no' end as final_version,
       t.fingerprint, '05bbc8799943100e8eaa213f7eba10b8' as expected, t.parts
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
