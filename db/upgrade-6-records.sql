-- db/upgrade-6-records.sql - for the live database only: the saved records
-- for the people who look after a tool, and their export (2026-11-30).
--   1. One new column, false everywhere: core.tool_tables.report ("the
--      tool's managers may see and export the records of this private table").
--   2. New: dame_data_rows (managers read the saved records of a table, paged;
--      first look and export are audited) and dame_table_report_set.
--   3. Changed: dame_table_create takes the new setting; the list of tables,
--      the fields a tool reads and the usage guide carry it.
-- No saved record is touched.
-- Serves: contracts 5 (Data), 3 (Access), 7 (Audit).
-- Must not change: only for the live database; a new database gets this from
-- db/install.sql. It can be run twice without harm.
--
-- Before this file: db/upgrade-1-shares.sql to db/upgrade-5-savecheck.sql
-- must have run. This file says so if they have not.
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows. The last result says no until db/upgrade-7-health.sql has run too.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regprocedure('public.dame_rows_update(text,text,text,uuid,jsonb,boolean,timestamptz)') is null then
    raise exception 'Run db/upgrade-1-shares.sql to db/upgrade-5-savecheck.sql first, in number order, then this file.';
  end if;
end $$;

alter table core.tool_tables add column if not exists report boolean not null default false;

-- One more argument, so the function is made anew.
drop function if exists public.dame_table_create(text, text, text, text, jsonb);

create or replace function public.dame_table_create(p_space text, p_tool text, p_name text, p_sharing text, p_columns jsonb, p_report boolean default false) returns void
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
                                                    'rows', v_live, 'preview_rows', v_prev, 'retired_at', t.retired_at, 'report', t.report);
  end loop;
  return v_out;
end $$;

create or replace function public.dame_table_report_set(p_space text, p_tool text, p_table text, p_on boolean) returns void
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

create or replace function public.dame_data_rows(p_space text, p_tool text, p_table text,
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

create or replace function public.dame_fields(p_space text, p_tool text, p_table text, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g     record := core.rows_gate(p_space, p_tool, p_preview);
  v_def core.tool_tables := core.table_live(p_space, p_tool, p_table);
begin
  return pg_catalog.jsonb_build_object('table', v_def.name, 'sharing', v_def.sharing, 'managers_see', v_def.report, 'fields', v_def.columns);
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
    'tables', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('name', tt.name, 'sharing', tt.sharing, 'managers_see', tt.report) order by tt.name)
                          from core.tool_tables tt where tt.space = p_space and tt.tool = p_tool and tt.retired_at is null), '[]'::jsonb));
end $$;

do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('dame_table_create', 'dame_table_report_set', 'dame_data_rows')
  loop
    execute pg_catalog.format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute pg_catalog.format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;

commit;

-- Must show no rows.
select * from core.security_check();

-- Says yes only after db/upgrade-7-health.sql has run as well.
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
