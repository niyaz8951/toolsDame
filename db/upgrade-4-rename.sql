-- db/upgrade-4-rename.sql - for the live database only: renaming a column
-- (review step R4, 2026-11-30).
--   1. New: dame_table_rename_column (values stay; the column keeps answering
--      to its old name) and dame_table_old_name_drop (ends that, once the
--      live page no longer uses the old name), with two helpers.
--   2. Changed: the data service answers to a renamed column's old name in
--      every call; field settings, adding a column, retiring and the check
--      before a version goes live know about old names.
-- No table is changed and no data is touched by running this file.
-- Serves: contracts 5 (Data), 6 (Releases), 7 (Audit).
-- Must not change: only for the live database; a new database gets all of
-- this from db/install.sql. It can be run twice without harm.
--
-- Before this file: db/upgrade-1-shares.sql, db/upgrade-2-fields.sql and
-- db/upgrade-3-retire.sql must have run. This file says so if they have not.
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows. The last result says no until db/upgrade-5-savecheck.sql has run too.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regprocedure('public.dame_table_retire(text,text,text)') is null then
    raise exception 'Run db/upgrade-1-shares.sql, db/upgrade-2-fields.sql and db/upgrade-3-retire.sql first, in that order, then this file.';
  end if;
end $$;

create or replace function core.column_real(p_columns jsonb, p_name text) returns text
language sql immutable set search_path = '' as $$
  select coalesce((select c ->> 'name' from pg_catalog.jsonb_array_elements(p_columns) c where c ->> 'was' = p_name limit 1), p_name);
$$;

