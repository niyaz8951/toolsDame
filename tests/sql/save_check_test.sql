-- tests/sql/save_check_test.sql - two people on one record (review step R6;
-- dame_rows_update with p_seen, db/07_data.sql): a save made on a record that
-- someone changed meanwhile is refused and writes nothing; a save on the
-- record as it is goes through; without p_seen nothing changes for old callers.
-- Serves: contract 5 (Data) and 3 (Access).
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
  a  uuid := '00000000-0000-4000-8000-0000000000b9';  -- admin of the space
  m  uuid := '00000000-0000-4000-8000-0000000000c9';  -- manager of the tool
  e  uuid := '00000000-0000-4000-8000-0000000000d9';  -- level edit on the tool
  ap uuid := '00000000-0000-4000-8000-0000000000e9';  -- level approve on the tool
  x  uuid := '00000000-0000-4000-8000-0000000000f9';  -- approved, has nothing
  o  uuid := '00000000-0000-4000-8000-000000000109';  -- admin of another space
  p  uuid := '00000000-0000-4000-8000-000000000119';  -- pending
  d  uuid := '00000000-0000-4000-8000-000000000129';  -- disabled, was a manager
  ca jsonb; cm jsonb; ce jsonb; cap jsonb; cx jsonb; co jsonb; cp jsonb; cd jsonb;
  s  text := 'zz-test-savechk';
  s2 text := 'zz-test-savechk2';
  rid uuid; seen1 text; seen2 text;
  up text := $q$select public.dame_rows_update(%L, 'trk', 'tasks', %L, %L::jsonb, false, %L)$q$;
  q    text;
  got  text;
begin
  begin
    create schema dame_test;
    create table dame_test.results (n serial, test text, expected text, got text);

    create function dame_test.claims(p_uid uuid, p_n integer) returns jsonb
    language sql as $f$
      select jsonb_build_object('sub', p_uid, 'role', 'authenticated', 'email', 'x@test.dame',
               'session_id', ('17171717-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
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
      (a, 'a17@test.dame', 'Zz Ada', 'active'), (m, 'm17@test.dame', 'Zz Max', 'active'), (e, 'e17@test.dame', 'Zz Edi', 'active'),
      (ap, 'ap17@test.dame', 'Zz App', 'active'), (x, 'x17@test.dame', 'Zz Xan', 'active'), (o, 'o17@test.dame', 'Zz Oto', 'active'),
      (p, 'p17@test.dame', 'Zz Pen', 'pending'), (d, 'd17@test.dame', 'Zz Dis', 'disabled');
    insert into core.spaces (id, name, created_by) values (s, 'Drop', a), (s2, 'Other', o);
    insert into core.space_admins (space, user_id, added_by) values (s, a, a), (s2, o, o);
    insert into core.tools (space, id, name, created_by) values (s, 'trk', 'Tracker', a), (s, 'other', 'Other', a), (s2, 'trk', 'Tracker two', o);
    insert into core.tool_managers (space, tool, user_id, added_by) values (s, 'trk', m, a), (s, 'trk', d, a);
    insert into core.tool_access (space, tool, user_id, level, added_by) values (s, 'trk', e, 'edit', a), (s, 'trk', ap, 'approve', a);
    ca := dame_test.claims(a, 1); cm := dame_test.claims(m, 2); ce := dame_test.claims(e, 3); cap := dame_test.claims(ap, 4);
    cx := dame_test.claims(x, 5); co := dame_test.claims(o, 6); cp := dame_test.claims(p, 7); cd := dame_test.claims(d, 8);

    perform dame_test.expect('the manager makes a team table', 'ok',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'tasks', 'team', '[{"name":"title","type":"text"},{"name":"prio","type":"text"}]')));
    rid := (dame_test.val(cm, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"One","prio":"Low"}') ->> 'id'$q$, s)))::uuid;
    seen1 := dame_test.val(ce, format($q$select public.dame_rows_get(%L, 'trk', 'tasks', %L) ->> 'updated_at'$q$, s, rid));
    perform dame_test.expect('two people open the same record and see the same moment', 'true',
      (seen1 = dame_test.val(cap, format($q$select public.dame_rows_get(%L, 'trk', 'tasks', %L) ->> 'updated_at'$q$, s, rid)))::text);

    perform dame_test.expect('the first one saves: accepted', 'ok', dame_test.run(ce, format(up, s, rid, '{"prio":"High"}', seen1)));
    perform dame_test.expect('the second one saves on what he saw: refused, with the code "changed"', 'changed',
      dame_test.run(cap, format(up, s, rid, '{"title":"Mine"}', seen1)));
    perform dame_test.expect('the refusal names who changed it', 'true',
      (dame_test.val(cap, format(up, s, rid, '{"title":"Mine"}', seen1)) like 'refused: changed%')::text);
    perform dame_test.expect('nothing of the refused save was written', 'One/High',
      dame_test.val(cap, format($q$select (r ->> 'title') || '/' || (r ->> 'prio') from public.dame_rows_get(%L, 'trk', 'tasks', %L) r$q$, s, rid)));
    seen2 := dame_test.val(cap, format($q$select public.dame_rows_get(%L, 'trk', 'tasks', %L) ->> 'updated_at'$q$, s, rid));
    perform dame_test.expect('after looking again, his save goes through and keeps the other change', 'ok/Mine/High',
      dame_test.run(cap, format(up, s, rid, '{"title":"Mine"}', seen2)) || '/' ||
      dame_test.val(cap, format($q$select (r ->> 'title') || '/' || (r ->> 'prio') from public.dame_rows_get(%L, 'trk', 'tasks', %L) r$q$, s, rid)));
    perform dame_test.expect('the same person saving twice from one stale view is refused the second time too', 'changed',
      dame_test.run(cap, format(up, s, rid, '{"title":"Again"}', seen2)));
    perform dame_test.expect('a caller that sends no moment is treated as before: saved', 'ok',
      dame_test.run(cm, format($q$select public.dame_rows_update(%L, 'trk', 'tasks', %L, '{"prio":"Low"}')$q$, s, rid)));
    perform dame_test.expect('a moment that is not a time is refused, not ignored', 'false',
      (dame_test.run(cm, format(up, s, rid, '{"prio":"X"}', 'yesterday-ish')) = 'ok')::text);
    perform dame_test.expect('the level still decides first: a person without the tool gets not_allowed, not "changed"', 'not_allowed',
      dame_test.run(cx, format(up, s, rid, '{"prio":"X"}', seen1)));
    perform dame_test.expect('signed out, pending, disabled: refused as ever', 'signed_out/pending/disabled',
      dame_test.run(null, format(up, s, rid, '{"prio":"X"}', seen1)) || '/' || dame_test.run(cp, format(up, s, rid, '{"prio":"X"}', seen1)) || '/' || dame_test.run(cd, format(up, s, rid, '{"prio":"X"}', seen1)));
    perform dame_test.expect('a row that is gone says so, whatever moment is sent', 'bad_request',
      dame_test.run(cm, format(up, s, '00000000-0000-4000-8000-00000000ffff', '{"prio":"X"}', seen1)));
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
