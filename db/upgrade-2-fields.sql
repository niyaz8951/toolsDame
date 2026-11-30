-- db/upgrade-2-fields.sql - for the live database only: field settings on the
-- site (review step R2, 2026-11-30).
--   1. New: core.row_required, dame_table_fields_set (a tool's manager sets
--      label, help line, hidden, required, choices and order of the fields of
--      a table), dame_fields (a tool reads them).
--   2. Changed: dame_rows_add and dame_rows_update refuse a row that leaves a
--      required field empty.
-- No table is changed and no data is touched: the settings live inside the
-- column list core.tool_tables.columns, which already exists.
-- Serves: contract 5 (Data), 3 (Access), 7 (Audit).
-- Must not change: only for the live database; a new database gets all of
-- this from db/install.sql. It can be run twice without harm.
--
-- Before this file: db/upgrade-1-shares.sql must have run (the delivery of
-- 2026-11-29). This file says so if it has not.
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows. The last result says no until db/upgrade-3-retire.sql and db/upgrade-4-rename.sql have run.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regclass('core.tool_shares') is null then
    raise exception 'Run db/upgrade-1-shares.sql first (the delivery of 2026-11-29), then this file.';
  end if;
end $$;

create or replace function core.row_required(p_columns jsonb, p_row jsonb) returns void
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

create or replace function public.dame_table_fields_set(p_space text, p_tool text, p_table text, p_fields jsonb) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_tool_manager(p_space, p_tool);
  v_def   core.tool_tables;
  v_new   jsonb := '[]'::jsonb;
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
  update core.tool_tables set columns = v_new where space = p_space and tool = p_tool and name = v_def.name;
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
  v_def core.tool_tables := core.table_def(p_space, p_tool, p_table);
begin
  return pg_catalog.jsonb_build_object('table', v_def.name, 'sharing', v_def.sharing, 'fields', v_def.columns);
end $$;

create or replace function public.dame_rows_add(p_space text, p_tool text, p_table text, p_row jsonb, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g      record := core.rows_gate(p_space, p_tool, p_preview);
  v_def  core.tool_tables := core.table_def(p_space, p_tool, p_table);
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
  return v_row;
end $$;

create or replace function public.dame_rows_update(p_space text, p_tool text, p_table text, p_id uuid, p_patch jsonb, p_preview boolean default false) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  g        record := core.rows_gate(p_space, p_tool, p_preview);
  v_def    core.tool_tables := core.table_def(p_space, p_tool, p_table);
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
    return v_old;
  end if;
  perform core.row_required(v_def.columns, v_old || v_patch);
  select pg_catalog.string_agg(pg_catalog.format('%1$I = n.%1$I', k), ', ') into v_set
    from pg_catalog.jsonb_object_keys(v_patch) k;
  execute pg_catalog.format(
    'update %1$I.%2$I t set %3$s, updated_at = pg_catalog.now(), updated_by = $3 '
    || 'from pg_catalog.jsonb_populate_record(null::%1$I.%2$I, $1) n where t.id = $2 returning pg_catalog.to_jsonb(t)',
    v_schema, v_def.name, v_set)
    into v_row using v_old || v_patch, p_id, g.uid;
  return v_row;
end $$;

-- Rights: nobody by default, then signed-in people, as for every dame_* function.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname in ('dame_table_fields_set', 'dame_fields')
  loop
    execute pg_catalog.format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute pg_catalog.format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;

commit;

-- Must show no rows.
select * from core.security_check();

-- Says yes only after db/upgrade-3-retire.sql and db/upgrade-4-rename.sql have run.
select case when t.fingerprint = 'bb92135fc4c6453f6bf7db73bb92b8ab' then 'yes' else 'no' end as final_version,
       t.fingerprint, 'bb92135fc4c6453f6bf7db73bb92b8ab' as expected, t.parts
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
