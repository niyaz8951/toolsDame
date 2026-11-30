-- tests/sql/health_test.sql - health at a glance (dame_health_site,
-- dame_health_space; db/08_health.sql): IT reads the site, a space admin his
-- own space and no other, nobody else anything; the numbers are right; no
-- saved value and no email is in the answer; nothing is written.
-- Serves: contract 3 (Access) and 7 (Audit).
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
  a  uuid := '00000000-0000-4000-8000-0000000000b7';  -- admin of the space
  m  uuid := '00000000-0000-4000-8000-0000000000c7';  -- manager of the tool
  e  uuid := '00000000-0000-4000-8000-0000000000d7';  -- level edit on the tool
  ap uuid := '00000000-0000-4000-8000-0000000000e7';  -- level approve on the tool
  x  uuid := '00000000-0000-4000-8000-0000000000f7';  -- approved, has nothing
  o  uuid := '00000000-0000-4000-8000-000000000107';  -- admin of another space
  p  uuid := '00000000-0000-4000-8000-000000000117';  -- pending
  d  uuid := '00000000-0000-4000-8000-000000000127';  -- disabled, was a manager
  ca jsonb; cm jsonb; ce jsonb; cap jsonb; cx jsonb; co jsonb; cp jsonb; cd jsonb;
  s  text := 'zz-test-health';
  s2 text := 'zz-test-health2';
  it uuid := '00000000-0000-4000-8000-000000000137';  -- an IT admin
  cit jsonb;
  hs text := $q$select public.dame_health_space(%L)$q$;
  n0 bigint;
  q    text;
  got  text;
