-- tests/sql/fields_test.sql - allowed and refused cases for field settings
-- (dame_table_fields_set, dame_fields, required fields in dame_rows_add and
-- dame_rows_update; db/07_data.sql): who sets them, what is refused, that a
-- required field is enforced by the database and old rows stay valid.
-- Serves: contract 5 (Data), 3 (Access) and 7 (Audit).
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
  a  uuid := '00000000-0000-4000-8000-0000000000be';  -- admin of the space
  m  uuid := '00000000-0000-4000-8000-0000000000ce';  -- manager of the tool
  e  uuid := '00000000-0000-4000-8000-0000000000de';  -- level edit on the tool
  ap uuid := '00000000-0000-4000-8000-0000000000ee';  -- level approve on the tool
  x  uuid := '00000000-0000-4000-8000-0000000000fe';  -- approved, has nothing
  o  uuid := '00000000-0000-4000-8000-00000000010e';  -- admin of another space
  p  uuid := '00000000-0000-4000-8000-00000000011e';  -- pending
  d  uuid := '00000000-0000-4000-8000-00000000012e';  -- disabled, was a manager
  ca jsonb; cm jsonb; ce jsonb; cap jsonb; cx jsonb; co jsonb; cp jsonb; cd jsonb;
  s  text := 'zz-test-fields';
  s2 text := 'zz-test-fields2';
  fs text := $q$select public.dame_table_fields_set(%L, %L, %L, %L)$q$;
  ok4 text := '[{"name":"title"},{"name":"due"},{"name":"prio"},{"name":"note"}]';
  q    text;
  got  text;
