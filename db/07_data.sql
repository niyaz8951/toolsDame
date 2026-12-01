-- db/07_data.sql - a tool's tables and the one data service.
-- Tables are made from the site (a name, columns from a fixed list of types,
-- a sharing preset). Every tool reads and writes rows through the same five
-- functions. Nobody types SQL.
-- Serves: contract 5 (Data) and SECURITY "Database" (dynamic SQL only here:
-- every identifier checked against a pattern and against core.tool_tables,
-- then quoted with format('%I'); every value passed as a parameter).
-- Must not change: a tool's tables live in its own schema t_<space>__<tool>;
-- the preview has its own copy p_<space>__<tool>. No table is reachable
-- except through dame_rows_*. The five standard columns (id, owner,
-- created_at, updated_at, updated_by) are set by these functions, never by a tool.
-- How to run: as part of db/install.sql (psql), or pasted in number
-- order. Only into an empty database; see db/README.md.

-- ---------------------------------------------------------------------------
-- 1. Helpers
-- ---------------------------------------------------------------------------

-- A table or column name: a small letter, then small letters, digits, underscore.
create function core.name_ok(p_name text) returns boolean
language sql immutable set search_path = '' as $$
  select p_name is not null and p_name ~ '^[a-z][a-z0-9_]{1,40}$';
$$;

create function core.is_standard_column(p_name text) returns boolean
language sql immutable set search_path = '' as $$
  select p_name in ('id', 'owner', 'created_at', 'updated_at', 'updated_by');
$$;

-- The schema that holds a tool's tables (live) or its preview copy.
create function core.tool_schema(p_space text, p_tool text, p_preview boolean) returns text
language sql immutable set search_path = '' as $$
  select case when p_preview then 'p_' else 't_' end
      || pg_catalog.replace(p_space, '-', '_') || '__' || pg_catalog.replace(p_tool, '-', '_');
$$;

-- The database type behind each of the platform's column types. Fixed list.
create function core.type_sql(p_type text) returns text
language sql immutable set search_path = '' as $$
  select case p_type
    when 'text' then 'text' when 'longtext' then 'text' when 'choice' then 'text'
    when 'number' then 'numeric' when 'bool' then 'boolean' when 'date' then 'date'
    when 'person' then 'uuid' when 'json' then 'jsonb' end;
$$;

-- The database type of a column of this table, standard columns included; null if there is none.
create function core.column_sql(p_columns jsonb, p_name text) returns text
language sql immutable set search_path = '' as $$
  select case
    when p_name in ('id', 'owner', 'updated_by') then 'uuid'
    when p_name in ('created_at', 'updated_at') then 'timestamptz'
    else (select core.type_sql(c ->> 'type') from pg_catalog.jsonb_array_elements(p_columns) c where c ->> 'name' = p_name)
  end;
$$;

-- Checks one column as a person or a dame.json wrote it; returns it in the stored form.
create function core.column_clean(p_col jsonb) returns jsonb
language plpgsql volatile set search_path = '' as $$
declare
  v_name    text := p_col ->> 'name';
  v_type    text := p_col ->> 'type';
  v_choices jsonb := p_col -> 'choices';
  c         jsonb;
