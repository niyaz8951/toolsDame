-- tests/sql/rename_test.sql - allowed and refused cases for renaming a column
-- (review step R4; dame_table_rename_column, dame_table_old_name_drop,
-- db/07_data.sql): who may rename, which names are refused, that every value
-- stays, that the column answers to its old name in every call of the data
-- service, and that the old name is given up only when no live page needs it.
-- Serves: contract 5 (Data), 6 (Releases), 3 (Access) and 7 (Audit).
-- Must not change: the test leaves nothing behind. Everything it does is undone
-- before the result is shown.
--
-- How to run: paste the whole file into the Supabase SQL editor and press Run.
-- First row is the summary; any row with pass = false is a failure.

drop table if exists dame_test_result;

do $test$
declare
  v_results jsonb := '[]'::jsonb;
  v_error   text;
  a  uuid := '00000000-0000-4000-8000-0000000000ba';  -- admin of the space
  m  uuid := '00000000-0000-4000-8000-0000000000ca';  -- manager of the tool
  e  uuid := '00000000-0000-4000-8000-0000000000da';  -- level edit on the tool
  ap uuid := '00000000-0000-4000-8000-0000000000ea';  -- level approve on the tool
  x  uuid := '00000000-0000-4000-8000-0000000000fa';  -- approved, has nothing
  o  uuid := '00000000-0000-4000-8000-00000000010a';  -- admin of another space
  p  uuid := '00000000-0000-4000-8000-00000000011a';  -- pending
  d  uuid := '00000000-0000-4000-8000-00000000012a';  -- disabled, was a manager
  ca jsonb; cm jsonb; ce jsonb; cap jsonb; cx jsonb; co jsonb; cp jsonb; cd jsonb;
  s  text := 'zz-test-rename';
  s2 text := 'zz-test-rename2';
  rn text := $q$select public.dame_table_rename_column(%L, %L, %L, %L, %L)$q$;
  od text := $q$select public.dame_table_old_name_drop(%L, %L, %L, %L)$q$;
  rc text := $q$select public.dame_table_retire_column(%L, %L, %L, %L)$q$;
  bc text := $q$select public.dame_table_restore_column(%L, %L, %L, %L)$q$;
  rt text := $q$select public.dame_table_retire(%L, %L, %L)$q$;
  bt text := $q$select public.dame_table_restore(%L, %L, %L)$q$;
  v1 integer; v2 integer; v3 integer; v4 integer;
  q    text;
  got  text;
