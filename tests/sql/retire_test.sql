-- tests/sql/retire_test.sql - allowed and refused cases for retiring (review
-- step R3; db/07_data.sql and db/06_releases.sql): a field or table the live
-- page uses cannot be retired; a retired one is hidden from tools, keeps its
-- values and comes back; only a retired one is deleted for good; a version
-- records what its page uses, and a roll back brings back what it needs or is
-- refused in words.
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
  a  uuid := '00000000-0000-4000-8000-0000000000bf';  -- admin of the space
  m  uuid := '00000000-0000-4000-8000-0000000000cf';  -- manager of the tool
  e  uuid := '00000000-0000-4000-8000-0000000000df';  -- level edit on the tool
  ap uuid := '00000000-0000-4000-8000-0000000000ef';  -- level approve on the tool
  x  uuid := '00000000-0000-4000-8000-0000000000ff';  -- approved, has nothing
  o  uuid := '00000000-0000-4000-8000-00000000010f';  -- admin of another space
  p  uuid := '00000000-0000-4000-8000-00000000011f';  -- pending
  d  uuid := '00000000-0000-4000-8000-00000000012f';  -- disabled, was a manager
  ca jsonb; cm jsonb; ce jsonb; cap jsonb; cx jsonb; co jsonb; cp jsonb; cd jsonb;
  s  text := 'zz-test-retire';
  s2 text := 'zz-test-retire2';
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
               'session_id', ('15151515-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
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
      (a, 'a15@test.dame', 'Zz Ada', 'active'), (m, 'm15@test.dame', 'Zz Max', 'active'), (e, 'e15@test.dame', 'Zz Edi', 'active'),
      (ap, 'ap15@test.dame', 'Zz App', 'active'), (x, 'x15@test.dame', 'Zz Xan', 'active'), (o, 'o15@test.dame', 'Zz Oto', 'active'),
      (p, 'p15@test.dame', 'Zz Pen', 'pending'), (d, 'd15@test.dame', 'Zz Dis', 'disabled');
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

    perform dame_test.expect('the manager makes two tables', 'ok/ok',
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'tasks', 'team',
        '[{"name":"title","type":"text"},{"name":"due","type":"date"},{"name":"prio","type":"choice","choices":["High","Low"]},{"name":"note","type":"longtext"}]')) || '/' ||
      dame_test.run(cm, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s, 'trk', 'extras', 'team', '[{"name":"what","type":"text"}]')));
    perform dame_test.expect('the other space has a table of the same name', 'ok',
      dame_test.run(co, format('select public.dame_table_create(%L, %L, %L, %L, %L)', s2, 'trk', 'tasks', 'team', '[{"name":"title","type":"text"},{"name":"due","type":"date"}]')));
    perform dame_test.expect('two rows', 'ok/ok',
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"One","due":"2026-12-01","note":"keep me"}')$q$, s)) || '/' ||
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'extras', '{"what":"E"}')$q$, s)));

    -- ------------------------------------------------ 1. what an upload may say it uses
    perform dame_test.expect('a list of tables that is not an object: refused', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_version_begin(%L, 'trk', '[{"name":"index.html","size":10,"sha256":"%s"}]', '', '["tasks"]')$q$, s, repeat('a', 64))));
    perform dame_test.expect('a table name made to break the SQL: refused', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_version_begin(%L, 'trk', '[{"name":"index.html","size":10,"sha256":"%s"}]', '', '{"tasks\"; drop table core.audit; --":[]}')$q$, s, repeat('a', 64))));
    perform dame_test.expect('a column that is not a name: refused', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_version_begin(%L, 'trk', '[{"name":"index.html","size":10,"sha256":"%s"}]', '', '{"tasks":["Title Here"]}')$q$, s, repeat('a', 64))));
    perform dame_test.expect('only a manager uploads: refused for edit', 'not_allowed',
      dame_test.run(ce, format($q$select public.dame_version_begin(%L, 'trk', '[{"name":"index.html","size":10,"sha256":"%s"}]', '', '{"tasks":["title"]}')$q$, s, repeat('a', 64))));

    -- ------------------------------------------------ 2. before any version is live, anything can be retired; who may
    foreach q in array array['ce', 'cap', 'cx', 'co'] loop
      perform dame_test.expect('only a manager retires a field: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(rc, s, 'trk', 'tasks', 'note')));
      perform dame_test.expect('only a manager retires a table: refused for ' || q, 'not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(rt, s, 'trk', 'extras')));
      perform dame_test.expect('only a manager brings back: refused for ' || q, 'not_allowed/not_allowed',
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(bc, s, 'trk', 'tasks', 'note')) || '/' ||
        dame_test.run(case q when 'ce' then ce when 'cap' then cap when 'cx' then cx else co end, format(bt, s, 'trk', 'extras')));
    end loop;
    perform dame_test.expect('signed out, pending, disabled: refused', 'signed_out/pending/disabled',
      dame_test.run(null, format(rc, s, 'trk', 'tasks', 'note')) || '/' || dame_test.run(cp, format(rc, s, 'trk', 'tasks', 'note')) || '/' || dame_test.run(cd, format(rt, s, 'trk', 'extras')));
    perform dame_test.expect('a field that is not there, a standard column, a name made to break the SQL', 'bad_request/bad_request/bad_request',
      dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'nope')) || '/' || dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'owner')) || '/' ||
      dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note"; drop table core.audit; --')));
    perform dame_test.expect('the only field of a table is not retired', 'bad_request', dame_test.run(cm, format(rc, s, 'trk', 'extras', 'what')));

    -- ------------------------------------------------ 3. a live version protects what it uses
    v1 := dame_test.upload(cm, s, '{"tasks":["title","due","prio","note"],"extras":null}');
    perform dame_test.expect('version 1 (uses all four fields and extras) goes live', 'ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v1)));
    perform dame_test.expect('a field the live page uses is not retired', 'bad_request', dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note')));
    perform dame_test.expect('nor a table it uses, also when its columns are not known', 'bad_request/bad_request',
      dame_test.run(cm, format(rt, s, 'trk', 'tasks')) || '/' || dame_test.run(cm, format(rt, s, 'trk', 'extras')));
    perform dame_test.expect('not by the admin of the space either', 'bad_request', dame_test.run(ca, format(rc, s, 'trk', 'tasks', 'note')));
    v2 := dame_test.upload(cm, s, '{"tasks":["title","due","prio"]}');
    perform dame_test.expect('while version 2 is only the preview, version 1 still protects', 'bad_request', dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note')));
    perform dame_test.expect('version 2 (no note, no extras) goes live', 'ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v2)));

    -- ------------------------------------------------ 4. retired: hidden from tools, values kept
    perform dame_test.expect('now note is retired, and the table extras', 'ok/ok',
      dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note')) || '/' || dame_test.run(cm, format(rt, s, 'trk', 'extras')));
    perform dame_test.expect('retiring twice: the field is refused, the table says nothing', 'bad_request/ok',
      dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note')) || '/' || dame_test.run(cm, format(rt, s, 'trk', 'extras')));
    perform dame_test.expect('a row no longer shows the retired field', 'false',
      dame_test.val(ce, format($q$select bool_or(r ? 'note')::text from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r$q$, s)));
    perform dame_test.expect('nor does get, add or update', 'false/false/false',
      dame_test.val(ce, format($q$select (public.dame_rows_get(%L, 'trk', 'tasks', (select (r ->> 'id')::uuid from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r limit 1)) ? 'note')::text$q$, s, s)) || '/' ||
      dame_test.val(ce, format($q$select (public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Two"}') ? 'note')::text$q$, s)) || '/' ||
      dame_test.val(ce, format($q$select (public.dame_rows_update(%L, 'trk', 'tasks', (select (r ->> 'id')::uuid from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'title' = 'Two'), '{"prio":"Low"}') ? 'note')::text$q$, s, s)));
    perform dame_test.expect('a tool cannot save, sort or filter on the retired field', 'bad_request/bad_request/bad_request',
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'tasks', '{"title":"Three","note":"x"}')$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_list(%L, 'trk', 'tasks', '{"sort":"note"}')$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_list(%L, 'trk', 'tasks', '{"where":{"note":"keep me"}}')$q$, s)));
    perform dame_test.expect('the fields a tool reads leave it out', 'title,due,prio',
      dame_test.val(ce, format($q$select string_agg(f ->> 'name', ',' order by k) from jsonb_array_elements(public.dame_fields(%L, 'trk', 'tasks') -> 'fields') with ordinality z (f, k)$q$, s)));
    perform dame_test.expect('the value is still in the table', 'keep me',
      dame_test.peek(format('select note from %I.tasks where title = %L', core.tool_schema(s, 'trk', false), 'One')));
    perform dame_test.expect('the retired table cannot be read or saved to, in words', 'bad_request/bad_request/bad_request',
      dame_test.run(ce, format($q$select public.dame_rows_list(%L, 'trk', 'extras')$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_rows_add(%L, 'trk', 'extras', '{"what":"x"}')$q$, s)) || '/' ||
      dame_test.run(ce, format($q$select public.dame_fields(%L, 'trk', 'extras')$q$, s)));
    perform dame_test.expect('its row is still there', '1', dame_test.peek(format('select count(*)::text from %I.extras', core.tool_schema(s, 'trk', false))));
    perform dame_test.expect('the manager sees both as retired in the list of tables', 'true/true',
      dame_test.val(cm, format($q$select ((select t -> 'retired_at' from jsonb_array_elements(public.dame_tables_list(%L, 'trk')) t where t ->> 'name' = 'extras') <> 'null'::jsonb)::text || '/' ||
        (select (c ? 'retired')::text from jsonb_array_elements(public.dame_tables_list(%L, 'trk')) t, jsonb_array_elements(t -> 'columns') c where t ->> 'name' = 'tasks' and c ->> 'name' = 'note')$q$, s, s)));
    perform dame_test.expect('field settings take the three live fields', 'ok',
      dame_test.run(cm, format($q$select public.dame_table_fields_set(%L, 'trk', 'tasks', '[{"name":"due"},{"name":"title"},{"name":"prio"}]')$q$, s)));
    perform dame_test.expect('and leave the retired field alone, at the end', 'due,title,prio,note',
      (select string_agg(c ->> 'name', ',' order by k) from core.tool_tables t, jsonb_array_elements(t.columns) with ordinality z (c, k) where t.space = s and t.tool = 'trk' and t.name = 'tasks'));
    perform dame_test.expect('a new column of the retired name is refused: bring it back instead', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_table_add_column(%L, 'trk', 'tasks', '{"name":"note","type":"text"}')$q$, s)));
    perform dame_test.expect('the audit says what was retired', '1/1',
      (select count(*)::text from core.audit where space = s and action = 'table.column_retired' and detail ->> 'column' = 'note') || '/' ||
      (select count(*)::text from core.audit where space = s and action = 'table.retired' and detail ->> 'table' = 'extras'));

    -- ------------------------------------------------ 5. bringing back, by hand and by a roll back
    perform dame_test.expect('the manager brings note back, with its value', 'ok/keep me',
      dame_test.run(cm, format(bc, s, 'trk', 'tasks', 'note')) || '/' ||
      dame_test.val(ce, format($q$select r ->> 'note' from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'title' = 'One'$q$, s)));
    perform dame_test.expect('bringing back what is not retired: refused', 'bad_request', dame_test.run(cm, format(bc, s, 'trk', 'tasks', 'note')));
    perform dame_test.expect('retired again', 'ok', dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note')));
    perform dame_test.expect('rolling back to version 1 brings back the field and the table it needs', 'ok/keep me/E',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v1)) || '/' ||
      dame_test.val(ce, format($q$select r ->> 'note' from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'tasks')) r where r ->> 'title' = 'One'$q$, s)) || '/' ||
      dame_test.val(ce, format($q$select r ->> 'what' from jsonb_array_elements(public.dame_rows_list(%L, 'trk', 'extras')) r$q$, s)));
    perform dame_test.expect('and the audit says for which version', v1::text || '/' || v1::text,
      (select detail ->> 'for_version' from core.audit where space = s and action = 'table.column_restored' and detail ? 'for_version') || '/' ||
      (select detail ->> 'for_version' from core.audit where space = s and action = 'table.restored' and detail ? 'for_version'));

    -- ------------------------------------------------ 6. deleting for good: only what is retired; then a roll back is refused
    perform dame_test.expect('version 2 live again; note and extras retired', 'ok/ok/ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v2)) || '/' ||
      dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'note')) || '/' || dame_test.run(cm, format(rt, s, 'trk', 'extras')));
    perform dame_test.expect('a field that is not retired is not deleted', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_table_drop_column(%L, 'trk', 'tasks', 'due', 'due')$q$, s)));
    perform dame_test.expect('a table that is not retired is not deleted', 'bad_request',
      dame_test.run(cm, format($q$select public.dame_table_drop(%L, 'trk', 'tasks', 'tasks')$q$, s)));
    perform dame_test.expect('the retired field is deleted for good after its name is typed', 'bad_request/ok',
      dame_test.run(cm, format($q$select public.dame_table_drop_column(%L, 'trk', 'tasks', 'note', 'Note')$q$, s)) || '/' ||
      dame_test.run(cm, format($q$select public.dame_table_drop_column(%L, 'trk', 'tasks', 'note', 'note')$q$, s)));
    perform dame_test.expect('rolling back to version 1 is now refused, and version 2 stays live', 'bad_request/' || v2::text,
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v1)) || '/' ||
      (select live_version::text from core.tools where space = s and id = 'trk'));
    perform dame_test.expect('previewing version 1 is refused too', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_preview(%L, %L, %s)', s, 'trk', v1)));
    v3 := dame_test.upload(cm, s, '{"tasks":["title","due","prio"],"extras":["what"]}');
    perform dame_test.expect('previewing version 3 is allowed', 'ok',
      dame_test.run(cm, format('select public.dame_version_preview(%L, %L, %s)', s, 'trk', v3)));
    perform dame_test.expect('and brings the retired table back', 'true',
      (select (retired_at is null)::text from core.tool_tables where space = s and tool = 'trk' and name = 'extras'));
    perform dame_test.expect('retired again and deleted for good', 'okok',
      dame_test.run(cm, format(rt, s, 'trk', 'extras')) || dame_test.run(cm, format($q$select public.dame_table_drop(%L, 'trk', 'extras', 'extras')$q$, s)));
    perform dame_test.expect('version 3 cannot go live: its table is gone', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v3)));

    -- ------------------------------------------------ 7. a version uploaded before the site recorded what a page uses
    v4 := dame_test.upload(cm, s, null);
    perform dame_test.expect('a version without a record goes live as before', 'ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v4)));
    perform dame_test.expect('while it is live nothing is retired: the site does not know what it uses', 'bad_request/bad_request',
      dame_test.run(cm, format(rc, s, 'trk', 'tasks', 'due')) || '/' || dame_test.run(cm, format(rt, s, 'trk', 'tasks')));
    perform dame_test.expect('the other space''s table is untouched', 'title,due/true',
      (select string_agg(c ->> 'name', ',' order by k) || '/' || bool_and(t.retired_at is null)::text
         from core.tool_tables t, jsonb_array_elements(t.columns) with ordinality z (c, k) where t.space = s2 and t.tool = 'trk' and t.name = 'tasks'));
    perform dame_test.expect('the audit is still there', 'true', (to_regclass('core.audit') is not null)::text);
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