begin
  begin
    create schema dame_test;
    create table dame_test.results (n serial, test text, expected text, got text);

    create function dame_test.claims(p_uid uuid, p_n integer) returns jsonb
    language sql as $f$
      select jsonb_build_object('sub', p_uid, 'role', 'authenticated', 'email', 'x@test.dame',
               'session_id', ('14141414-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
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
      (a, 'a14@test.dame', 'Zz Ada', 'active'), (m, 'm14@test.dame', 'Zz Max', 'active'), (e, 'e14@test.dame', 'Zz Edi', 'active'),
      (ap, 'ap14@test.dame', 'Zz App', 'active'), (x, 'x14@test.dame', 'Zz Xan', 'active'), (o, 'o14@test.dame', 'Zz Oto', 'active'),
      (p, 'p14@test.dame', 'Zz Pen', 'pending'), (d, 'd14@test.dame', 'Zz Dis', 'disabled');
    insert into core.spaces (id, name, created_by) values (s, 'Drop', a), (s2, 'Other', o);
    insert into core.space_admins (space, user_id, added_by) values (s, a, a), (s2, o, o);
    insert into core.tools (space, id, name, created_by) values (s, 'trk', 'Tracker', a), (s, 'other', 'Other', a), (s2, 'trk', 'Tracker two', o);
    insert into core.tool_managers (space, tool, user_id, added_by) values (s, 'trk', m, a), (s, 'trk', d, a);
    insert into core.tool_access (space, tool, user_id, level, added_by) values (s, 'trk', e, 'edit', a), (s, 'trk', ap, 'approve', a);
    ca := dame_test.claims(a, 1); cm := dame_test.claims(m, 2); ce := dame_test.claims(e, 3); cap := dame_test.claims(ap, 4);
    cx := dame_test.claims(x, 5); co := dame_test.claims(o, 6); cp := dame_test.claims(p, 7); cd := dame_test.claims(d, 8);

    perform dame_test.expect('the manager makes a table with four columns', 'ok',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'tasks', 'team',
        '[{"name":"title","type":"text"},{"name":"due","type":"date"},{"name":"prio","type":"choice","choices":["High","Low"]},{"name":"note","type":"longtext"}]')));
    perform dame_test.expect('the other space has a table of the same name', 'ok',
      dame_test.run(co, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s2, 'trk', 'tasks', 'team', '[{"name":"title","type":"text"},{"name":"due","type":"date"}]')));
    perform dame_test.expect('a row saved before anything is required: only a title', 'ok',
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Old one"}')$q$, s)));

    -- ------------------------------------------------ 1. who may set fields
    foreach q in array array['ce', 'cap', 'cx', 'co'] loop
      perform dame_test.expect('only a manager sets fields: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(fs, s, 'trk', 'tasks', ok4)));
    end loop;
    perform dame_test.expect('signed out: refused', 'signed_out', dame_test.run(null, format(fs, s, 'trk', 'tasks', ok4)));
    perform dame_test.expect('pending: refused', 'pending', dame_test.run(cp, format(fs, s, 'trk', 'tasks', ok4)));
    perform dame_test.expect('disabled, though named a manager: refused', 'disabled', dame_test.run(cd, format(fs, s, 'trk', 'tasks', ok4)));
    perform dame_test.expect('the same table name on another tool', 'not_allowed', dame_test.run(cm, format(fs, s, 'other', 'tasks', ok4)));
    perform dame_test.expect('a table the tool does not have', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'nope', ok4)));

    -- ------------------------------------------------ 2. what is refused even for a manager
    perform dame_test.expect('not a list', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '{"name":"title"}')));
    perform dame_test.expect('a field left out', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title"},{"name":"due"},{"name":"prio"}]')));
    perform dame_test.expect('a field given twice', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title"},{"name":"title"},{"name":"prio"},{"name":"note"}]')));
    perform dame_test.expect('a field the table does not have', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title"},{"name":"due"},{"name":"prio"},{"name":"owner"}]')));
    perform dame_test.expect('a name made to break the SQL', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title"},{"name":"due"},{"name":"prio"},{"name":"note\"; drop table core.audit; --"}]')));
    perform dame_test.expect('a label of 61 characters', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', jsonb_build_array(jsonb_build_object('name', 'title', 'label', repeat('x', 61)), '{"name":"due"}'::jsonb, '{"name":"prio"}'::jsonb, '{"name":"note"}'::jsonb)::text)));
    perform dame_test.expect('a label that is not text', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title","label":5},{"name":"due"},{"name":"prio"},{"name":"note"}]')));
    perform dame_test.expect('required that is not true or false', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title","required":"yes"},{"name":"due"},{"name":"prio"},{"name":"note"}]')));
    perform dame_test.expect('hidden and required at once', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title","hidden":true,"required":true},{"name":"due"},{"name":"prio"},{"name":"note"}]')));
    perform dame_test.expect('every field hidden', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title","hidden":true},{"name":"due","hidden":true},{"name":"prio","hidden":true},{"name":"note","hidden":true}]')));
    perform dame_test.expect('a choice list with two equal choices', 'bad_request', dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title"},{"name":"due"},{"name":"prio","choices":["High","High"]},{"name":"note"}]')));
    perform dame_test.expect('a try to change a type or a name is ignored: the type stays', 'ok/date',
      dame_test.run(cm, format(fs, s, 'trk', 'tasks', '[{"name":"title"},{"name":"due","type":"text"},{"name":"prio"},{"name":"note"}]')) || '/' ||
      (select c ->> 'type' from core.tool_tables t, jsonb_array_elements(t.columns) c where t.space = s and t.tool = 'trk' and t.name = 'tasks' and c ->> 'name' = 'due'));
    perform dame_test.expect('nothing was written to the audit by all of that', '0',
      (select count(*)::text from core.audit where space = s and action = 'table.fields_set'));
    perform dame_test.expect('the audit is still there', 'true', (to_regclass('core.audit') is not null)::text);

    -- ------------------------------------------------ 3. the manager sets fields
    perform dame_test.expect('the manager sets labels, help, required, hidden, a new choice and a new order', 'ok',
      dame_test.run(cm, format(fs, s, 'trk', 'tasks',
        '[{"name":"prio","label":"Priority","required":true,"choices":["High","Low","Urgent"]},{"name":"title","label":"  Task  ","help":"What must be done","required":true},{"name":"note","hidden":true},{"name":"due"}]')));
    perform dame_test.expect('stored in the new order, labels trimmed, nothing but the settings added', 'prio:Priority:r,title:Task:r,note::h,due::',
      (select string_agg((c ->> 'name') || ':' || coalesce(c ->> 'label', '') || ':' || case when (c ->> 'required')::boolean then 'r' when (c ->> 'hidden')::boolean then 'h' else '' end, ',' order by k)
         from core.tool_tables t, jsonb_array_elements(t.columns) with ordinality z (c, k) where t.space = s and t.tool = 'trk' and t.name = 'tasks'));
    perform dame_test.expect('the table itself did not change', 'due,note,prio,title',
      (select string_agg(column_name, ',' order by column_name) from information_schema.columns
        where table_schema = core.tool_schema(s, 'trk', false) and table_name = 'tasks' and column_name not in ('id', 'owner', 'created_at', 'updated_at', 'updated_by')));
    perform dame_test.expect('the audit says who, the order, what is required and what is hidden', 'tasks|prio, title, note, due|prio, title|note',
      (select (detail ->> 'table') || '|' || (detail ->> 'order') || '|' || (detail ->> 'required') || '|' || (detail ->> 'hidden')
         from core.audit where space = s and tool = 'trk' and action = 'table.fields_set' and actor = m));
    perform dame_test.expect('saving the same settings again writes nothing new', 'ok/1',
      dame_test.run(cm, format(fs, s, 'trk', 'tasks',
        '[{"name":"prio","label":"Priority","required":true,"choices":["High","Low","Urgent"]},{"name":"title","label":"Task","help":"What must be done","required":true},{"name":"note","hidden":true},{"name":"due"}]')) || '/' ||
      (select count(*)::text from core.audit where space = s and action = 'table.fields_set'));

    -- ------------------------------------------------ 4. a tool reads the fields
    perform dame_test.expect('a person with the tool reads the fields, in order, with the sharing', 'team/prio,title,note,due/Priority/What must be done',
      dame_test.val(ce, format($q$select (j ->> 'sharing') || '/' || (select string_agg(f ->> 'name', ',' order by k) from jsonb_array_elements(j -> 'fields') with ordinality z (f, k))
        || '/' || (j -> 'fields' -> 0 ->> 'label') || '/' || (j -> 'fields' -> 1 ->> 'help') from public.dame_fields(%L, 'trk', 'tasks') j$q$, s)));
    perform dame_test.expect('without the tool: refused', 'not_allowed', dame_test.run(cx, format($q$select public.dame_fields(%L, 'trk', 'tasks')$q$, s)));
    perform dame_test.expect('the admin of another space: refused', 'not_allowed', dame_test.run(co, format($q$select public.dame_fields(%L, 'trk', 'tasks')$q$, s)));
    perform dame_test.expect('signed out: refused', 'signed_out', dame_test.run(null, format($q$select public.dame_fields(%L, 'trk', 'tasks')$q$, s)));
    perform dame_test.expect('pending: refused', 'pending', dame_test.run(cp, format($q$select public.dame_fields(%L, 'trk', 'tasks')$q$, s)));
    perform dame_test.expect('disabled: refused', 'disabled', dame_test.run(cd, format($q$select public.dame_fields(%L, 'trk', 'tasks')$q$, s)));
    perform dame_test.expect('the preview copy is for managers only', 'not_allowed/ok',
      dame_test.run(ce, format($q$select public.dame_fields(%L, 'trk', 'tasks', true)$q$, s)) || '/' || dame_test.run(cm, format($q$select public.dame_fields(%L, 'trk', 'tasks', true)$q$, s)));
    perform dame_test.expect('a table that is not there', 'bad_request', dame_test.run(ce, format($q$select public.dame_fields(%L, 'trk', 'nope')$q$, s)));

    -- ------------------------------------------------ 5. required is enforced by the database
    perform dame_test.expect('a new row without a required field is refused, with the label in the sentence', 'refused: bad_request',
      dame_test.val(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"New"}')::text$q$, s)));
    perform dame_test.expect('an empty text does not count as filled in', 'bad_request',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"   ","prio":"Low"}')$q$, s)));
    perform dame_test.expect('null does not count as filled in', 'bad_request',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"New","prio":null}')$q$, s)));
    perform dame_test.expect('with both required fields it is saved; the new choice is accepted', 'ok',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"New","prio":"Urgent"}')$q$, s)));
    perform dame_test.expect('the manager is held to it too, also in the preview', 'bad_request/bad_request',
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"M"}')$q$, s)) || '/' ||
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"M"}', true)$q$, s)));
    perform dame_test.expect('the row saved before stays readable', 'Old one',
      dame_test.val(ce, format($q$select r ->> 'title' from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'prio' is null$q$, s)));
    perform dame_test.expect('changing the old row without completing it is refused', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_rows_update(%L, 'trk', 'tasks', (select (r ->> 'id')::uuid from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'prio' is null), '{"due":"2026-12-24"}')$q$, s, s)));
    perform dame_test.expect('completing it saves it', 'ok',
      dame_test.run(cm, format($q$select public.dame_rows_update(%L, 'trk', 'tasks', (select (r ->> 'id')::uuid from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'prio' is null), '{"due":"2026-12-24","prio":"Low"}')$q$, s, s)));
    perform dame_test.expect('a required field cannot be emptied afterwards', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_rows_update(%L, 'trk', 'tasks', (select (r ->> 'id')::uuid from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'title' = 'New'), '{"title":""}')$q$, s, s)));
    perform dame_test.expect('a hidden field is still stored when a tool sends it', 'ok',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"With note","prio":"High","note":"kept"}')$q$, s)));
    perform dame_test.expect('a column added later keeps the settings of the others', 'ok/Priority',
      dame_test.run(cm, format($q$select public.dame_table_add_column(%L, 'trk', 'tasks', '{"name":"area","type":"text"}')$q$, s)) || '/' ||
      (select c ->> 'label' from core.tool_tables t, jsonb_array_elements(t.columns) c where t.space = s and t.tool = 'trk' and t.name = 'tasks' and c ->> 'name' = 'prio'));
    perform dame_test.expect('removing a column keeps the settings of the others', 'okok/Task',
      dame_test.run(cm, format($q$select public.dame_table_retire_column(%L, 'trk', 'tasks', 'area')$q$, s)) || dame_test.run(cm, format($q$select public.dame_table_drop_column(%L, 'trk', 'tasks', 'area', 'area')$q$, s)) || '/' ||
      (select c ->> 'label' from core.tool_tables t, jsonb_array_elements(t.columns) c where t.space = s and t.tool = 'trk' and t.name = 'tasks' and c ->> 'name' = 'title'));
    perform dame_test.expect('taking required away lets an incomplete row in again', 'ok/ok',
      dame_test.run(ca, format(fs, s, 'trk', 'tasks', '[{"name":"prio","label":"Priority"},{"name":"title","required":true},{"name":"note"},{"name":"due"}]')) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"No prio"}')$q$, s)));
    perform dame_test.expect('the other space''s table has no settings', 'title,due/0',
      (select string_agg(c ->> 'name', ',' order by k) || '/' || count(*) filter (where c ? 'label' or c ? 'required')
         from core.tool_tables t, jsonb_array_elements(t.columns) with ordinality z (c, k) where t.space = s2 and t.tool = 'trk' and t.name = 'tasks'));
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