begin
  begin
    create schema dame_test;
    create table dame_test.results (n serial, test text, expected text, got text);

    create function dame_test.claims(p_uid uuid, p_n integer) returns jsonb
    language sql as $f$
      select jsonb_build_object('sub', p_uid, 'role', 'authenticated', 'email', 'x@test.dame',
               'session_id', ('16161616-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
    $f$;

    create function dame_test.run(p_claims jsonb, p_sql text) returns text
    language plpgsql as $f$
    declare v_detail text; v_state text; v_msg text;
    begin
      perform set_config('request.jwt.claims', coalesce(p_claims::text, ''), true);
      execute 'set local role authenticated';
      begin
        execute p_sql;
        execute 'reset role';
        return 'ok';
      exception when others then
        get stacked diagnostics v_detail = pg_exception_detail, v_state = returned_sqlstate, v_msg = message_text;
        execute 'reset role';
        return case when v_state = '42501' then 'denied'
                    when v_state like 'PT%' and v_detail <> '' then v_detail
                    else v_state || ': ' || v_msg end;
      end;
    end $f$;

    create function dame_test.val(p_claims jsonb, p_sql text) returns text
    language plpgsql as $f$
    declare v text; v_detail text;
    begin
      perform set_config('request.jwt.claims', coalesce(p_claims::text, ''), true);
      execute 'set local role authenticated';
      begin
        execute p_sql into v;
        execute 'reset role';
        return coalesce(v, '(null)');
      exception when others then
        get stacked diagnostics v_detail = pg_exception_detail;
        execute 'reset role';
        return 'refused: ' || coalesce(nullif(v_detail, ''), sqlerrm);
      end;
    end $f$;

    create function dame_test.expect(p_test text, p_expected text, p_got text) returns void
    language sql as $f$
      insert into dame_test.results (test, expected, got) values (p_test, p_expected, p_got);
    $f$;

    insert into core.profiles (id, email, name, status) values
      (a, 'a16@test.dame', 'Zz Ada', 'active'), (m, 'm16@test.dame', 'Zz Max', 'active'), (e, 'e16@test.dame', 'Zz Edi', 'active'),
      (ap, 'ap16@test.dame', 'Zz App', 'active'), (x, 'x16@test.dame', 'Zz Xan', 'active'), (o, 'o16@test.dame', 'Zz Oto', 'active'),
      (p, 'p16@test.dame', 'Zz Pen', 'pending'), (d, 'd16@test.dame', 'Zz Dis', 'disabled');
    insert into core.spaces (id, name, created_by) values (s, 'Drop', a), (s2, 'Other', o);
    insert into core.space_admins (space, user_id, added_by) values (s, a, a), (s2, o, o);
    insert into core.tools (space, id, name, created_by) values (s, 'trk', 'Tracker', a), (s, 'other', 'Other', a), (s2, 'trk', 'Tracker two', o);
    insert into core.tool_managers (space, tool, user_id, added_by) values (s, 'trk', m, a), (s, 'trk', d, a);
    insert into core.tool_access (space, tool, user_id, level, added_by) values (s, 'trk', e, 'edit', a), (s, 'trk', ap, 'approve', a);
    ca := dame_test.claims(a, 1); cm := dame_test.claims(m, 2); ce := dame_test.claims(e, 3); cap := dame_test.claims(ap, 4);
    cx := dame_test.claims(x, 5); co := dame_test.claims(o, 6); cp := dame_test.claims(p, 7); cd := dame_test.claims(d, 8);

    create function dame_test.upload(p_claims jsonb, p_space text, p_tables jsonb) returns integer
    language plpgsql as $f$
    declare v integer; page text := '<!doctype html><p>A tool.</p>';
    begin
      -- A version, as the page uploads it: begin (with what the page uses), the site's check
      -- of its page (db/10_guard.sql), then made ready the way seal does.
      perform set_config('request.jwt.claims', p_claims::text, true);
      execute 'set local role authenticated';
      v := public.dame_version_begin(p_space, 'trk', jsonb_build_array(jsonb_build_object('name', 'index.html',
             'size', octet_length(page), 'sha256', encode(sha256(convert_to(page, 'UTF8')), 'hex'))), 'test', p_tables);
      perform public.dame_version_scan(p_space, 'trk', v, 'index.html', page);
      execute 'reset role';
      update core.tool_versions set state = 'ready', sealed_at = now() where space = p_space and tool = 'trk' and version = v;
      return v;
    end $f$;

    create function dame_test.peek(p_sql text) returns text
    language plpgsql as $f$
    declare v text;
    begin
      execute p_sql into v;
      return v;
    end $f$;

    perform dame_test.expect('the manager makes a table', 'ok',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'tasks', 'team',
        '[{"name":"title","type":"text"},{"name":"due","type":"date"},{"name":"prio","type":"choice","choices":["High","Low"]},{"name":"note","type":"longtext"}]')));
    perform dame_test.expect('the other space has a table of the same name', 'ok',
      dame_test.run(co, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s2, 'trk', 'tasks', 'team', '[{"name":"title","type":"text"},{"name":"due","type":"date"}]')));
    perform dame_test.expect('labels and required are set, two rows are saved', 'ok/ok/ok',
      dame_test.run(cm, format($q$select public.dame_table_fields_set(%L, 'trk', 'tasks', '[{"name":"title","label":"Task","required":true},{"name":"due"},{"name":"prio"},{"name":"note"}]')$q$, s)) || '/' ||
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"One","due":"2026-12-01","note":"n1"}')$q$, s)) || '/' ||
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Two","due":"2026-12-05"}')$q$, s)));
    v1 := dame_test.upload(cm, s, '{"tasks":["title","due","prio","note"]}');
    perform dame_test.expect('version 1 (knows title, due, prio, note) is live', 'ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v1)));

    -- ------------------------------------------------ 1. who may rename
    foreach q in array array['ce', 'cap', 'cx', 'co'] loop
      perform dame_test.expect('only a manager renames: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(rn, s, 'trk', 'tasks', 'due', 'deadline')));
      perform dame_test.expect('only a manager gives up an old name: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(od, s, 'trk', 'tasks', 'due')));
    end loop;
    perform dame_test.expect('signed out, pending, disabled: refused', 'signed_out/pending/disabled',
      dame_test.run(null, format(rn, s, 'trk', 'tasks', 'due', 'deadline')) || '/' || dame_test.run(cp, format(rn, s, 'trk', 'tasks', 'due', 'deadline')) || '/' || dame_test.run(cd, format(rn, s, 'trk', 'tasks', 'due', 'deadline')));
    perform dame_test.expect('the same table name on another tool', 'not_allowed', dame_test.run(cm, format(rn, s, 'other', 'tasks', 'due', 'deadline')));

    -- ------------------------------------------------ 2. names that are refused
    perform dame_test.expect('a field that is not there', 'bad_request', dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'nope', 'deadline')));
    perform dame_test.expect('a standard column is not renamed', 'bad_request', dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'owner', 'holder')));
    perform dame_test.expect('to a standard column', 'bad_request', dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due', 'created_at')));
    perform dame_test.expect('to a name another field has', 'bad_request', dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due', 'note')));
    perform dame_test.expect('to a name with a capital or a space', 'bad_request/bad_request',
      dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due', 'Deadline')) || '/' || dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due', 'dead line')));
    perform dame_test.expect('names made to break the SQL, as old and as new name', 'bad_request/bad_request',
      dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due"; drop table core.audit; --', 'deadline')) || '/' ||
      dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due', 'x"; drop table core.audit; --')));
    perform dame_test.expect('to its own name: nothing happens', 'ok/0',
      dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due', 'due')) || '/' || (select count(*)::text from core.audit where space = s and action = 'table.column_renamed'));
    perform dame_test.expect('the audit is still there', 'true', (to_regclass('core.audit') is not null)::text);

    -- ------------------------------------------------ 3. renamed: values stay, both names answer
    perform dame_test.expect('the manager renames due to deadline', 'ok', dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'due', 'deadline')));
    perform dame_test.expect('the column is renamed in the live table and the preview copy', '1/1/0',
      (select count(*) from information_schema.columns where table_schema = core.tool_schema(s, 'trk', false) and table_name = 'tasks' and column_name = 'deadline') || '/' ||
      (select count(*) from information_schema.columns where table_schema = core.tool_schema(s, 'trk', true) and table_name = 'tasks' and column_name = 'deadline') || '/' ||
      (select count(*) from information_schema.columns where table_schema = core.tool_schema(s, 'trk', false) and table_name = 'tasks' and column_name = 'due'));
    perform dame_test.expect('it keeps its place, its settings stay with the others, and it remembers its old name', 'title:Task,deadline:due,prio:,note:',
      (select string_agg((c ->> 'name') || ':' || coalesce(c ->> 'label', c ->> 'was', ''), ',' order by k)
         from core.tool_tables t, jsonb_array_elements(t.columns) with ordinality z (c, k) where t.space = s and t.tool = 'trk' and t.name = 'tasks'));
    perform dame_test.expect('every value is still there, under the new name and under the old', '2026-12-01/2026-12-01',
      dame_test.val(ce, format($q$select (r ->> 'deadline') || '/' || (r ->> 'due') from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'title' = 'One'$q$, s)));
    perform dame_test.expect('a page that still says due can add, and the value lands in deadline', '2026-12-09/2026-12-09',
      dame_test.val(ce, format($q$select (r ->> 'deadline') || '/' || (r ->> 'due') from public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Three","due":"2026-12-09"}') r$q$, s)));
    perform dame_test.expect('it can change, get, sort and filter by the old name', '2026-12-10/2026-12-10/Three/Three',
      dame_test.val(ce, format($q$select r ->> 'deadline' from public.dame_rows_update(%L, 'trk', 'tasks', (select (x ->> 'id')::uuid from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) x where x ->> 'title' = 'Three'), '{"due":"2026-12-10"}') r$q$, s, s)) || '/' ||
      dame_test.val(ce, format($q$select public.dame_rows_get(%L, 'trk', 'tasks', (select (x ->> 'id')::uuid from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) x where x ->> 'title' = 'Three')) ->> 'due'$q$, s, s)) || '/' ||
      dame_test.val(ce, format($q$select public.dame_rows_list(%L, 'trk', 'tasks', '{"sort":"-due"}') -> 0 ->> 'title'$q$, s)) || '/' ||
      dame_test.val(ce, format($q$select public.dame_rows_list(%L, 'trk', 'tasks', '{"where":{"due":"2026-12-10"}}') -> 0 ->> 'title'$q$, s)));
    perform dame_test.expect('a page that says deadline works the same; sent with both names, the new one counts', '2026-12-20',
      dame_test.val(ce, format($q$select r ->> 'deadline' from public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Four","deadline":"2026-12-20","due":"2026-01-01"}') r$q$, s)));
    perform dame_test.expect('a value that does not fit is still refused under the old name', 'bad_request',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Bad","due":"tomorrow"}')$q$, s)));
    perform dame_test.expect('the fields a tool reads carry the new name', 'title,deadline,prio,note',
      dame_test.val(ce, format($q$select string_agg(f ->> 'name', ',' order by k) from jsonb_array_elements(public.dame_fields(%L, 'trk', 'tasks') -> 'fields') with ordinality z (f, k)$q$, s)));
    perform dame_test.expect('a required field renamed is still required, under either name', 'ok/bad_request/ok',
      dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'title', 'task_name')) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"deadline":"2026-12-21"}')$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Five"}')$q$, s)));
    perform dame_test.expect('field settings keep the old name in place', 'ok/true',
      dame_test.run(cm, format($q$select public.dame_table_fields_set(%L, 'trk', 'tasks', '[{"name":"task_name","label":"Task","required":true},{"name":"deadline","label":"Deadline"},{"name":"prio"},{"name":"note"}]')$q$, s)) || '/' ||
      dame_test.val(ce, format($q$select r ->> 'due' is not null from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'task_name' = 'One'$q$, s)) );
    perform dame_test.expect('the audit says from which name to which', 'due>deadline',
      (select (detail ->> 'from') || '>' || (detail ->> 'to') from core.audit where space = s and action = 'table.column_renamed' and detail ->> 'from' = 'due'));

    -- ------------------------------------------------ 4. the old name is taken while it answers
    perform dame_test.expect('a new column cannot take the old name', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_table_add_column(%L, 'trk', 'tasks', '{"name":"due","type":"text"}')$q$, s)));
    perform dame_test.expect('another field cannot be renamed to it', 'bad_request', dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'note', 'due')));
    perform dame_test.expect('renamed a second time, it still answers to the name the live page knows', 'ok/2026-12-01',
      dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'deadline', 'due_date')) || '/' ||
      dame_test.val(ce, format($q$select r ->> 'due' from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'task_name' = 'One'$q$, s)));
    perform dame_test.expect('the middle name is free again and no longer answered', 'bad_request',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Six","deadline":"2026-12-22"}')$q$, s)));
    perform dame_test.expect('the live page uses the field by its old name: it cannot be retired', 'bad_request', dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'due_date')));
    perform dame_test.expect('nor can the old name be given up', 'bad_request', dame_test.run(cm, format(od, s, 'trk', 'tasks', 'due_date')));
    perform dame_test.expect('a field without an old name has none to give up', 'bad_request', dame_test.run(cm, format(od, s, 'trk', 'tasks', 'note')));

    -- ------------------------------------------------ 5. versions and the old name
    v2 := dame_test.upload(cm, s, '{"tasks":["task_name","due_date","prio","note"]}');
    perform dame_test.expect('version 2 (new names) goes live', 'ok', dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v2)));
    perform dame_test.expect('rolling back to version 1 (old names) is fine while the old names answer', 'ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v1)));
    perform dame_test.expect('back on version 2, the old name of due_date is given up', 'ok/ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v2)) || '/' || dame_test.run(cm, format(od, s, 'trk', 'tasks', 'due_date')));
    perform dame_test.expect('now a row no longer carries due, and due is not accepted', 'false/bad_request',
      dame_test.val(ce, format($q$select bool_or(r ? 'due')::text from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"task_name":"Seven","due":"2026-12-23"}')$q$, s)));
    perform dame_test.expect('rolling back to version 1 is now refused, in words, and version 2 stays', 'bad_request/' || v2::text,
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v1)) || '/' ||
      (select live_version::text from core.tools where space = s and id = 'trk'));
    perform dame_test.expect('renamed back to its first name, a field has no old name left', 'ok/false',
      dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'task_name', 'title')) || '/' ||
      dame_test.val(cm, format($q$select (c ? 'was')::text from jsonb_array_elements(public.dame_tables_list(%L, 'trk')) t, jsonb_array_elements(t -> 'columns') c where c ->> 'name' = 'title'$q$, s)));
    v3 := dame_test.upload(cm, s, '{"tasks":["title","due_date","prio"]}');
    perform dame_test.expect('a retired field is not renamed', 'ok/ok/bad_request',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v3)) || '/' ||
      dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note')) || '/' || dame_test.run(cm, format(rn, s, 'trk', 'tasks', 'note', 'remark')));
    perform dame_test.expect('no value was lost on the way', 'n1/2026-12-01',
      dame_test.peek(format('select note || ''/'' || due_date::text from %I.tasks where title = %L', core.tool_schema(s, 'trk', false), 'One')));
    perform dame_test.expect('the other space''s table is untouched', 'title,due',
      (select string_agg(c ->> 'name', ',' order by k) from core.tool_tables t, jsonb_array_elements(t.columns) with ordinality z (c, k) where t.space = s2 and t.tool = 'trk' and t.name = 'tasks'));
    perform dame_test.expect('core.security_check() finds nothing', '0', (select count(*)::text from core.security_check()));
    select coalesce(jsonb_agg(jsonb_build_object('n', z.n, 'test', z.test, 'expected', z.expected, 'got', z.got) order by z.n), '[]'::jsonb)
      into v_results from dame_test.results z;
    raise exception using errcode = 'DTEST', message = 'undo';
  exception
    when sqlstate 'DTEST' then
      null;  -- everything the test did is undone here; only v_results is kept
    when others then
      v_error := sqlstate || ': ' || sqlerrm;
  end;

  create temp table dame_test_result as
    select (z ->> 'n')::int as n, (z ->> 'expected') = (z ->> 'got') as pass,
           z ->> 'test' as test, z ->> 'expected' as expected, z ->> 'got' as got
      from jsonb_array_elements(v_results) z;
  if v_error is not null then
    insert into dame_test_result values (-1, false, 'THE TEST ITSELF STOPPED', 'runs to the end', v_error);
  end if;
  insert into dame_test_result
    select 0, count(*) filter (where not pass) = 0 and count(*) > 0,
           'SUMMARY', 'all pass',
           count(*) filter (where pass) || ' passed, ' || count(*) filter (where not pass) || ' failed'
      from dame_test_result;
end $test$;

select n, pass, test, expected, got from dame_test_result order by (n = 0) desc, pass, n;
