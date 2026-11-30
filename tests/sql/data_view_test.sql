-- tests/sql/data_view_test.sql - the saved records for the people who look
-- after a tool (dame_data_rows, dame_table_report_set, dame_table_create with
-- p_report; db/07_data.sql): who reads them, that a private table stays
-- closed unless it was made open to managers, that this cannot be switched on
-- once people have saved, and that every look and export is in the audit.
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
  a  uuid := '00000000-0000-4000-8000-0000000000b8';  -- admin of the space
  m  uuid := '00000000-0000-4000-8000-0000000000c8';  -- manager of the tool
  e  uuid := '00000000-0000-4000-8000-0000000000d8';  -- level edit on the tool
  ap uuid := '00000000-0000-4000-8000-0000000000e8';  -- level approve on the tool
  x  uuid := '00000000-0000-4000-8000-0000000000f8';  -- approved, has nothing
  o  uuid := '00000000-0000-4000-8000-000000000108';  -- admin of another space
  p  uuid := '00000000-0000-4000-8000-000000000118';  -- pending
  d  uuid := '00000000-0000-4000-8000-000000000128';  -- disabled, was a manager
  ca jsonb; cm jsonb; ce jsonb; cap jsonb; cx jsonb; co jsonb; cp jsonb; cd jsonb;
  s  text := 'zz-test-dview';
  s2 text := 'zz-test-dview2';
  dr text := $q$select public.dame_data_rows(%L, 'trk', %L)$q$;
  rs text := $q$select public.dame_table_report_set(%L, 'trk', %L, %L)$q$;
  q    text;
  got  text;