begin
  if p_col is null or pg_catalog.jsonb_typeof(p_col) <> 'object' then
    perform core.fail('bad_request', 'A column needs a name and a type.', 400);
  end if;
  if not core.name_ok(v_name) then
    perform core.fail('bad_request', 'A column name starts with a small letter and uses small letters, digits and underscore (2 to 41 characters): ' || coalesce(pg_catalog.left(v_name, 50), '(empty)'), 400);
  end if;
  if core.is_standard_column(v_name) then
    perform core.fail('bad_request', 'Every table already has the columns id, owner, created_at, updated_at and updated_by. Choose another name than ' || v_name || '.', 400);
  end if;
  if v_type = 'file' then
    perform core.fail('bad_request', 'File columns are not built yet. Leave ' || v_name || ' out for now.', 400);
  end if;
  if core.type_sql(v_type) is null then
    perform core.fail('bad_request', 'The column ' || v_name || ' needs one of these types: text, longtext, number, bool, date, choice, person, json.', 400);
  end if;
  if v_type <> 'choice' then
    return pg_catalog.jsonb_build_object('name', v_name, 'type', v_type);
  end if;
  if v_choices is null or pg_catalog.jsonb_typeof(v_choices) <> 'array'
     or pg_catalog.jsonb_array_length(v_choices) not between 1 and 50 then
    perform core.fail('bad_request', 'The choice column ' || v_name || ' needs 1 to 50 choices.', 400);
  end if;
  for c in select * from pg_catalog.jsonb_array_elements(v_choices) loop
    if pg_catalog.jsonb_typeof(c) <> 'string' or pg_catalog.length(c #>> '{}') not between 1 and 60
       or (c #>> '{}') ~ '[[:cntrl:]]' then
      perform core.fail('bad_request', 'Each choice of ' || v_name || ' is a text of 1 to 60 characters.', 400);
    end if;
  end loop;
  if (select count(distinct x) from pg_catalog.jsonb_array_elements_text(v_choices) x) <> pg_catalog.jsonb_array_length(v_choices) then
    perform core.fail('bad_request', 'The choices of ' || v_name || ' must all be different.', 400);
  end if;
  return pg_catalog.jsonb_build_object('name', v_name, 'type', v_type, 'choices', v_choices);
end $$;

-- The stored definition of a tool's table, or a refusal that names the tables there are.
create function core.table_def(p_space text, p_tool text, p_table text) returns core.tool_tables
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

-- Retiring (review step R3). A column or a table that is no longer wanted is
-- first RETIRED: tools no longer see it, what was saved in it is kept, and it
-- can be brought back. Only a retired column or table can be deleted for good.
-- A retired column carries "retired": "<when>" in its entry of
-- core.tool_tables.columns; a retired table has retired_at set.

-- The columns tools work with: those not retired, in order.
create function core.columns_live(p_columns jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select coalesce(pg_catalog.jsonb_agg(x.c order by x.o), '[]'::jsonb)
    from pg_catalog.jsonb_array_elements(p_columns) with ordinality x (c, o)
   where not (x.c ? 'retired');
$$;

-- The names of a table's retired columns: taken out of every row a tool gets.
create function core.retired_names(p_space text, p_tool text, p_table text) returns text[]
language sql stable set search_path = '' as $$
  select coalesce(pg_catalog.array_agg(c ->> 'name'), '{}'::text[])
    from core.tool_tables t, pg_catalog.jsonb_array_elements(t.columns) c
   where t.space = p_space and t.tool = p_tool and t.name = p_table and c ? 'retired';
$$;

-- The table as tools work with it: refused when the table is retired; only its live columns.
create function core.table_live(p_space text, p_tool text, p_table text) returns core.tool_tables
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

-- Does the page people use need this table (p_column null) or this column?
-- 'no', 'yes', or 'unknown' when the live version was uploaded before the
-- site recorded what a page uses. What a version uses is what its page
-- declared at upload (core.tool_versions.tables); it helps against mistakes
-- and is no security rule: a manager may do anything inside his tool anyway.
create function core.live_uses(p_space text, p_tool text, p_table text, p_column text) returns text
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

-- Before a version becomes the preview or goes live: everything its page
-- declared must be there. What was retired since is brought back (its values
-- were kept); what was deleted for good stops the step, in words. This is
-- what makes a roll back safe.
create function core.version_fits(p_uid uuid, p_space text, p_tool text, p_version integer) returns void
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

-- Renaming (review step R4). A renamed column keeps its values and, in its
-- entry, the name it had before ("was"). The data service answers to both
-- names, so a page written with the old name keeps working until it is
-- replaced. A column has one old name at most.

-- The real name behind a name a tool sent: the name itself, or the column that was called so.
create function core.column_real(p_columns jsonb, p_name text) returns text
language sql immutable set search_path = '' as $$
  select coalesce((select c ->> 'name' from pg_catalog.jsonb_array_elements(p_columns) c where c ->> 'was' = p_name limit 1), p_name);
$$;

-- A row as a tool gets it: each renamed column also under its old name.
create function core.row_out(p_columns jsonb, p_row jsonb) returns jsonb
language sql immutable set search_path = '' as $$
  select p_row || coalesce((select pg_catalog.jsonb_object_agg(c ->> 'was', p_row -> (c ->> 'name'))
                              from pg_catalog.jsonb_array_elements(p_columns) c where c ? 'was' and p_row ? (c ->> 'name')), '{}'::jsonb);
$$;

-- Checks the values a tool sent for one row against the table's columns.
-- Returns only known columns, in a form the database can store. The five
-- standard columns are ignored: the platform sets them.
create function core.row_clean(p_columns jsonb, p_in jsonb) returns jsonb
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

-- Field settings (label, help, hidden, required) live inside each column's
-- entry in core.tool_tables.columns, next to name, type and choices. They are
-- set on the site by the tool's manager; a tool reads them with dame_fields.

-- Refuses a row that leaves a required field empty. Called with the whole row
-- as it will be stored. A hidden field is never required. Never a NOT NULL in
-- the table: rows saved before the field became required stay valid until
-- they are next changed.
create function core.row_required(p_columns jsonb, p_row jsonb) returns void
language plpgsql volatile set search_path = '' as $$
declare
  c jsonb;
  v jsonb;
begin
  for c in select * from pg_catalog.jsonb_array_elements(p_columns) loop
    if coalesce((c ->> 'required')::boolean, false) and not coalesce((c ->> 'hidden')::boolean, false) then
      v := p_row -> (c ->> 'name');
      if v is null or pg_catalog.jsonb_typeof(v) = 'null'
         or (pg_catalog.jsonb_typeof(v) = 'string' and pg_catalog.btrim(v #>> '{}') = '') then
        perform core.fail('bad_request', 'Fill in "' || coalesce(c ->> 'label',
            pg_catalog.upper(pg_catalog.left(c ->> 'name', 1)) || pg_catalog.replace(pg_catalog.substr(c ->> 'name', 2), '_', ' '))
          || '": it must not stay empty.', 400);
      end if;
    end if;
  end loop;
end $$;

-- Who is calling and what may he do here. The preview is for managers and
-- works on the preview copy of the tables; there a manager may do everything.
-- A paused tool (10_guard.sql) reaches none of its live data, whoever asks.
--   rank: 1 read, 2 contribute, 3 edit, 4 approve.
create function core.rows_gate(p_space text, p_tool text, p_preview boolean,
                               out uid uuid, out rank integer, out manager boolean) returns record
language plpgsql volatile set search_path = '' as $$
begin
  if coalesce(p_preview, false) then
    uid := core.require_tool_manager(p_space, p_tool);
    rank := 4;
    manager := true;
  else
    uid := core.require_tool(p_space, p_tool, 'read');
    if exists (select 1 from core.tools t where t.space = p_space and t.id = p_tool and t.paused_at is not null) then
      perform core.fail('paused', core.guard_paused_text(p_space, p_tool), 400);
    end if;
    rank := core.level_rank(core.tool_level(uid, p_space, p_tool));
    manager := core.is_tool_manager(uid, p_space, p_tool);
  end if;
end $$;

-- Makes one table in one schema, locked away from every role of the site.
create function core.table_make(p_schema text, p_table text, p_columns jsonb) returns void
language plpgsql volatile set search_path = '' as $$
declare
  v_cols text := '';
  c      jsonb;
begin
  for c in select * from pg_catalog.jsonb_array_elements(p_columns) loop
    v_cols := v_cols || pg_catalog.format(', %I %s', c ->> 'name', core.type_sql(c ->> 'type'));
  end loop;
  execute pg_catalog.format('create schema if not exists %I', p_schema);
  execute pg_catalog.format('revoke all on schema %I from public, anon, authenticated', p_schema);
  execute pg_catalog.format(
    'create table %I.%I (id uuid primary key default pg_catalog.gen_random_uuid(), owner uuid not null, '
    || 'created_at timestamptz not null default pg_catalog.now(), updated_at timestamptz not null default pg_catalog.now(), '
    || 'updated_by uuid not null%s)', p_schema, p_table, v_cols);
  execute pg_catalog.format('alter table %I.%I enable row level security', p_schema, p_table);
  execute pg_catalog.format('alter table %I.%I force row level security', p_schema, p_table);
  execute pg_catalog.format('revoke all on table %I.%I from public, anon, authenticated', p_schema, p_table);
  execute pg_catalog.format('create index on %I.%I (owner)', p_schema, p_table);
end $$;

-- ---------------------------------------------------------------------------
-- 2. The table maker: the tool's managers and the admins of its space
-- ---------------------------------------------------------------------------

-- The tool's manager makes a table: a name, columns from the fixed type list,
-- a sharing preset. Within the space's limits on tables a tool and columns a
-- table. Made twice: the live copy and the preview copy.
create function public.dame_table_create(p_space text, p_tool text, p_name text, p_sharing text, p_columns jsonb, p_report boolean default false) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_tool_manager(p_space, p_tool);
  l       record := core.quota_limits(p_space);
  v_clean jsonb := '[]'::jsonb;
  v_names text[] := '{}';
  c       jsonb;
begin
  if not core.name_ok(p_name) then
    perform core.fail('bad_request', 'A table name starts with a small letter and uses small letters, digits and underscore (2 to 41 characters), like bids or price_list.', 400);
  end if;
  if p_sharing is null or p_sharing not in ('private', 'team', 'reference') then
    perform core.fail('bad_request', 'Choose who shares the rows: private, team or reference.', 400);
  end if;
  if exists (select 1 from core.tool_tables t where t.space = p_space and t.tool = p_tool and t.name = p_name) then
    perform core.fail('bad_request', 'This tool already has a table named ' || p_name || '.', 400);
  end if;
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  if (select count(*) from core.tool_tables t where t.space = p_space and t.tool = p_tool) >= l.max_tables then
    perform core.fail('quota_full', 'This tool has ' || l.max_tables || ' tables, the limit IT set for this space. '
      || 'Delete a table you do not need, or ask the admin of the space to ask IT for more.', 400);
  end if;
  if p_columns is null or pg_catalog.jsonb_typeof(p_columns) <> 'array' or pg_catalog.jsonb_array_length(p_columns) < 1 then
    perform core.fail('bad_request', 'A table has at least one column of its own.', 400);
  end if;
  if pg_catalog.jsonb_array_length(p_columns) > l.max_columns then
    perform core.fail(case when l.max_columns = 60 then 'bad_request' else 'quota_full' end,
      'A table has ' || l.max_columns || ' columns of its own at most in this space. '
      || 'Use fewer columns, or ask the admin of the space to ask IT for more.', 400);
  end if;
  for c in select * from pg_catalog.jsonb_array_elements(p_columns) loop
    c := core.column_clean(c);
    if (c ->> 'name') = any (v_names) then
      perform core.fail('bad_request', 'Two columns are named ' || (c ->> 'name') || '.', 400);
    end if;
    v_names := v_names || (c ->> 'name');
    v_clean := v_clean || c;
  end loop;

  perform core.table_make(core.tool_schema(p_space, p_tool, false), p_name, v_clean);
  perform core.table_make(core.tool_schema(p_space, p_tool, true), p_name, v_clean);
  -- p_report: only for a private table: the tool's managers may also see and export its records
  -- (for reports). Chosen when the table is made, so that people are told before they save anything.
  insert into core.tool_tables (space, tool, name, sharing, columns, created_by, report)
  values (p_space, p_tool, p_name, p_sharing, v_clean, v_uid, p_sharing = 'private' and coalesce(p_report, false));
  perform core.audit_add(v_uid, 'table.created', null,
    pg_catalog.jsonb_build_object('table', p_name, 'sharing', p_sharing, 'columns', pg_catalog.array_to_string(v_names, ', '),
      'managers_see', p_sharing = 'private' and coalesce(p_report, false)), p_space, p_tool);
end $$;

-- Adds one column to a table (live and preview copy), within the space's limit on columns.
create function public.dame_table_add_column(p_space text, p_tool text, p_table text, p_column jsonb) returns void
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

-- Deletes one RETIRED column of a table for good (live and preview copy) and
-- what was saved in it, after the manager typed the column's name. Never one
-- of the five standard columns; a table keeps at least one column of its own.
create function public.dame_table_drop_column(p_space text, p_tool text, p_table text, p_column text, p_confirm text) returns void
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

-- Deletes a RETIRED table for good, after the manager typed its name. Its rows
-- are taken off the space's count.
create function public.dame_table_drop(p_space text, p_tool text, p_table text, p_confirm text) returns void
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

-- Retires one column: tools no longer see it, its values are kept, it can be
-- brought back. Refused while the page people use needs it: retiring it then
-- would stop every save. The step that makes it possible is a new version,
-- made live, that no longer uses the column.
create function public.dame_table_retire_column(p_space text, p_tool text, p_table text, p_column text) returns void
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

-- Brings a retired column back, with everything that was saved in it.
create function public.dame_table_restore_column(p_space text, p_tool text, p_table text, p_column text) returns void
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

-- Retires a whole table: tools can no longer read or save in it, its records
-- are kept, it can be brought back. Refused while the page people use needs it.
create function public.dame_table_retire(p_space text, p_tool text, p_table text) returns void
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

-- Brings a retired table back, with its records.
create function public.dame_table_restore(p_space text, p_tool text, p_table text) returns void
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

-- Renames one column (live and preview copy). Every value stays. The column
-- keeps answering to its old name, so the page people use goes on working;
-- dame_table_old_name_drop ends that once no page needs it.
create function public.dame_table_rename_column(p_space text, p_tool text, p_table text, p_column text, p_new text) returns void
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

-- Ends answering to a renamed column's old name. Refused while the page
-- people use still names the column so.
create function public.dame_table_old_name_drop(p_space text, p_tool text, p_table text, p_column text) returns void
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

-- The tool's tables with their columns and how many rows each holds.
create function public.dame_tables_list(p_space text, p_tool text) returns jsonb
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
                                                    'rows', v_live, 'preview_rows', v_prev, 'retired_at', t.retired_at, 'report', t.report);
  end loop;
  return v_out;
end $$;

-- Sets how the fields of a table are shown and checked: for each column its
-- label, a line of help, hidden or not, required or not, the choices of a
-- list, and the order (the order of p_fields). Changes no data and no column
-- of the table itself. Every column of the table is named exactly once.
--   p_fields: [ { "name": "status", "label": "Status", "help": "", "hidden": false, "required": true, "choices": [...] }, ... ]
create function public.dame_table_fields_set(p_space text, p_tool text, p_table text, p_fields jsonb) returns void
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

-- The fields of one table as a tool draws them: for everyone who has the tool.
-- { "table", "sharing", "fields": [ { name, type, choices, label, help, hidden, required } ] } in the order to show.
create function public.dame_fields(p_space text, p_tool text, p_table text, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g     record := core.rows_gate(p_space, p_tool, p_preview);
  v_def core.tool_tables := core.table_live(p_space, p_tool, p_table);
begin
  return pg_catalog.jsonb_build_object('table', v_def.name, 'sharing', v_def.sharing, 'managers_see', v_def.report, 'fields', v_def.columns);
end $$;

-- ---------------------------------------------------------------------------
-- 2b. The saved records, for the people who look after the tool
-- ---------------------------------------------------------------------------
-- The tool's managers and the admins of its space read the saved records of a
-- table on the tool's admin page and export them. They could already read
-- team and reference tables through the tool itself; here it is one list,
-- and every first look and every export is written to the audit.
-- A PRIVATE table stays closed to them ("each person sees only his own
-- records") unless it was made with report = true, in which case people are
-- told on screen that the tool's managers see their records too.

-- Switches "managers see and export" for a private table. On: only while the
-- table holds no record at all, live or preview, so that nobody who saved
-- under the old promise is exposed. Off: at any time.
create function public.dame_table_report_set(p_space text, p_tool text, p_table text, p_on boolean) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_tool_manager(p_space, p_tool);
  v_def  core.tool_tables;
  v_rows bigint;
begin
  perform 1 from core.tools t where t.space = p_space and t.id = p_tool for update;
  v_def := core.table_def(p_space, p_tool, p_table);
  if p_on is null then
    perform core.fail('bad_request', 'Say on or off.', 400);
  end if;
  if v_def.sharing <> 'private' then
    perform core.fail('bad_request', 'This setting is for tables where each person sees only his own records. The records of ' || v_def.name || ' are already seen by everyone with the tool.', 400);
  end if;
  if v_def.report = p_on then
    return;
  end if;
  if p_on then
    execute pg_catalog.format('select (select count(*) from %I.%I) + (select count(*) from %I.%I)',
      core.tool_schema(p_space, p_tool, false), v_def.name, core.tool_schema(p_space, p_tool, true), v_def.name) into v_rows;
    if v_rows > 0 then
      perform core.fail('bad_request', 'People have already saved ' || v_rows || ' record(s) in ' || v_def.name || ' and were told that only they see them. '
        || 'This cannot be opened to managers afterwards. Make a new table with this setting on, in a new version of the tool.', 400);
    end if;
  end if;
  update core.tool_tables set report = p_on where space = p_space and tool = p_tool and name = v_def.name;
  perform core.audit_add(v_uid, 'table.managers_see_set', null,
    pg_catalog.jsonb_build_object('table', v_def.name, 'on', p_on), p_space, p_tool);
end $$;

-- The saved records of one table, for the tool's managers: 1 to 1000 at a
-- time, sorted, with the total and the names of the people in them.
--   p_options: { "sort": "column" or "-column", "limit": 50, "offset": 0, "export": false }
-- Written to the audit: the first page of a look (data.viewed) and the first
-- page of an export (data.exported), with the table and the number of records.
create function public.dame_data_rows(p_space text, p_tool text, p_table text,
                                      p_options jsonb default '{}'::jsonb, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid    uuid := core.require_tool_manager(p_space, p_tool);
  v_def    core.tool_tables := core.table_def(p_space, p_tool, p_table);
  v_gone   text[] := core.retired_names(p_space, p_tool, p_table);
  v_opts   jsonb := coalesce(p_options, '{}'::jsonb);
  v_schema text := core.tool_schema(p_space, p_tool, coalesce(p_preview, false));
  v_sort   text;
  v_dir    text := 'asc';
  v_limit  integer;
  v_offset integer;
  v_total  bigint;
  v_rows   jsonb;
  v_export boolean;
begin
  if pg_catalog.jsonb_typeof(v_opts) <> 'object' then
    perform core.fail('bad_request', 'The options are given as { "sort": ..., "limit": ..., "offset": ... }.', 400);
  end if;
  if v_def.sharing = 'private' and not v_def.report then
    perform core.fail('not_allowed', 'In ' || v_def.name || ' each person sees only his own records. They are not shown to the tool''s managers and are not exported.');
  end if;
  v_def.columns := core.columns_live(v_def.columns);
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
  v_limit := least(greatest(coalesce((v_opts ->> 'limit')::numeric, 50), 1), 1000)::integer;
  v_offset := least(greatest(coalesce((v_opts ->> 'offset')::numeric, 0), 0), 10000000)::integer;
  v_export := coalesce(v_opts -> 'export' = 'true'::jsonb, false);

  execute pg_catalog.format('select count(*) from %I.%I', v_schema, v_def.name) into v_total;
  execute pg_catalog.format(
    'select coalesce(pg_catalog.jsonb_agg(q.j order by q.n), ''[]''::jsonb) from ('
    || 'select pg_catalog.to_jsonb(t) - $3 as j, pg_catalog.row_number() over (order by t.%I %s nulls last, t.id) as n '
    || 'from %I.%I t order by t.%I %s nulls last, t.id limit $1 offset $2) q',
    v_sort, v_dir, v_schema, v_def.name, v_sort, v_dir)
    into v_rows using v_limit, v_offset, v_gone;

  if v_offset = 0 then
    perform core.audit_add(v_uid, case when v_export then 'data.exported' else 'data.viewed' end, null,
      pg_catalog.jsonb_build_object('table', v_def.name, 'records', v_total, 'preview', coalesce(p_preview, false)), p_space, p_tool);
  end if;
  return pg_catalog.jsonb_build_object('total', v_total, 'rows', v_rows, 'fields', v_def.columns, 'sharing', v_def.sharing,
    'people', coalesce((select pg_catalog.jsonb_object_agg(p.id::text, p.name) from core.profiles p
                         where p.id in (select (r ->> 'owner')::uuid from pg_catalog.jsonb_array_elements(v_rows) r
                                        union select (r ->> 'updated_by')::uuid from pg_catalog.jsonb_array_elements(v_rows) r)), '{}'::jsonb));
end $$;

-- ---------------------------------------------------------------------------
-- 3. The data service: the same five functions for every tool
-- Who may do what (the three presets of docs/BEDROCK.md):
--   private   : each person, his own rows only (read: read; write: contribute).
--   team      : read all rows (read); add, change own (contribute); change any (edit); delete (approve).
--   reference : read all rows (read); every change: the tool's managers only.
-- ---------------------------------------------------------------------------

-- p_options: { "where": { "column": value }, "sort": "column" or "-column", "limit": 100, "offset": 0 }
create function public.dame_rows_list(p_space text, p_tool text, p_table text,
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

-- One row, if the caller may see it.
create function public.dame_rows_get(p_space text, p_tool text, p_table text, p_id uuid, p_preview boolean default false) returns jsonb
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

-- Adds a row. It is counted first, and refused when the space has used its rows.
create function public.dame_rows_add(p_space text, p_tool text, p_table text, p_row jsonb, p_preview boolean default false) returns jsonb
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

-- Changes a row. The standard columns are set here, never by the tool.
-- Counted by the guard (core.guard_watch): too many changes in a minute are
-- refused; overwriting many records of other people pauses the tool.
-- p_seen: the row's updated_at as the person last saw it. When the row was
-- changed since, the save is refused (code "changed") and nothing is written:
-- two people on one record cannot silently overwrite each other (review step
-- R6). The site's own page fills p_seen in for every tool; null skips the check.
create function public.dame_rows_update(p_space text, p_tool text, p_table text, p_id uuid, p_patch jsonb, p_preview boolean default false, p_seen timestamptz default null) returns jsonb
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

  if p_seen is not null and (v_old ->> 'updated_at')::timestamptz <> p_seen then
    perform core.fail('changed', coalesce((select p.name from core.profiles p where p.id = (v_old ->> 'updated_by')::uuid), 'Someone')
      || ' changed this record after you opened it. Nothing was saved. Look at the record as it is now, then make your change again.', 400);
  end if;

  -- updated_at is set from the clock at the moment of the change, not from the start of the
  -- transaction: every change gives the record a new moment, which is what p_seen is compared with.
  v_patch := core.row_clean(v_def.columns, p_patch);
  if v_patch = '{}'::jsonb then
    return core.row_out(v_def.columns, v_old - v_gone);
  end if;
  if not coalesce(p_preview, false) then
    perform core.guard_watch(g.uid, p_space, p_tool, not v_mine);
  end if;
  perform core.row_required(v_def.columns, v_old || v_patch);
  select pg_catalog.string_agg(pg_catalog.format('%1$I = n.%1$I', k), ', ') into v_set
    from pg_catalog.jsonb_object_keys(v_patch) k;
  execute pg_catalog.format(
    'update %1$I.%2$I t set %3$s, updated_at = pg_catalog.clock_timestamp(), updated_by = $3 '
    || 'from pg_catalog.jsonb_populate_record(null::%1$I.%2$I, $1) n where t.id = $2 returning pg_catalog.to_jsonb(t)',
    v_schema, v_def.name, v_set)
    into v_row using v_old || v_patch, p_id, g.uid;
  return core.row_out(v_def.columns, v_row - v_gone);
end $$;

-- Deletes a row; the space's row count goes down by one. A row of a live table
-- is kept 30 days in core.removed_rows, so that a manager can put it back
-- (dame_removed_restore). Counted by the guard: many deletions pause the tool.
create function public.dame_rows_remove(p_space text, p_tool text, p_table text, p_id uuid, p_preview boolean default false) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  g        record := core.rows_gate(p_space, p_tool, p_preview);
  v_def    core.tool_tables := core.table_live(p_space, p_tool, p_table);
  v_gone   text[] := core.retired_names(p_space, p_tool, p_table);
  v_schema text := core.tool_schema(p_space, p_tool, coalesce(p_preview, false));
  v_owner  uuid;
  v_row    jsonb;
begin
  execute pg_catalog.format('select pg_catalog.to_jsonb(t) from %I.%I t where t.id = $1 for update', v_schema, v_def.name)
    into v_row using p_id;
  v_owner := (v_row ->> 'owner')::uuid;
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
  if not coalesce(p_preview, false) then
    perform core.guard_watch(g.uid, p_space, p_tool, true);
    delete from core.removed_rows r where r.space = p_space and r.tool = p_tool and r.removed_at < pg_catalog.now() - interval '30 days';
    insert into core.removed_rows (space, tool, tbl, row_id, data, removed_by) values (p_space, p_tool, v_def.name, p_id, v_row, g.uid);
  end if;
  execute pg_catalog.format('delete from %I.%I t where t.id = $1', v_schema, v_def.name) using p_id;
  update core.space_quotas q set rows_used = case when q.rows_used > 0 then q.rows_used - 1 else 0 end where q.space = p_space;
end $$;

-- The people who have this tool: for showing who added a row and for choosing a person.
create function public.dame_tool_people(p_space text, p_tool text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool(p_space, p_tool, 'read');
begin
  return coalesce((
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('id', u.id, 'name', u.name) order by u.name)
      from (select p.id, p.name from core.profiles p
             where p.status = 'active' and core.tool_level(p.id, p_space, p_tool) is not null
             order by p.name limit 500) u), '[]'::jsonb);
end $$;
