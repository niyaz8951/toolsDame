-- tests/sql/guard_test.sql - allowed and refused cases for the guard (db/10_guard.sql): the
-- database's own check of every page, a held version and IT letting it through, the watch
-- over a live tool's data (too fast, many deletions, pause, start again), deleted records
-- put back, the shell's report, the guard's two limits.
-- Serves: contract 6 (Releases: check), contract 7 (Audit), SECURITY "The guard".
-- Must not change: the test leaves nothing behind. Everything it creates is undone before
-- the result is shown, including its audit rows. A later delivery adds cases, never removes one.
--
-- How to run: on a database built from db/, paste the whole file into the SQL editor and press Run.
-- First row is the summary; any row with pass = false is a failure.

drop table if exists dame_test_result;

do $test$
declare
  v_results jsonb := '[]'::jsonb;
  v_error   text;
  a  uuid := '00000000-0000-4000-8000-0000000000a9';  -- admin of the space
  m  uuid := '00000000-0000-4000-8000-0000000000b9';  -- manager of the tool
  r  uuid := '00000000-0000-4000-8000-0000000000c9';  -- level read
  e  uuid := '00000000-0000-4000-8000-0000000000d9';  -- level edit
  ap uuid := '00000000-0000-4000-8000-0000000000e9';  -- level approve (not a manager)
  x  uuid := '00000000-0000-4000-8000-0000000000f9';  -- approved, has nothing
  o  uuid := '00000000-0000-4000-8000-000000000019';  -- admin of another space
  i  uuid := '00000000-0000-4000-8000-000000000029';  -- IT admin
  j  uuid := '00000000-0000-4000-8000-000000000039';  -- a second IT admin
  pe uuid := '00000000-0000-4000-8000-000000000049';  -- pending
  di uuid := '00000000-0000-4000-8000-000000000059';  -- disabled
  ca jsonb; cm jsonb; cr jsonb; ce jsonb; cap jsonb; cx jsonb; co jsonb; ci jsonb; cj jsonb; cpe jsonb; cdi jsonb;
  s  text := 'zz-test-guard';
  s2 text := 'zz-test-guard-two';
  clean text := '<!doctype html><html><head><link rel="stylesheet" href="/_dame/v1/dame.css"><script src="/_dame/v1/dame.js"></script>'
             || '<script src="/_dame/v1/lib/exceljs.js"></script></head><body><main class="dame-page"><p>A clean tool.</p>'
             || '<img src="data:image/png;base64,' || repeat('QUJD', 3000) || '"></main><script>var box = el.getBoundingClientRect().top; '
             || 'document.body.classList.add("x"); setTimeout(function () { Dame.toast("Saved"); }, 10); var kind = "Function"; '
             || 'page.evaluate(x); window.scrollTo(0, 0); var info = { top: 1 }; info.top.toFixed(0);</script></body></html>';
  held  text := '<!doctype html><p>Held</p><script>var t = "1+1"; var v = eval(t);</script>';
  bad   text := '<!doctype html><p>Bad</p><script>fetch("https://example.com/x");</script>';
  q     text;
  n     integer := 0;
  v     integer;
  ids   text[] := '{}';
  one   text;
  k     integer;