begin
  begin
    create schema dame_test;
    create table dame_test.results (n serial, test text, expected text, got text);

    create function dame_test.claims(p_uid uuid, p_n integer) returns jsonb
    language sql as $f$
      select jsonb_build_object('sub', p_uid, 'role', 'authenticated', 'email', 'x@test.dame',
               'session_id', ('18181818-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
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
      (a, 'a18@test.dame', 'Zz Ada', 'active'), (m, 'm18@test.dame', 'Zz Max', 'active'), (e, 'e18@test.dame', 'Zz Edi', 'active'),
      (ap, 'ap18@test.dame', 'Zz App', 'active'), (x, 'x18@test.dame', 'Zz Xan', 'active'), (o, 'o18@test.dame', 'Zz Oto', 'active'),
      (p, 'p18@test.dame', 'Zz Pen', 'pending'), (d, 'd18@test.dame', 'Zz Dis', 'disabled');
    insert into core.spaces (id, name, created_by) values (s, 'Drop', a), (s2, 'Other', o);
    insert into core.space_admins (space, user_id, added_by) values (s, a, a), (s2, o, o);
    insert into core.tools (space, id, name, created_by) values (s, 'trk', 'Tracker', a), (s, 'other', 'Other', a), (s2, 'trk', 'Tracker two', o);
    insert into core.tool_managers (space, tool, user_id, added_by) values (s, 'trk', m, a), (s, 'trk', d, a);
    insert into core.tool_access (space, tool, user_id, level, added_by) values (s, 'trk', e, 'edit', a), (s, 'trk', ap, 'approve', a);
    ca := dame_test.claims(a, 1); cm := dame_test.claims(m, 2); ce := dame_test.claims(e, 3); cap := dame_test.claims(ap, 4);
    cx := dame_test.claims(x, 5); co := dame_test.claims(o, 6); cp := dame_test.claims(p, 7); cd := dame_test.claims(d, 8);

    perform dame_test.expect('the manager makes a team table, a private one, and a private one that managers may see', 'ok/ok/ok',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'jobs', 'team', '[{"name":"title","type":"text"},{"name":"hours","type":"number"}]')) || '/' ||
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'notes', 'private', '[{"name":"text","type":"text"}]')) || '/' ||
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L, true)', s, 'trk', 'plans', 'private', '[{"name":"task","type":"text"}]')));
    perform dame_test.expect('"managers see" is kept only for a private table', 'false/false/true',
      (select string_agg(report::text, '/' order by name) from core.tool_tables where space = s and tool = 'trk'));
    perform dame_test.expect('a team table asked to be made with it: made, without it', 'ok/false',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L, true)', s, 'trk', 'shared', 'team', '[{"name":"x1","type":"text"}]')) || '/' ||
      (select 'false' where not exists (select 1 from core.tool_tables where space = s and tool = 'trk' and report and sharing <> 'private')));
    perform dame_test.expect('people save: two jobs, a private note, a plan', 'ok/ok/ok/ok',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'jobs', '{"title":"A","hours":3}')$q$, s)) || '/' ||
      dame_test.run(cap, format($q$select public.dame_rows_add(%L, 'trk', 'jobs', '{"title":"B","hours":1}')$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'notes', '{"text":"only mine"}')$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'plans', '{"task":"my plan"}')$q$, s)));

    -- ------------------------------------------------ 1. who reads the saved records
    foreach q in array array['ce', 'cap', 'cx', 'co'] loop
      perform dame_test.expect('only those who look after the tool read its records here: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(dr, s, 'jobs')));
    end loop;
    perform dame_test.expect('signed out, pending, disabled: refused', 'signed_out/pending/disabled',
      dame_test.run(null, format(dr, s, 'jobs')) || '/' || dame_test.run(cp, format(dr, s, 'jobs')) || '/' || dame_test.run(cd, format(dr, s, 'jobs')));
    perform dame_test.expect('the manager reads the team table: total, rows, the names of the people in them', '2/2/Zz Edi',
      dame_test.val(cm, format($q$select (j ->> 'total') || '/' || jsonb_array_length(j -> 'rows') || '/' ||
        (j -> 'people' ->> (select r ->> 'owner' from jsonb_array_elements(j -> 'rows') r where r ->> 'title' = 'A')) from public.dame_data_rows(%L, 'trk', 'jobs') j$q$, s)));
    perform dame_test.expect('the admin of the space reads it too', '2', dame_test.val(ca, format($q$select public.dame_data_rows(%L, 'trk', 'jobs') ->> 'total'$q$, s)));
    perform dame_test.expect('sorted and paged as asked', 'B/1',
      dame_test.val(cm, format($q$select (j -> 'rows' -> 0 ->> 'title') || '/' || jsonb_array_length(j -> 'rows') from public.dame_data_rows(%L, 'trk', 'jobs', '{"sort":"hours","limit":1}') j$q$, s)));
    perform dame_test.expect('a sort made to break the SQL, a table that is not there', 'bad_request/bad_request',
      dame_test.run(cm, format($q$select public.dame_data_rows(%L, 'trk', 'jobs', '{"sort":"hours; drop table core.audit"}')$q$, s)) || '/' || dame_test.run(cm, format(dr, s, 'nope')));
    perform dame_test.expect('the same table name on another tool', 'not_allowed', dame_test.run(cm, format($q$select public.dame_data_rows(%L, 'other', 'jobs')$q$, s)));

    -- ------------------------------------------------ 2. private stays private, unless made open to managers
    perform dame_test.expect('a private table is not shown to the manager, nor to the space admin', 'not_allowed/not_allowed',
      dame_test.run(cm, format(dr, s, 'notes')) || '/' || dame_test.run(ca, format(dr, s, 'notes')));
    perform dame_test.expect('a private table made open to managers is', '1/my plan',
      dame_test.val(cm, format($q$select (j ->> 'total') || '/' || (j -> 'rows' -> 0 ->> 'task') from public.dame_data_rows(%L, 'trk', 'plans') j$q$, s)));
    perform dame_test.expect('in the tool itself nothing changes: the manager still sees only his own plans there', '0',
      dame_test.val(cm, format($q$select jsonb_array_length(public.dame_rows_list(%L, 'trk', 'plans'))$q$, s)));
    perform dame_test.expect('the tool is told, so that it can say so to people', 'true/false',
      dame_test.val(ce, format($q$select public.dame_fields(%L, 'trk', 'plans') ->> 'managers_see'$q$, s)) || '/' ||
      dame_test.val(ce, format($q$select public.dame_fields(%L, 'trk', 'notes') ->> 'managers_see'$q$, s)));

    -- ------------------------------------------------ 3. the switch
    foreach q in array array['ce', 'cap', 'cx', 'co'] loop
      perform dame_test.expect('only a manager sets it: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(rs, s, 'notes', true)));
    end loop;
    perform dame_test.expect('switching it on once people have saved: refused, also for the space admin', 'bad_request/bad_request',
      dame_test.run(cm, format(rs, s, 'notes', true)) || '/' || dame_test.run(ca, format(rs, s, 'notes', true)));
    perform dame_test.expect('and the note is still closed', 'not_allowed', dame_test.run(cm, format(dr, s, 'notes')));
    perform dame_test.expect('it is not a setting of a team table', 'bad_request', dame_test.run(cm, format(rs, s, 'jobs', true)));
    perform dame_test.expect('switching it off is allowed at any time, and closes the records at once', 'ok/not_allowed',
      dame_test.run(cm, format(rs, s, 'plans', false)) || '/' || dame_test.run(cm, format(dr, s, 'plans')));
    perform dame_test.expect('back on is refused now: a plan was saved', 'bad_request', dame_test.run(cm, format(rs, s, 'plans', true)));
    perform dame_test.expect('on an empty private table it can be switched on', 'ok/ok/0',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'drafts', 'private', '[{"name":"text","type":"text"}]')) || '/' ||
      dame_test.run(cm, format(rs, s, 'drafts', true)) || '/' || dame_test.val(cm, format($q$select public.dame_data_rows(%L, 'trk', 'drafts') ->> 'total'$q$, s)));

    -- ------------------------------------------------ 4. the audit
    perform dame_test.expect('every first look is in the audit, with the table and the number of records', 'true',
      (select (count(*) >= 3)::text from core.audit where space = s and tool = 'trk' and action = 'data.viewed' and detail ->> 'table' = 'jobs' and detail ->> 'records' = '2'));
    perform dame_test.expect('the manager exports', 'ok',
      dame_test.run(cm, format($q$select public.dame_data_rows(%L, 'trk', 'jobs', '{"export":true,"limit":1000}')$q$, s)));
    perform dame_test.expect('an export is written as an export', '1',
      (select count(*)::text from core.audit where space = s and tool = 'trk' and action = 'data.exported' and actor = m));
    perform dame_test.expect('a later page of the same export is read', 'ok',
      dame_test.run(cm, format($q$select public.dame_data_rows(%L, 'trk', 'jobs', '{"export":true,"limit":1000,"offset":1000}')$q$, s)));
    perform dame_test.expect('and writes no second line', '1',
      (select count(*)::text from core.audit where space = s and tool = 'trk' and action = 'data.exported' and actor = m));
    perform dame_test.expect('a refused look writes nothing', '0',
      (select count(*)::text from core.audit where space = s and tool = 'trk' and action = 'data.viewed' and detail ->> 'table' = 'notes'));
    perform dame_test.expect('the switch is in the audit', 'true',
      (select (count(*) >= 2)::text from core.audit where space = s and tool = 'trk' and action = 'table.managers_see_set'));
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