begin
  begin
    create schema dame_test;
    create table dame_test.results (n serial, test text, expected text, got text);

    create function dame_test.claims(p_uid uuid, p_n integer) returns jsonb
    language sql as $f$
      select jsonb_build_object('sub', p_uid, 'role', 'authenticated', 'email', 'x@test.dame',
               'session_id', ('19191919-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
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
      (a, 'a19@test.dame', 'Zz Ada', 'active'), (m, 'm19@test.dame', 'Zz Max', 'active'), (e, 'e19@test.dame', 'Zz Edi', 'active'),
      (ap, 'ap19@test.dame', 'Zz App', 'active'), (x, 'x19@test.dame', 'Zz Xan', 'active'), (o, 'o19@test.dame', 'Zz Oto', 'active'),
      (p, 'p19@test.dame', 'Zz Pen', 'pending'), (d, 'd19@test.dame', 'Zz Dis', 'disabled');
    insert into core.spaces (id, name, created_by) values (s, 'Drop', a), (s2, 'Other', o);
    insert into core.space_admins (space, user_id, added_by) values (s, a, a), (s2, o, o);
    insert into core.tools (space, id, name, created_by) values (s, 'trk', 'Tracker', a), (s, 'other', 'Other', a), (s2, 'trk', 'Tracker two', o);
    insert into core.tool_managers (space, tool, user_id, added_by) values (s, 'trk', m, a), (s, 'trk', d, a);
    insert into core.tool_access (space, tool, user_id, level, added_by) values (s, 'trk', e, 'edit', a), (s, 'trk', ap, 'approve', a);
    ca := dame_test.claims(a, 1); cm := dame_test.claims(m, 2); ce := dame_test.claims(e, 3); cap := dame_test.claims(ap, 4);
    cx := dame_test.claims(x, 5); co := dame_test.claims(o, 6); cp := dame_test.claims(p, 7); cd := dame_test.claims(d, 8);

    create function dame_test.peek_health(p_claims jsonb) returns text
    language plpgsql as $f$
    declare v text;
    begin
      -- A table in the tool's schema without row security: exactly what the security check exists to find.
      execute 'create table t_zz_test_health__trk.zz_open (x int)';
      v := dame_test.val(p_claims, $q$select count(*) from jsonb_array_elements(public.dame_health_site() -> 'security') c where c ->> 'object' like '%zz_open%'$q$);
      execute 'drop table t_zz_test_health__trk.zz_open';
      return v;
    end $f$;

    insert into core.profiles (id, email, name, status, is_it) values (it, 'it19@test.dame', 'Zz Ita', 'active', true);
    cit := dame_test.claims(it, 9);
    perform dame_test.expect('a table with two records and a secret-looking value', 'ok/ok/ok',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'jobs', 'team', '[{"name":"title","type":"text"}]')) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'jobs', '{"title":"ZZSECRETVALUE"}')$q$, s)) || '/' ||
      dame_test.run(cap, format($q$select public.dame_rows_add(%L, 'trk', 'jobs', '{"title":"B"}')$q$, s)));
    n0 := (select count(*) from core.audit where action <> 'user.signed_in');

    -- ------------------------------------------------ 1. a space's health
    foreach q in array array['cm', 'ce', 'cap', 'cx', 'co'] loop
      perform dame_test.expect('only an admin of the space reads its health: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'cm' then cm when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(hs, s)));
    end loop;
    perform dame_test.expect('signed out, pending, disabled: refused', 'signed_out/pending/disabled',
      dame_test.run(null, format(hs, s)) || '/' || dame_test.run(cp, format(hs, s)) || '/' || dame_test.run(cd, format(hs, s)));
    perform dame_test.expect('the admin reads his space: its two tools, the records, the people', 'Drop/2/2/1/1',
      dame_test.val(ca, format($q$select (j ->> 'name') || '/' || jsonb_array_length(j -> 'tools') || '/' ||
        (select t ->> 'records' from jsonb_array_elements(j -> 'tools') t where t ->> 'id' = 'trk') || '/' ||
        (select t ->> 'tables' from jsonb_array_elements(j -> 'tools') t where t ->> 'id' = 'trk') || '/' || (j ->> 'admins')
        from public.dame_health_space(%L) j$q$, s)));
    perform dame_test.expect('a tool that was never built shows as not live', 'true',
      dame_test.val(ca, format($q$select bool_and(t -> 'live' = 'null'::jsonb)::text from jsonb_array_elements(public.dame_health_space(%L) -> 'tools') t$q$, s)));
    perform dame_test.expect('the admin of another space reads his own, not this one', 'ok/not_allowed',
      dame_test.run(co, format(hs, s2)) || '/' || dame_test.run(co, format(hs, s)));
    perform dame_test.expect('an IT admin reads any space', 'ok', dame_test.run(cit, format(hs, s)));
    perform dame_test.expect('a space that is not there', 'false', (dame_test.run(cit, format(hs, 'zz-no-such-space')) = 'ok')::text);
    perform dame_test.expect('no saved value and no email is in the answer', 'false/false',
      dame_test.val(ca, format($q$select (public.dame_health_space(%L)::text like '%%ZZSECRETVALUE%%')::text$q$, s)) || '/' ||
      dame_test.val(ca, format($q$select (public.dame_health_space(%L)::text like '%%@test.dame%%')::text$q$, s)));

    -- ------------------------------------------------ 2. the site's health
    foreach q in array array['ca', 'cm', 'ce', 'cx', 'co'] loop
      perform dame_test.expect('only IT reads the site''s health: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ca' then ca when 'cm' then cm when 'ce' then ce when 'cx' then cx else co end, 'select public.dame_health_site()'));
    end loop;
    perform dame_test.expect('signed out, pending, disabled: refused', 'signed_out/pending/disabled',
      dame_test.run(null, 'select public.dame_health_site()') || '/' || dame_test.run(cp, 'select public.dame_health_site()') || '/' || dame_test.run(cd, 'select public.dame_health_site()'));
    perform dame_test.expect('IT reads it: the security check is clean, both test spaces are in it', '0/2',
      dame_test.val(cit, format($q$select jsonb_array_length(j -> 'security') || '/' ||
        (select count(*) from jsonb_array_elements(j -> 'spaces') x where x ->> 'space' in (%L, %L)) from public.dame_health_site() j$q$, s, s2)));
    perform dame_test.expect('it counts the people by state', 'true/true/true',
      dame_test.val(cit, $q$select ((j -> 'people' ->> 'pending')::int >= 1)::text || '/' || ((j -> 'people' ->> 'disabled')::int >= 1)::text || '/' ||
        ((j -> 'people' ->> 'it_admins')::int >= 1)::text from public.dame_health_site() j$q$));
    perform dame_test.expect('no saved value and no email is in the answer', 'false/false',
      dame_test.val(cit, $q$select (public.dame_health_site()::text like '%ZZSECRETVALUE%')::text$q$) || '/' ||
      dame_test.val(cit, $q$select (public.dame_health_site()::text like '%@test.dame%')::text$q$));
    perform dame_test.expect('a table that breaks a rule shows up in the site''s health', '1',
      dame_test.peek_health(cit));
    perform dame_test.expect('looking at health wrote nothing to the audit (a first sign-in of a session aside)', '0', ((select count(*) from core.audit where action <> 'user.signed_in') - n0)::text);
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