begin
  begin
    create schema dame_test;
    create table dame_test.results (n serial, test text, expected text, got text);

    create function dame_test.claims(p_uid uuid, p_n integer) returns jsonb
    language sql as $f$
      select jsonb_build_object('sub', p_uid, 'role', 'authenticated', 'email', 'x@test.dame',
               'session_id', ('99999999-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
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
    declare v text;
    begin
      perform set_config('request.jwt.claims', coalesce(p_claims::text, ''), true);
      execute 'set local role authenticated';
      begin
        execute p_sql into v;
        execute 'reset role';
        return coalesce(v, '(null)');
      exception when others then
        execute 'reset role';
        return 'error: ' || sqlerrm;
      end;
    end $f$;

    create function dame_test.expect(p_test text, p_expected text, p_got text) returns void
    language sql as $f$
      insert into dame_test.results (test, expected, got) values (p_test, p_expected, p_got);
    $f$;

    -- The verdict and the rules found for one text.
    create function dame_test.scan(p_text text) returns text
    language sql as $f$
      select (r ->> 'verdict') || coalesce(':' || (select string_agg(f ->> 'rule', ',' order by f ->> 'rule') from jsonb_array_elements(r -> 'findings') f), '')
        from core.page_scan(p_text) r;
    $f$;

    -- The file list entry of one page, as the page announces it.
    create function dame_test.entry(p_name text, p_text text) returns jsonb
    language sql as $f$
      select jsonb_build_object('name', p_name, 'size', octet_length(p_text), 'sha256', encode(sha256(convert_to(p_text, 'UTF8')), 'hex'));
    $f$;

    -- An upload of one page by p_claims: begin, the file arrives, the check. Returns the version.
    create function dame_test.upload(p_claims jsonb, p_space text, p_tool text, p_text text) returns integer
    language plpgsql as $f$
    declare v integer; f jsonb := jsonb_build_array(dame_test.entry('index.html', p_text));
    begin
      perform set_config('request.jwt.claims', p_claims::text, true);
      execute 'set local role authenticated';
      v := public.dame_version_begin(p_space, p_tool, f, 'test');
      execute 'reset role';
      insert into storage.objects (bucket_id, name, metadata)
      values ('tools', p_space || '/' || p_tool || '/' || v || '/index.html', jsonb_build_object('size', octet_length(p_text)));
      return v;
    end $f$;

    insert into core.profiles (id, email, name, status) values
      (a, 'a9@test.dame', 'Zz Ada', 'active'), (m, 'm9@test.dame', 'Zz Max', 'active'),
      (r, 'r9@test.dame', 'Zz Rea', 'active'), (e, 'e9@test.dame', 'Zz Edi', 'active'),
      (ap, 'p9@test.dame', 'Zz App', 'active'), (x, 'x9@test.dame', 'Zz Xan', 'active'),
      (o, 'o9@test.dame', 'Zz Oto', 'active'), (pe, 'pe9@test.dame', 'Zz Pen', 'pending'),
      (di, 'di9@test.dame', 'Zz Dis', 'active');
    insert into core.profiles (id, email, name, status, is_it) values
      (i, 'i9@test.dame', 'Zz Ida IT', 'active', true), (j, 'j9@test.dame', 'Zz Jo IT', 'active', true);
    insert into core.spaces (id, name, created_by) values (s, 'Guard', a), (s2, 'Guard two', o);
    insert into core.space_admins (space, user_id, added_by) values (s, a, a), (s2, o, o);
    insert into core.tools (space, id, name, created_by) values (s, 'trk', 'Tracker', a), (s, 'other', 'Other', a);
    insert into core.tool_managers (space, tool, user_id, added_by) values (s, 'trk', m, a);
    insert into core.tool_access (space, tool, user_id, level, added_by) values
      (s, 'trk', r, 'read', a), (s, 'trk', e, 'edit', a), (s, 'trk', ap, 'approve', a), (s, 'trk', pe, 'approve', a), (s, 'trk', di, 'approve', a);
    ca := dame_test.claims(a, 1); cm := dame_test.claims(m, 2); cr := dame_test.claims(r, 3); ce := dame_test.claims(e, 4);
    cap := dame_test.claims(ap, 5); cx := dame_test.claims(x, 6); co := dame_test.claims(o, 7); ci := dame_test.claims(i, 8);
    cj := dame_test.claims(j, 9); cpe := dame_test.claims(pe, 10); cdi := dame_test.claims(di, 11);
    perform dame_test.run(ca, 'select public.dame_me()'); perform dame_test.run(cm, 'select public.dame_me()');
    perform dame_test.run(cr, 'select public.dame_me()'); perform dame_test.run(ce, 'select public.dame_me()');
    perform dame_test.run(cap, 'select public.dame_me()'); perform dame_test.run(cx, 'select public.dame_me()');
    perform dame_test.run(co, 'select public.dame_me()'); perform dame_test.run(ci, 'select public.dame_me()');
    perform dame_test.run(cj, 'select public.dame_me()'); perform dame_test.run(cdi, 'select public.dame_me()');
    update core.profiles set status = 'disabled' where id = di;

    -- ------------------------------------------------ 1. the rules, one by one
    perform dame_test.expect('a clean page passes (kit lines, a shelf library, a picture, look-alike words)', 'pass', dame_test.scan(clean));
    foreach q in array array[
      'pass|<script src = "/_dame/v1/dame.js"></script><script src=/_dame/v1/lib/exceljs.js></script><link href=''/_dame/v1/dame.css'' rel=stylesheet>',
      'refuse:password|<form><input name="p" type = ''password''></form>',
      'refuse:password|<INPUT TYPE=PASSWORD>',
      'refuse:network|<script>fetch("/x")</script>',
      'refuse:network|<script>window.fetch(u)</script>',
      'refuse:network|<script>var x = new XMLHttpRequest();</script>',
      'refuse:network|<script>new WebSocket("ws://a")</script>',
      'refuse:network|<script>new EventSource(u)</script>',
      'refuse:network|<script>navigator.sendBeacon(u, d)</script>',
      'refuse:network|<script>new RTCPeerConnection()</script>',
      'refuse:worker|<script>new Worker(u)</script>',
      'refuse:worker|<script>navigator.serviceWorker.register(u)</script>',
      'refuse:import|<script>import("./x.js")</script>',
      'refuse:storage|<script>localStorage.setItem("a", 1)</script>',
      'refuse:storage|<script>window["sessionStorage"]; sessionStorage["a"] = 1</script>',
      'refuse:storage|<script>var c = document.cookie;</script>',
      'refuse:frame|<iframe src="x"></iframe>',
      'refuse:frame|<EMBED src="x">',
      'refuse:frame|<object data="x"></object>',
      'refuse:base|<base href="https://x/">',
      'refuse:base|<meta http-equiv="refresh" content="0;url=x">',
      'refuse:outside-script|<script src="https://cdn.example.com/a.js"></script>',
      'refuse:outside-script|<script src="/_dame/v1/dame.js.evil"></script>',
      'refuse:outside-script|<script src="/_dame/v1/lib/../x.js"></script>',
      'refuse:outside-link|<link rel="stylesheet" href="https://fonts.example.com/a.css">',
      'refuse:outside-link|<link rel="icon" href="/favicon.ico">',
      'refuse:escape|<script>parent.postMessage(1, "*")</script>',
      'refuse:escape|<script>top.location = "x"</script>',
      'refuse:escape|<script>var w = window.parent;</script>',
      'refuse:escape|<script>document.domain = "x"</script>',
      'hold:eval|<script>eval(s)</script>',
      'hold:function-maker|<script>var f = new Function("a", s);</script>',
      'hold:string-timer|<script>setTimeout("go()", 5)</script>',
      'hold:char-codes|<script>String.fromCharCode(102, 101, 116, 99, 104, 40, 41, 59, 32)</script>',
      'hold:escaped-text|<script>var s = "\x66\x65\x74\x63\x68\x28\x22\x2f\x78\x22\x29\x3b";</script>',
      'hold:script-maker|<script>var s = document.createElement("SCRIPT");</script>',
      'hold:script-maker|<script>document.write("<p>")</script>',
      'hold:hidden-characters|<script>var ok = "admin' || chr(8238) || '";</script>'
    ] loop
      n := n + 1;
      perform dame_test.expect('rule case ' || n || ': ' || left(split_part(q, '|', 2), 50), split_part(q, '|', 1),
        dame_test.scan(substr(q, strpos(q, '|') + 1)));
    end loop;
    perform dame_test.expect('a long encoded block inside code is held', 'hold:long-blob',
      dame_test.scan('<script>var b = "' || repeat('QUJDRA', 300) || '";</script>'));
    perform dame_test.expect('the same block as a picture inside the page passes', 'pass',
      dame_test.scan('<img src="data:image/png;base64,' || repeat('QUJDRA', 300) || '">'));
    perform dame_test.expect('a page with both kinds is refused, and says both', 'refuse:eval,network',
      dame_test.scan('<script>eval(a); fetch(b);</script>'));
    perform dame_test.expect('what matched is given back, short and as plain text', '>fetch("https://example.com/x");</script>',
      (select f ->> 'seen' from jsonb_array_elements(core.page_scan(bad) -> 'findings') f limit 1));
    perform dame_test.expect('what matched is cut to 60 characters', '60',
      (select length(f ->> 'seen')::text from jsonb_array_elements(core.page_scan('<script>fetch("' || repeat('a', 200) || '")</script>') -> 'findings') f limit 1));
    perform dame_test.expect('every rule has a sentence and a known verdict', '0',
      (select count(*)::text from core.guard_rules() g where g.verdict not in ('refuse', 'hold') or length(g.says) < 30));

    -- ------------------------------------------------ 2. who may have a page checked
    v := dame_test.upload(cm, s, 'trk', clean);
    q := format('select public.dame_version_scan(%L, %L, %s, %L, %L)', s, 'trk', v, 'index.html', clean);
    perform dame_test.expect('signed out: no check', 'signed_out', dame_test.run(null, q));
    perform dame_test.expect('pending: no check', 'pending', dame_test.run(cpe, q));
    perform dame_test.expect('disabled: no check', 'disabled', dame_test.run(cdi, q));
    perform dame_test.expect('a person with the tool at approve, not a manager: no check', 'not_allowed', dame_test.run(cap, q));
    perform dame_test.expect('an admin of another space: no check', 'not_allowed', dame_test.run(co, q));
    perform dame_test.expect('another manager cannot check an upload he did not start', 'bad_request', dame_test.run(ca, q));
    perform dame_test.expect('a page the version does not have', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_scan(%L, %L, %s, %L, %L)', s, 'trk', v, 'help.html', clean)));
    perform dame_test.expect('a version of another tool', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_scan(%L, %L, %s, %L, %L)', s, 'trk', v + 5, 'index.html', clean)));
    perform dame_test.expect('a clean text that is not the stored page is not checked', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_scan(%L, %L, %s, %L, %L)', s, 'trk', v, 'index.html', '<p>clean</p>')));
    perform dame_test.expect('the stored page with one character changed is not checked', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_scan(%L, %L, %s, %L, %L)', s, 'trk', v, 'index.html', replace(clean, 'clean', 'Clean'))));
    perform dame_test.expect('no text: not checked', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_scan(%L, %L, %s, %L, null)', s, 'trk', v, 'index.html')));
    perform dame_test.expect('nothing was written by the refused checks', '0',
      (select count(*)::text from core.version_checks where space = s));
    perform dame_test.expect('closing it before the check is refused', 'not_checked',
      dame_test.run(cm, format('select public.dame_version_seal(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('the uploader has it checked: pass', 'pass', dame_test.val(cm, q || ' ->> ''verdict'''));
    perform dame_test.expect('checking twice keeps one line', '1', (select count(*)::text from core.version_checks where space = s and version = v));
    perform dame_test.expect('a passing page leaves no audit line', '0',
      (select count(*)::text from core.audit where space = s and action like 'version.check%'));
    perform dame_test.expect('closed', 'ok', dame_test.run(cm, format('select public.dame_version_seal(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('the upload line says the check passed', 'pass',
      (select detail ->> 'check' from core.audit where space = s and action = 'version.uploaded' order by id desc limit 1));
    perform dame_test.expect('it goes live', 'ok', dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('the versions list says pass, with the fingerprints', 'pass/1',
      dame_test.val(cm, format($q$select (r -> 'versions' -> 0 ->> 'check') || '/' || jsonb_array_length(r -> 'versions' -> 0 -> 'files') from public.dame_versions_list(%L, %L) r$q$, s, 'trk')));

    -- ------------------------------------------------ 3. a refused page never goes live
    v := dame_test.upload(cm, s, 'trk', bad);
    perform dame_test.expect('a page that calls a server is refused by the check', 'refuse',
      dame_test.val(cm, format('select public.dame_version_scan(%L, %L, %s, %L, %L) ->> ''verdict''', s, 'trk', v, 'index.html', bad)));
    perform dame_test.expect('the audit says so, with the rule', 'version.check_refused/network',
      (select action || '/' || (detail -> 'rules' ->> 0) from core.audit where space = s order by id desc limit 1));
    perform dame_test.expect('it cannot be closed', 'check_refused',
      dame_test.run(cm, format('select public.dame_version_seal(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('the refusal says why in plain words', 'yes',
      case when dame_test.val(cm, format('select public.dame_version_seal(%L, %L, %s)::text', s, 'trk', v)) like '%calls a server%' then 'yes' else 'no' end);
    perform dame_test.expect('it is still an upload, not a version', 'uploading',
      (select state from core.tool_versions where space = s and tool = 'trk' and version = v));
    perform dame_test.expect('it cannot go live', 'bad_request',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));
    update core.tool_versions set state = 'ready', sealed_at = now() where space = s and tool = 'trk' and version = v;
    perform dame_test.expect('even made ready behind the site''s back, it cannot go live', 'check_refused',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('nor can IT let a refused page through', 'bad_request',
      dame_test.run(cj, format('select public.dame_version_clear(%L, %L, %s, %L)', s, 'trk', v, 'I looked at it and it is fine.')));

    -- ------------------------------------------------ 4. a held page waits for IT
    v := dame_test.upload(cm, s, 'trk', held);
    perform dame_test.expect('a page with eval is held', 'hold',
      dame_test.val(cm, format('select public.dame_version_scan(%L, %L, %s, %L, %L) ->> ''verdict''', s, 'trk', v, 'index.html', held)));
    perform dame_test.expect('the audit says it was held', 'version.check_held',
      (select action from core.audit where space = s order by id desc limit 1));
    perform dame_test.expect('it closes and becomes the preview', 'ok',
      dame_test.run(cm, format('select public.dame_version_seal(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('the manager tries it in the preview', 'ok',
      dame_test.run(cm, format('select public.dame_tool_open(%L, %L, true)', s, 'trk')));
    perform dame_test.expect('it cannot go live before IT looked', 'check_held',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('the versions list says hold, with what was found', 'hold/eval',
      dame_test.val(cm, format($q$select (r -> 'versions' -> 0 ->> 'check') || '/' || (r -> 'versions' -> 0 -> 'findings' -> 0 ->> 'rule') from public.dame_versions_list(%L, %L) r$q$, s, 'trk')));
    q := format('select public.dame_version_clear(%L, %L, %s, %L)', s, 'trk', v, 'Looked at the eval: it adds two numbers only.');
    perform dame_test.expect('the manager cannot let it through', 'not_allowed', dame_test.run(cm, q));
    perform dame_test.expect('the space admin cannot let it through', 'not_allowed', dame_test.run(ca, q));
    perform dame_test.expect('signed out cannot let it through', 'signed_out', dame_test.run(null, q));
    perform dame_test.expect('IT must say what it looked at', 'bad_request',
      dame_test.run(ci, format('select public.dame_version_clear(%L, %L, %s, %L)', s, 'trk', v, 'ok')));
    perform dame_test.expect('IT lets it through', 'ok', dame_test.run(ci, q));
    perform dame_test.expect('a second time is refused', 'bad_request', dame_test.run(cj, q));
    perform dame_test.expect('the audit says who let it through and why', 'version.cleared/Looked at the eval: it adds two numbers only.',
      (select action || '/' || (detail ->> 'note') from core.audit where space = s order by id desc limit 1));
    perform dame_test.expect('now it goes live', 'ok', dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('the list says cleared, by whom', 'cleared/Zz Ida IT',
      dame_test.val(cm, format($q$select (r -> 'versions' -> 0 ->> 'check') || '/' || (r -> 'versions' -> 0 -> 'cleared' ->> 'by') from public.dame_versions_list(%L, %L) r$q$, s, 'trk')));
    -- IT's own upload: another IT admin looks at it.
    v := dame_test.upload(ci, s, 'other', held);
    perform dame_test.run(ci, format('select public.dame_version_scan(%L, %L, %s, %L, %L)', s, 'other', v, 'index.html', held));
    perform dame_test.run(ci, format('select public.dame_version_seal(%L, %L, %s)', s, 'other', v));
    perform dame_test.expect('an IT admin cannot let his own upload through', 'not_allowed',
      dame_test.run(ci, format('select public.dame_version_clear(%L, %L, %s, %L)', s, 'other', v, 'My own page, I know it.')));
    perform dame_test.expect('a second IT admin can', 'ok',
      dame_test.run(cj, format('select public.dame_version_clear(%L, %L, %s, %L)', s, 'other', v, 'Read it: the eval adds two numbers.')));

    -- ------------------------------------------------ 5. new rules: checked again before going live
    v := (select min(version) from core.tool_versions where space = s and tool = 'trk' and state = 'ready');
    update core.version_checks set rules = 0 where space = s and tool = 'trk' and version = v;
    perform dame_test.expect('a version checked with older rules is "old"', 'old', core.version_check_state(s, 'trk', v));
    perform dame_test.expect('rolling back to it asks for a new check first', 'not_checked',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));
    perform dame_test.expect('a reader cannot check a ready version', 'not_allowed',
      dame_test.run(cr, format('select public.dame_version_scan(%L, %L, %s, %L, %L)', s, 'trk', v, 'index.html', clean)));
    perform dame_test.expect('any manager checks a ready version again (here the space admin)', 'pass',
      dame_test.val(ca, format('select public.dame_version_scan(%L, %L, %s, %L, %L) ->> ''verdict''', s, 'trk', v, 'index.html', clean)));
    perform dame_test.expect('the roll back goes through', 'ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));
    v := dame_test.upload(cm, s, 'trk', clean);
    update core.tool_versions set state = 'ready', sealed_at = now() where space = s and tool = 'trk' and version = v;
    perform dame_test.expect('a version nobody checked (made ready behind the site''s back) cannot go live', 'not_checked',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk', v)));

    -- ------------------------------------------------ 6. the watch: too fast
    perform dame_test.run(cm, format($q$select public.dame_table_create(%L, 'trk', 'bids', 'team', '[{"name":"project","type":"text"}]')$q$, s));
    for k in 1..40 loop
      ids := ids || dame_test.val(cm, format($q$select public.dame_rows_add(%L, 'trk', 'bids', '{"project":"P%s"}') ->> 'id'$q$, s, k));
    end loop;
    perform dame_test.expect('adding is not counted by the watch (the quota counts it)', '40',
      (select count(*)::text from t_zz_test_guard__trk.bids));
    q := 'select public.dame_guard_settings_set(30, 10)';
    perform dame_test.expect('a manager cannot set the guard''s limits', 'not_allowed', dame_test.run(cm, q));
    perform dame_test.expect('a space admin cannot set them', 'not_allowed', dame_test.run(ca, q));
    perform dame_test.expect('IT: too low is refused', 'bad_request', dame_test.run(ci, 'select public.dame_guard_settings_set(29, 10)'));
    perform dame_test.expect('IT: too low is refused (deletions)', 'bad_request', dame_test.run(ci, 'select public.dame_guard_settings_set(30, 9)'));
    perform dame_test.expect('IT: too high is refused', 'bad_request', dame_test.run(ci, 'select public.dame_guard_settings_set(10001, 10)'));
    perform dame_test.expect('IT sets 30 changes a minute, 10 deletions', 'ok', dame_test.run(ci, q));
    perform dame_test.expect('IT reads them back', '30/10/1',
      dame_test.val(ci, $q$select (r ->> 'changes') || '/' || (r ->> 'harms') || '/' || (r ->> 'rules') from public.dame_guard_settings_get() r$q$));
    perform dame_test.expect('a manager does not read them', 'not_allowed', dame_test.run(cm, 'select public.dame_guard_settings_get()'));
    -- The manager changes his own records: 30 go, the 31st in the same minute does not.
    n := 0;
    for k in 1..30 loop
      if dame_test.run(cm, format($q$select public.dame_rows_update(%L, 'trk', 'bids', %L, '{"project":"Q%s"}')$q$, s, ids[k], k)) = 'ok' then n := n + 1; end if;
    end loop;
    perform dame_test.expect('30 changes in a minute go through', '30', n::text);
    perform dame_test.expect('the 31st is refused: too fast', 'too_fast',
      dame_test.run(cm, format($q$select public.dame_rows_update(%L, 'trk', 'bids', %L, '{"project":"late"}')$q$, s, ids[31])));
    perform dame_test.expect('and nothing of it was written', 'P31',
      (select project from t_zz_test_guard__trk.bids where id = ids[31]::uuid));
    perform dame_test.expect('his own records: no harm counted, the tool runs', 'no',
      (select case when paused_at is null then 'no' else 'PAUSED' end from core.tools where space = s and id = 'trk'));
    perform dame_test.expect('another person is not slowed by him', 'ok',
      dame_test.run(ce, format($q$select public.dame_rows_update(%L, 'trk', 'bids', %L, '{"project":"E1"}')$q$, s, ids[32])));
    perform dame_test.expect('the preview is not counted', 'ok',
      dame_test.run(cm, format($q$select public.dame_rows_add(%L, 'trk', 'bids', '{"project":"pv"}', true)$q$, s)));

    -- ------------------------------------------------ 7. the watch: many deletions pause the tool
    n := 0;
    for k in 1..11 loop
      if dame_test.run(cap, format($q$select public.dame_rows_remove(%L, 'trk', 'bids', %L)$q$, s, ids[k])) = 'ok' then n := n + 1; end if;
    end loop;
    perform dame_test.expect('11 deletions go through (the 11th pauses the tool, and still goes through)', '11', n::text);
    perform dame_test.expect('the tool is paused by the site', 'paused by the site',
      (select case when paused_at is not null and paused_by is null then 'paused by the site' else 'no' end from core.tools where space = s and id = 'trk'));
    perform dame_test.expect('the audit says why and whose deletions', 'tool.paused/' || ap::text || '/true',
      (select action || '/' || target || '/' || (detail ->> 'by_site') from core.audit where space = s and action = 'tool.paused' order by id desc limit 1));
    perform dame_test.expect('the 12th deletion is refused', 'paused',
      dame_test.run(cap, format($q$select public.dame_rows_remove(%L, 'trk', 'bids', %L)$q$, s, ids[12])));
    perform dame_test.expect('a reader cannot list the records now', 'paused',
      dame_test.run(cr, format($q$select public.dame_rows_list(%L, 'trk', 'bids')$q$, s)));
    perform dame_test.expect('nor can the manager, live', 'paused',
      dame_test.run(cm, format($q$select public.dame_rows_list(%L, 'trk', 'bids')$q$, s)));
    perform dame_test.expect('nor IT, live', 'paused',
      dame_test.run(ci, format($q$select public.dame_rows_get(%L, 'trk', 'bids', %L)$q$, s, ids[20])));
    perform dame_test.expect('the tool does not open for a reader', 'paused',
      dame_test.run(cr, format('select public.dame_tool_open(%L, %L)', s, 'trk')));
    perform dame_test.expect('nor for its manager', 'paused',
      dame_test.run(cm, format('select public.dame_tool_open(%L, %L)', s, 'trk')));
    perform dame_test.expect('the person is told why in words', 'yes',
      case when dame_test.val(cr, format('select public.dame_tool_open(%L, %L)::text', s, 'trk')) like '%paused by the site%IT%' then 'yes' else 'no' end);
    perform dame_test.expect('the manager still tries the preview', 'ok',
      dame_test.run(cm, format($q$select public.dame_rows_list(%L, 'trk', 'bids', '{}', true)$q$, s)));
    perform dame_test.expect('the other tool of the space is not paused', 'no',
      (select case when paused_at is null then 'no' else 'PAUSED' end from core.tools where space = s and id = 'other'));
    perform dame_test.expect('Health shows the pause', 'true/true',
      dame_test.val(ca, format($q$select (t -> 'guard' ->> 'paused') || '/' || (t -> 'guard' ->> 'paused_by_site') from jsonb_array_elements(public.dame_health_space(%L) -> 'tools') t where t ->> 'id' = 'trk'$q$, s)));

    -- ------------------------------------------------ 8. putting deleted records back
    q := format('select public.dame_removed_list(%L, %L)', s, 'trk');
    perform dame_test.expect('a reader does not see who deleted', 'not_allowed', dame_test.run(cr, q));
    perform dame_test.expect('the approver himself does not either', 'not_allowed', dame_test.run(cap, q));
    perform dame_test.expect('an admin of another space does not', 'not_allowed', dame_test.run(co, q));
    perform dame_test.expect('the manager sees who deleted how many, nothing of the records', 'Zz App/11/by,count,first,last,name',
      dame_test.val(cm, q || $q$ -> 0 ->> 'name'$q$) || '/' || dame_test.val(cm, q || $q$ -> 0 ->> 'count'$q$) || '/'
        || dame_test.val(cm, format($q$select string_agg(k, ',' order by k) from jsonb_object_keys(public.dame_removed_list(%L, %L) -> 0) k$q$, s, 'trk')));
    q := format('select public.dame_removed_restore(%L, %L, %L)', s, 'trk', ap);
    perform dame_test.expect('a reader cannot put them back', 'not_allowed', dame_test.run(cr, q));
    perform dame_test.expect('the approver cannot put them back', 'not_allowed', dame_test.run(cap, q));
    perform dame_test.expect('signed out cannot', 'signed_out', dame_test.run(null, q));
    update core.space_quotas set rows_used = coalesce((select s.value::bigint from core.settings s where s.key = 'quota_rows'), 10000) - 5 where space = s;
    perform dame_test.expect('when they do not fit in the space, nothing comes back', 'quota_full', dame_test.run(cm, q));
    perform core.quota_recount(s);
    one := (select rows_used::text from core.space_quotas where space = s);
    perform dame_test.expect('the manager puts the 11 back (also while paused)', '11', dame_test.val(cm, q));
    perform dame_test.expect('each with its own id and owner', '11',
      (select count(*)::text from t_zz_test_guard__trk.bids b where b.id = any (ids[1:11]::uuid[]) and b.owner = m));
    perform dame_test.expect('the space counts them again', (one::bigint + 11)::text, (select rows_used::text from core.space_quotas where space = s));
    perform dame_test.expect('nothing is left to put back', 'bad_request', dame_test.run(cm, q));
    perform dame_test.expect('the audit says how many came back, whose', 'data.restored/11/' || ap::text,
      (select action || '/' || (detail ->> 'records') || '/' || target from core.audit where space = s order by id desc limit 1));
    perform dame_test.expect('preview deletions are not kept', '0',
      (select count(*)::text from core.removed_rows where space = s and row_id not in (select unnest(ids)::uuid)));

    -- ------------------------------------------------ 9. starting it again: IT only
    q := format('select public.dame_tool_unpause(%L, %L, %L)', s, 'trk', 'Looked at the deletions: a test, all records are back.');
    perform dame_test.expect('the manager cannot start it again', 'not_allowed', dame_test.run(cm, q));
    perform dame_test.expect('the space admin cannot', 'not_allowed', dame_test.run(ca, q));
    perform dame_test.expect('IT must say why', 'bad_request', dame_test.run(ci, format('select public.dame_tool_unpause(%L, %L, %L)', s, 'trk', 'fine')));
    perform dame_test.expect('IT starts it again', 'ok', dame_test.run(ci, q));
    perform dame_test.expect('starting a tool that runs is refused', 'bad_request', dame_test.run(ci, q));
    perform dame_test.expect('it opens again', 'ok', dame_test.run(cr, format('select public.dame_tool_open(%L, %L)', s, 'trk')));
    perform dame_test.expect('the audit says who and why', 'tool.unpaused/Looked at the deletions: a test, all records are back.',
      (select action || '/' || (detail ->> 'note') from core.audit where space = s order by id desc limit 1));
    q := format('select public.dame_tool_pause(%L, %L, %L)', s, 'trk', 'IT looks at what the check found.');
    perform dame_test.expect('a manager cannot pause by hand', 'not_allowed', dame_test.run(cm, q));
    perform dame_test.expect('IT must say why it pauses', 'bad_request', dame_test.run(ci, format('select public.dame_tool_pause(%L, %L, %L)', s, 'trk', 'x')));
    perform dame_test.expect('IT pauses by hand', 'ok', dame_test.run(ci, q));
    perform dame_test.expect('twice is refused', 'bad_request', dame_test.run(ci, q));
    perform dame_test.expect('people are told IT paused it, and why', 'yes',
      case when dame_test.val(cr, format('select public.dame_tool_open(%L, %L)::text', s, 'trk')) like '%paused by IT: IT looks at what the check found.%' then 'yes' else 'no' end);
    perform dame_test.expect('a paused tool may still be rolled back by its manager', 'ok',
      dame_test.run(cm, format('select public.dame_version_make_live(%L, %L, %s)', s, 'trk',
        (select max(version) from core.tool_versions where space = s and tool = 'trk' and state = 'ready' and core.version_check_state(space, tool, version) in ('pass', 'cleared')))));
    perform dame_test.run(ci, format('select public.dame_tool_unpause(%L, %L, %L)', s, 'trk', 'Paused by hand for the test only.'));

    -- ------------------------------------------------ 10. overwriting other people's records counts as harm
    perform dame_test.run(ci, 'select public.dame_guard_settings_set(300, 10)');
    -- The editor overwrote one record of the manager in part 6 already: ten more make eleven.
    n := 0;
    for k in 20..29 loop
      if dame_test.run(ce, format($q$select public.dame_rows_update(%L, 'trk', 'bids', %L, '{"project":"over%s"}')$q$, s, ids[k], k)) = 'ok' then n := n + 1; end if;
    end loop;
    perform dame_test.expect('10 more overwrites of the manager''s records by an editor go through', '10', n::text);
    perform dame_test.expect('and the 11th paused the tool', 'paused',
      dame_test.run(ce, format($q$select public.dame_rows_update(%L, 'trk', 'bids', %L, '{"project":"more"}')$q$, s, ids[31])));
    perform dame_test.run(ci, format('select public.dame_tool_unpause(%L, %L, %L)', s, 'trk', 'Overwrites were part of the test.'));

    -- ------------------------------------------------ 11. the shell's report: written down, never acted on
    q := format('select public.dame_tool_signal(%L, %L, %L, %L)', s, 'trk', 'cut', 'asked too fast 100 times in a minute');
    perform dame_test.expect('signed out cannot report', 'signed_out', dame_test.run(null, q));
    perform dame_test.expect('a person without the tool cannot', 'not_allowed', dame_test.run(cx, q));
    perform dame_test.expect('an unknown kind is refused', 'bad_request',
      dame_test.run(cr, format('select public.dame_tool_signal(%L, %L, %L, %L)', s, 'trk', 'pause', 'x')));
    n := 0;
    for k in 1..12 loop
      if dame_test.val(cr, q) = 'true' then n := n + 1; end if;
    end loop;
    perform dame_test.expect('a reader reports; at most 10 an hour are written', '10', n::text);
    perform dame_test.expect('reports pause nothing', 'no',
      (select case when paused_at is null then 'no' else 'PAUSED' end from core.tools where space = s and id = 'trk'));
    perform dame_test.expect('the report is plain text, cut short', 'yes',
      (select case when detail ->> 'why' = 'asked too fast 100 times in a minute' then 'yes' else 'no' end from core.audit where space = s and action = 'tool.cut' limit 1));
    perform dame_test.expect('Health counts the reports', '10',
      dame_test.val(ca, format($q$select t -> 'guard' ->> 'cuts_7d' from jsonb_array_elements(public.dame_health_space(%L) -> 'tools') t where t ->> 'id' = 'trk'$q$, s)));

    -- ------------------------------------------------ 12. deleting the tool takes everything of the guard with it
    perform dame_test.expect('the admin deletes the tool', 'ok', dame_test.run(ca, format('select public.dame_tool_delete(%L, %L, %L)', s, 'trk', 'trk')));
    perform dame_test.expect('its checks, counts and kept records are gone', '0/0/0',
      (select count(*) from core.version_checks where space = s and tool = 'trk') || '/' ||
      (select count(*) from core.guard_counts where space = s and tool = 'trk') || '/' ||
      (select count(*) from core.removed_rows where space = s and tool = 'trk'));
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
