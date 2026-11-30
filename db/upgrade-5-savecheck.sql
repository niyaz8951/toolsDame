-- db/upgrade-5-savecheck.sql - for the live database only: two people on one
-- record (review step R6, 2026-11-30).
--   dame_rows_update gets one more argument, p_seen: the moment the person
--   last saw the record. If the record was changed since, the save is refused
--   and nothing is written. Without p_seen the function works as before.
-- No table is changed and no data is touched.
-- Serves: contract 5 (Data).
-- Must not change: only for the live database; a new database gets this from
-- db/install.sql. It can be run twice without harm.
--
-- Before this file: db/upgrade-1-shares.sql to db/upgrade-4-rename.sql must
-- have run. This file says so if they have not.
-- How to run: paste the whole file into the SQL editor and press Run. It
-- finishes completely or changes nothing. The security check must show no
-- rows. The last result says no until db/upgrade-6-records.sql has run too.

begin;

do $$
begin
  if pg_catalog.to_regclass('core.spaces') is null then
    raise exception 'This database has no DAME core. A new database is built with db/install.sql, not with this file.';
  end if;
  if pg_catalog.to_regprocedure('public.dame_table_rename_column(text,text,text,text,text)') is null then
    raise exception 'Run db/upgrade-1-shares.sql, db/upgrade-2-fields.sql, db/upgrade-3-retire.sql and db/upgrade-4-rename.sql first, in that order, then this file.';
  end if;
end $$;

-- One more argument, so the function is made anew.
drop function if exists public.dame_rows_update(text, text, text, uuid, jsonb, boolean);

create or replace function public.dame_rows_update(p_space text, p_tool text, p_table text, p_id uuid, p_patch jsonb, p_preview boolean default false, p_seen timestamptz default null) returns jsonb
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

do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname = 'dame_rows_update'
  loop
    execute pg_catalog.format('revoke all on function %s from public, anon, authenticated', f.sig);
    execute pg_catalog.format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;

commit;

-- Must show no rows.
select * from core.security_check();

-- Says yes only after db/upgrade-6-records.sql has run as well.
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