create or replace function core.row_out(p_columns jsonb, p_row jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select p_row || coalesce((select pg_catalog.jsonb_object_agg(c ->> 'was', p_row -> (c ->> 'name'))
                              from pg_catalog.jsonb_array_elements(p_columns) c where c ? 'was' and p_row ? (c ->> 'name')), '{}'::jsonb);
$$;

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
      perform core.fail('bad_request', 'This table has no column named ' || pg_catalog.left(v_key, 50) || '. Its columns: '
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
  -- A page that names the column by the name it had before it was renamed uses it too.
  if exists (select 1 from core.tool_tables t, pg_catalog.jsonb_array_elements(t.columns) c
              where t.space = p_space and t.tool = p_tool and t.name = p_table
                and c ->> 'name' = p_column and (v_tables -> p_table) ? (c ->> 'was')) then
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
          -- Renamed since: the column still answers to the name this version uses.
          select c into v_entry from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'was' = v_col;
          if v_entry is not null then
            v_col := v_entry ->> 'name';
          end if;
        end if;
        if v_entry is null then
          perform core.fail('bad_request', 'Version ' || p_version || ' uses the field ' || v_col || ' of ' || v_name || ', which is no longer there: it was deleted for good, or renamed and its old name given up. '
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
  if exists (select 1 from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'was' = v_col ->> 'name') then
    perform core.fail('bad_request', 'A field of this table was called ' || (v_col ->> 'name') || ' before it was renamed, and still answers to that name. Use another name, or give up the old name under Data first.', 400);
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
    if v_old ? 'was' then v_col := v_col || pg_catalog.jsonb_build_object('was', v_old -> 'was'); end if;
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

create or replace function public.dame_table_rename_column(p_space text, p_tool text, p_table text, p_column text, p_new text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
  v_def core.tool_tables;
  v_col jsonb;
  v_was text;
  s     text;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  if v_def.retired_at is not null then
    perform core.fail('bad_request', 'The table ' || v_def.name || ' is retired. Bring it back first.', 400);
  end if;
  select c into v_col from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = p_column;
  if v_col is null or v_col ? 'retired' then
    perform core.fail('bad_request', 'The table ' || v_def.name || ' has no field named ' || coalesce(pg_catalog.left(p_column, 50), '(none)') || ' that could be renamed.', 400);
  end if;
  if not core.name_ok(p_new) then
    perform core.fail('bad_request', 'A field name starts with a small letter and uses small letters, digits and underscore (2 to 41 characters), like unit_price.', 400);
  end if;
  if core.is_standard_column(p_new) then
    perform core.fail('bad_request', 'Every table already has the columns id, owner, created_at, updated_at and updated_by. Choose another name than ' || p_new || '.', 400);
  end if;
  if p_new = p_column then
    return;
  end if;
  if exists (select 1 from pg_catalog.jsonb_array_elements(v_def.columns) c
              where c ->> 'name' <> p_column and (c ->> 'name' = p_new or c ->> 'was' = p_new)) then
    perform core.fail('bad_request', 'This table already has a field named ' || p_new || ' (it may be retired, or the old name of a renamed field). Choose another name.', 400);
  end if;
  -- One old name at most: the name the page people use knows. Renamed back to it, nothing is left to answer to.
  v_was := coalesce(v_col ->> 'was', p_column);
  foreach s in array array[core.tool_schema(p_space, p_tool, false), core.tool_schema(p_space, p_tool, true)] loop
    execute pg_catalog.format('alter table %I.%I rename column %I to %I', s, v_def.name, p_column, p_new);
  end loop;
  update core.tool_tables t
     set columns = (select pg_catalog.jsonb_agg(case when x.c ->> 'name' = p_column
                             then (x.c - 'was') || pg_catalog.jsonb_build_object('name', p_new)
                                  || case when v_was <> p_new then pg_catalog.jsonb_build_object('was', v_was) else '{}'::jsonb end
                             else x.c end order by x.o)
                      from pg_catalog.jsonb_array_elements(t.columns) with ordinality x (c, o))
   where t.space = p_space and t.tool = p_tool and t.name = v_def.name;
  perform core.audit_add(v_uid, 'table.column_renamed', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'from', p_column, 'to', p_new), p_space, p_tool);
end $$;

create or replace function public.dame_table_old_name_drop(p_space text, p_tool text, p_table text, p_column text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_tool_manager(p_space, p_tool);
  v_def  core.tool_tables;
  v_was  text;
  v_uses text;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  select c ->> 'was' into v_was from pg_catalog.jsonb_array_elements(v_def.columns) c where c ->> 'name' = p_column;
  if v_was is null then
    perform core.fail('bad_request', 'The field ' || coalesce(pg_catalog.left(p_column, 50), '(none)') || ' of ' || v_def.name || ' has no old name.', 400);
  end if;
  v_uses := core.live_uses(p_space, p_tool, v_def.name, v_was);
  if v_uses = 'yes' then
    perform core.fail('bad_request', 'The live page still calls this field ' || v_was || '. Giving up the old name now would stop people from saving. '
      || 'First make a version live that uses the name ' || p_column || '.', 400);
  end if;
  if v_uses = 'unknown' then
    perform core.fail('bad_request', 'The live version was uploaded before the site recorded which fields a page uses. '
      || 'Upload the page once more under Build and make it live; then the old name can be given up safely.', 400);
  end if;
  update core.tool_tables t
     set columns = (select pg_catalog.jsonb_agg(case when x.c ->> 'name' = p_column then x.c - 'was' else x.c end order by x.o)
                      from pg_catalog.jsonb_array_elements(t.columns) with ordinality x (c, o))
   where t.space = p_space and t.tool = p_tool and t.name = v_def.name;
  perform core.audit_add(v_uid, 'table.old_name_dropped', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'column', p_column, 'old_name', v_was), p_space, p_tool);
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
      v_type := core.column_sql(v_def.columns, core.column_real(v_def.columns, v_key));
      if v_type is null or v_type = 'jsonb' or pg_catalog.jsonb_typeof(v_opts -> 'where' -> v_key) in ('object', 'array') then
        perform core.fail('bad_request', 'The list cannot be filtered on ' || pg_catalog.left(v_key, 50) || '. Filter on a column of the table, with one plain value.', 400);
      end if;
      -- The column name was just found in the table's definition; the value stays a parameter ($1).
      v_where := v_where || pg_catalog.format(' and t.%I is not distinct from ($1 ->> %L)::%s', core.column_real(v_def.columns, v_key), v_key, v_type);
    end loop;
  end if;

  v_sort := coalesce(v_opts ->> 'sort', '-created_at');
  if pg_catalog.left(v_sort, 1) = '-' then
    v_dir := 'desc';
    v_sort := pg_catalog.substr(v_sort, 2);
  end if;
  v_sort := core.column_real(v_def.columns, v_sort);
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
      || 'select core.row_out($6, pg_catalog.to_jsonb(t) - $5) as j, pg_catalog.row_number() over (order by t.%I %s nulls last, t.id) as n '
      || 'from %I.%I t where true%s order by t.%I %s nulls last, t.id limit $3 offset $4) q',
      v_sort, v_dir, core.tool_schema(p_space, p_tool, coalesce(p_preview, false)), v_def.name, v_where, v_sort, v_dir)
      into v_out using v_opts -> 'where', g.uid, v_limit, v_offset, v_gone, v_def.columns;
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
  return core.row_out(v_def.columns, v_row - v_gone);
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
  return core.row_out(v_def.columns, v_row - v_gone);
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
    return core.row_out(v_def.columns, v_old - v_gone);
  end if;
  perform core.row_required(v_def.columns, v_old || v_patch);
  select pg_catalog.string_agg(pg_catalog.format('%1$I = n.%1$I', k), ', ') into v_set
    from pg_catalog.jsonb_object_keys(v_patch) k;
  execute pg_catalog.format(
    'update %1$I.%2$I t set %3$s, updated_at = pg_catalog.now(), updated_by = $3 '
    || 'from pg_catalog.jsonb_populate_record(null::%1$I.%2$I, $1) n where t.id = $2 returning pg_catalog.to_jsonb(t)',
    v_schema, v_def.name, v_set)
    into v_row using v_old || v_patch, p_id, g.uid;
  return core.row_out(v_def.columns, v_row - v_gone);
end $$;

-- Rights: nobody by default, then signed-in people, as for every dame_* function.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('dame_table_rename_column', 'dame_table_old_name_drop')
  loop
    execute pg_catalog.format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute pg_catalog.format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;

commit;

-- Must show no rows.
select * from core.security_check();

-- Says yes only after db/upgrade-5-savecheck.sql has run as well.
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
