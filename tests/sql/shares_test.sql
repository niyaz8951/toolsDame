-- tests/sql/shares_test.sql - allowed and refused cases for a tool shown in a second
-- space (dame_tool_share_set, dame_tool_share_end, core.share_rank; db/03 and db/05),
-- and for a share for picked people with its keepers (dame_share_keeper_set,
-- dame_share_get, dame_share_person_set).
-- Serves: "Rules of work": every function has an allowed test and refused tests.
-- Must not change: the test leaves nothing behind. Everything it creates is
-- undone before the result is shown.
--
-- How to run: on a database built from db/, paste the whole file into the SQL editor and press Run.
-- First row is the summary; any row with pass = false is a failure.

drop table if exists dame_test_result;

do $test$
declare
  v_results jsonb := '[]'::jsonb;
  v_error   text;
  a   uuid := '00000000-0000-4000-8000-0000000000a9';  -- IT admin
  ad1 uuid := '00000000-0000-4000-8000-0000000000b9';  -- admin of space one (the tool's own space)
  m1  uuid := '00000000-0000-4000-8000-0000000000c9';  -- member of space one, contribute on the tool
  mg1 uuid := '00000000-0000-4000-8000-0000000000d9';  -- manager of the tool only
  ad2 uuid := '00000000-0000-4000-8000-0000000000e9';  -- admin of space two (the tool is shared with it)
  m2  uuid := '00000000-0000-4000-8000-0000000000f9';  -- member of space two
  ad3 uuid := '00000000-0000-4000-8000-0000000001a9';  -- admin of space three (not shared with)
  m3  uuid := '00000000-0000-4000-8000-0000000001b9';  -- member of space three
  k2  uuid := '00000000-0000-4000-8000-0000000001e9';  -- second member of space two (picked later)
  pen uuid := '00000000-0000-4000-8000-0000000001c9';  -- pending, listed as member of space two
  off uuid := '00000000-0000-4000-8000-0000000001d9';  -- switched off, listed as member of space two
  ca jsonb; c1 jsonb; cm1 jsonb; cg1 jsonb; c2 jsonb; cm2 jsonb; c3 jsonb; cm3 jsonb; cp jsonb; cf jsonb; ck2 jsonb;
  id1 text; id2 text;
  g  integer;
begin
  begin
    create schema dame_test;
    create table dame_test.results (n serial, test text, expected text, got text);

    create function dame_test.claims(p_uid uuid, p_n integer) returns jsonb
    language sql as $f$
      select jsonb_build_object('sub', p_uid, 'role', 'authenticated', 'email', 'x@test.dame',
               'session_id', ('29999999-0000-4000-8000-' || lpad(p_n::text, 12, '0'))::uuid);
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

    insert into core.profiles (id, email, name, status, is_it) values
      (a, 'a9@test.dame', 'Zz Ada IT', 'active', true), (ad1, 'b9@test.dame', 'Zz Admin One', 'active', false),
      (m1, 'c9@test.dame', 'Zz Member One', 'active', false), (mg1, 'd9@test.dame', 'Zz Manager One', 'active', false),
      (ad2, 'e9@test.dame', 'Zz Admin Two', 'active', false), (m2, 'f9@test.dame', 'Zz Member Two', 'active', false),
      (ad3, 'g9@test.dame', 'Zz Admin Three', 'active', false), (m3, 'h9@test.dame', 'Zz Member Three', 'active', false),
      (k2, 'k9@test.dame', 'Zz Kept Two', 'active', false), (pen, 'i9@test.dame', 'Zz Pending', 'pending', false), (off, 'j9@test.dame', 'Zz Off', 'disabled', false);
    insert into core.spaces (id, name, created_by) values ('zz-one', 'Zz One', a), ('zz-two', 'Zz Two', a), ('zz-three', 'Zz Three', a);
    insert into core.space_admins (space, user_id, added_by) values ('zz-one', ad1, a), ('zz-two', ad2, a), ('zz-three', ad3, a);
    insert into core.space_members (space, user_id, added_by) values
      ('zz-one', m1, a), ('zz-two', m2, a), ('zz-three', m3, a), ('zz-two', pen, a), ('zz-two', off, a), ('zz-two', k2, a);
    ca := dame_test.claims(a, 1); c1 := dame_test.claims(ad1, 2); cm1 := dame_test.claims(m1, 3); cg1 := dame_test.claims(mg1, 4);
    c2 := dame_test.claims(ad2, 5); cm2 := dame_test.claims(m2, 6); c3 := dame_test.claims(ad3, 7); cm3 := dame_test.claims(m3, 8);
    cp := dame_test.claims(pen, 9); cf := dame_test.claims(off, 10); ck2 := dame_test.claims(k2, 11);

    -- ------------------- 1. the tool, its tables and a few rows, made through the site's own functions
    perform dame_test.expect('the admin of space one makes a tool', 'ok', dame_test.run(c1, $q$select public.dame_tool_create('zz-one', 'plan', 'Planner', '', '', '', false, 'read')$q$));
    perform dame_test.expect('and a second tool that stays unshared', 'ok', dame_test.run(c1, $q$select public.dame_tool_create('zz-one', 'own', 'Own', '', '', '', false, 'read')$q$));
    perform dame_test.expect('space two has a tool of its own', 'ok', dame_test.run(c2, $q$select public.dame_tool_create('zz-two', 'two-tool', 'Two tool', '', '', '', false, 'read')$q$));
    perform dame_test.expect('a manager is named', 'ok', dame_test.run(c1, format('select public.dame_tool_manager_add(%L, %L, %L)', 'zz-one', 'plan', mg1)));
    perform dame_test.expect('a member of space one gets contribute', 'ok', dame_test.run(c1, format('select public.dame_tool_access_set(%L, %L, %L, %L)', 'zz-one', 'plan', m1, 'contribute')));
    perform dame_test.expect('a shared table', 'ok', dame_test.run(c1, $q$select public.dame_table_create('zz-one', 'plan', 'tasks', 'team', '[{"name":"task","type":"text"}]')$q$));
    perform dame_test.expect('a private table', 'ok', dame_test.run(c1, $q$select public.dame_table_create('zz-one', 'plan', 'notes', 'private', '[{"name":"note","type":"text"}]')$q$));
    perform dame_test.expect('a reference table', 'ok', dame_test.run(c1, $q$select public.dame_table_create('zz-one', 'plan', 'prices', 'reference', '[{"name":"item","type":"text"}]')$q$));
    id1 := dame_test.val(cm1, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"From space one"}') ->> 'id'$q$);
    perform dame_test.expect('a member of space one adds a row', 'ok', case when id1 ~ '^[0-9a-f-]{36}$' then 'ok' else id1 end);
    perform dame_test.expect('and a private note', 'ok', dame_test.run(cm1, $q$select public.dame_rows_add('zz-one', 'plan', 'notes', '{"note":"mine"}')$q$));

    -- ------------------- 2. before sharing: the other spaces have nothing
    perform dame_test.expect('before: a member of space two cannot open the tool', 'not_allowed', dame_test.run(cm2, $q$select public.dame_tool_open('zz-one', 'plan')$q$));
    perform dame_test.expect('before: nor read its rows', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('before: nor does the admin of space two', 'not_allowed', dame_test.run(c2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('before: space two shows no shared tile', '0', dame_test.val(cm2, $q$select jsonb_array_length(public.dame_space_get('zz-two') -> 'shared')$q$));

    -- ------------------- 3. who may share, and what a share may be
    perform dame_test.expect('signed out: refused', 'signed_out', dame_test.run(null, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read')$q$));
    perform dame_test.expect('pending: refused', 'pending', dame_test.run(cp, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read')$q$));
    perform dame_test.expect('switched off: refused', 'disabled', dame_test.run(cf, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read')$q$));
    perform dame_test.expect('a member of the tool''s space: refused', 'not_allowed', dame_test.run(cm1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read')$q$));
    perform dame_test.expect('a manager of another tool cannot share this one: refused', 'not_allowed', dame_test.run(cg1, $q$select public.dame_tool_share_set('zz-one', 'own', 'zz-two', 'read')$q$));
    perform dame_test.expect('the admin of the other space cannot pull a tool in: refused', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read')$q$));
    perform dame_test.expect('the admin of a third space: refused', 'not_allowed', dame_test.run(c3, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-three', 'contribute')$q$));
    perform dame_test.expect('a level above contribute: refused', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'edit')$q$));
    perform dame_test.expect('approve: refused', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'approve')$q$));
    perform dame_test.expect('no level: refused', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', null)$q$));
    perform dame_test.expect('with its own space: refused', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-one', 'read')$q$));
    perform dame_test.expect('with a space that does not exist: refused', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-none', 'read')$q$));
    perform dame_test.expect('a name made to break the SQL: refused', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'x''; drop table core.audit; --', 'read')$q$));
    perform dame_test.expect('a tool that does not exist: refused', 'not_allowed', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'nothing', 'zz-two', 'read')$q$));
    perform dame_test.expect('nothing was shared by the refused tries', '0', (select count(*)::text from core.tool_shares));
    perform dame_test.expect('the admin of the tool''s space shares it, read', 'ok', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read')$q$));
    perform dame_test.expect('sharing it again the same way changes nothing', '1', dame_test.val(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read'); select count(*) from public.dame_audit_scope_list('zz-one', 'plan') x, jsonb_array_elements(x) e where e ->> 'action' = 'tool.shared'$q$));
    perform dame_test.expect('the audit of the tool''s space says so', 'Zz Two|none|read', (select (detail ->> 'with') || '|' || (detail ->> 'from') || '|' || (detail ->> 'to') from core.audit where action = 'tool.shared' and space = 'zz-one' and tool = 'plan' order by id desc limit 1));
    perform dame_test.expect('and the audit of the other space', 'zz-one/plan', (select target from core.audit where action = 'tool.shared_in' and space = 'zz-two' order by id desc limit 1));

    -- ------------------- 4. read: what the other space sees and cannot do
    perform dame_test.expect('space two shows the tile to its member', 'Planner|zz-one|Zz One|read', dame_test.val(cm2, $q$select (x ->> 'name') || '|' || (x ->> 'space') || '|' || (x ->> 'space_name') || '|' || (x ->> 'level') from jsonb_array_elements(public.dame_space_get('zz-two') -> 'shared') x$q$));
    perform dame_test.expect('its own tools are listed apart', 'two-tool', dame_test.val(c2, $q$select string_agg(x ->> 'id', ',') from jsonb_array_elements(public.dame_space_get('zz-two') -> 'tools') x$q$));
    perform dame_test.expect('a member of space two reads the same rows', 'From space one', dame_test.val(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks') -> 0 ->> 'task'$q$));
    perform dame_test.expect('so does the admin of space two', 'From space one', dame_test.val(c2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks') -> 0 ->> 'task'$q$));
    perform dame_test.expect('read does not add a row', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"x"}')$q$));
    perform dame_test.expect('read does not change a row', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_rows_update('zz-one', 'plan', 'tasks', %L, '{"task":"x"}')$q$, id1)));
    perform dame_test.expect('read does not delete a row', 'not_allowed', dame_test.run(c2, format($q$select public.dame_rows_remove('zz-one', 'plan', 'tasks', %L)$q$, id1)));
    perform dame_test.expect('private rows of others stay private', '0', dame_test.val(cm2, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'notes'))$q$));
    perform dame_test.expect('the unshared tool of space one stays closed', 'not_allowed', dame_test.run(cm2, $q$select public.dame_tool_open('zz-one', 'own')$q$));
    perform dame_test.expect('a third space gets nothing', 'not_allowed', dame_test.run(cm3, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('nor its admin', 'not_allowed', dame_test.run(c3, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('a third space shows no tile', '0', dame_test.val(cm3, $q$select jsonb_array_length(public.dame_space_get('zz-three') -> 'shared')$q$));
    perform dame_test.expect('pending in space two: refused', 'pending', dame_test.run(cp, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('switched off in space two: refused', 'disabled', dame_test.run(cf, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('a member of space two does not get space two''s shared tile through space one', 'not_allowed', dame_test.run(cm3, $q$select public.dame_space_get('zz-two')$q$));
    perform dame_test.expect('he can pin the shared tool', 'ok', dame_test.run(cm2, $q$select public.dame_shortcut_set('zz-one', 'plan', true)$q$));

    -- ------------------- 5. the other space never manages the tool
    perform dame_test.expect('the other admin cannot open its admin page', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_admin_get('zz-one', 'plan')$q$));
    perform dame_test.expect('nor make a table', 'not_allowed', dame_test.run(c2, $q$select public.dame_table_create('zz-one', 'plan', 'extra', 'team', '[{"name":"x","type":"text"}]')$q$));
    perform dame_test.expect('nor start an upload', 'not_allowed', dame_test.run(c2, $q$select public.dame_version_begin('zz-one', 'plan', '[{"name":"index.html","size":10,"sha256":"aa"}]', '')$q$));
    perform dame_test.expect('nor open the preview', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_open('zz-one', 'plan', true)$q$));
    perform dame_test.expect('nor give access to others', 'not_allowed', dame_test.run(c2, format('select public.dame_tool_access_set(%L, %L, %L, %L)', 'zz-one', 'plan', m3, 'read')));
    perform dame_test.expect('nor switch it off', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_set_active('zz-one', 'plan', false)$q$));
    perform dame_test.expect('nor delete it', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_delete('zz-one', 'plan', 'plan')$q$));
    perform dame_test.expect('nor raise the share himself', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'contribute')$q$));
    perform dame_test.expect('nor share it on to a third space', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-three', 'read')$q$));
    perform dame_test.expect('the admin page of space one is closed to him', 'not_allowed', dame_test.run(c2, $q$select public.dame_space_admin_get('zz-one')$q$));

    -- ------------------- 6. contribute: one database, two spaces
    perform dame_test.expect('the admin raises the share to contribute', 'ok', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'contribute')$q$));
    perform dame_test.expect('still one share', '1', (select count(*)::text from core.tool_shares));
    id2 := dame_test.val(cm2, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"From space two"}') ->> 'id'$q$);
    perform dame_test.expect('a member of space two adds a row', 'ok', case when id2 ~ '^[0-9a-f-]{36}$' then 'ok' else id2 end);
    perform dame_test.expect('space one sees both rows', '2', dame_test.val(cm1, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('space two sees both rows', '2', dame_test.val(cm2, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('he changes his own row', 'ok', dame_test.run(cm2, format($q$select public.dame_rows_update('zz-one', 'plan', 'tasks', %L, '{"task":"From two, changed"}')$q$, id2)));
    perform dame_test.expect('not the row of space one', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_rows_update('zz-one', 'plan', 'tasks', %L, '{"task":"x"}')$q$, id1)));
    perform dame_test.expect('contribute does not delete', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_rows_remove('zz-one', 'plan', 'tasks', %L)$q$, id2)));
    perform dame_test.expect('the reference table stays with the managers', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_add('zz-one', 'plan', 'prices', '{"item":"x"}')$q$));
    perform dame_test.expect('his private note is his own', '1', dame_test.val(cm2, $q$select public.dame_rows_add('zz-one', 'plan', 'notes', '{"note":"two"}'); select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'notes'))$q$));
    perform dame_test.expect('the rows count in the tool''s own space', '4|0', (select (select rows_used from core.space_quotas where space = 'zz-one')::text || '|' || coalesce((select rows_used from core.space_quotas where space = 'zz-two'), 0)::text));

    -- ------------------- 7. what the admins see
    perform dame_test.expect('the admin of space one sees the share on the tool', 'zz-two|Zz Two|contribute', dame_test.val(c1, $q$select (h ->> 'space') || '|' || (h ->> 'name') || '|' || (h ->> 'level') from jsonb_array_elements(public.dame_space_admin_get('zz-one') -> 'tools') t, jsonb_array_elements(t -> 'shares') h$q$));
    perform dame_test.expect('the tool''s manager sees who else has it', 'Zz Two', dame_test.val(cg1, $q$select public.dame_tool_admin_get('zz-one', 'plan') -> 'shares' -> 0 ->> 'name'$q$));
    perform dame_test.expect('the admin of space two sees what is shown in his space', 'Planner|Zz One|contribute', dame_test.val(c2, $q$select (x ->> 'name') || '|' || (x ->> 'space_name') || '|' || (x ->> 'level') from jsonb_array_elements(public.dame_space_admin_get('zz-two') -> 'shared_in') x$q$));
    perform dame_test.expect('the other spaces to pick from leave his own out', 'zz-three,zz-two', dame_test.val(c1, $q$select string_agg(x ->> 'id', ',' order by x ->> 'id') from jsonb_array_elements(public.dame_space_admin_get('zz-one') -> 'spaces') x where x ->> 'id' like 'zz-%'$q$));
    perform dame_test.expect('IT sees the tile in space two', '1', dame_test.val(ca, $q$select jsonb_array_length(public.dame_space_get('zz-two') -> 'shared')$q$));
    perform dame_test.expect('IT can share any tool', 'ok', dame_test.run(ca, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-three', 'read')$q$));
    perform dame_test.expect('now the third space reads', '2', dame_test.val(cm3, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('the account card of a member of space two names the tool', 'Planner', dame_test.val(cm2, $q$select string_agg(t ->> 'name', ',') from jsonb_array_elements(public.dame_account_get() -> 'tools') t$q$));

    -- ------------------- 8. a space or a tool switched off
    update core.spaces set active = false where id = 'zz-two';
    perform dame_test.expect('space two switched off: its member loses the tool', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('and its admin too', 'not_allowed', dame_test.run(c2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('space one works on', '2', dame_test.val(cm1, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('a tool is not shared with a space that is off', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'own', 'zz-two', 'read')$q$));
    update core.spaces set active = true where id = 'zz-two';
    update core.tools set active = false where space = 'zz-one' and id = 'plan';
    perform dame_test.expect('the tool switched off: the other space loses it', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('and its tile is gone', '0', dame_test.val(cm2, $q$select jsonb_array_length(public.dame_space_get('zz-two') -> 'shared')$q$));
    update core.tools set active = true where space = 'zz-one' and id = 'plan';
    update core.spaces set active = false where id = 'zz-one';
    perform dame_test.expect('the tool''s own space switched off: the other space loses it', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    update core.spaces set active = true where id = 'zz-one';
    delete from core.space_members where space = 'zz-two' and user_id = m2;
    perform dame_test.expect('a person who leaves space two loses the tool at once', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('and his shortcut shows nothing', '0', dame_test.val(cm2, 'select jsonb_array_length(public.dame_shortcuts_list())'));
    insert into core.space_members (space, user_id, added_by) values ('zz-two', m2, a);

    -- ------------------- 9. ending a share
    perform dame_test.expect('signed out cannot end a share', 'signed_out', dame_test.run(null, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('pending cannot end a share', 'pending', dame_test.run(cp, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('a member of space two cannot end it', 'not_allowed', dame_test.run(cm2, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('a member of space one cannot end it', 'not_allowed', dame_test.run(cm1, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('the admin of space two cannot end a share with space three', 'not_allowed', dame_test.run(c2, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-three')$q$));
    perform dame_test.expect('the admin of a third space cannot end the share with space two', 'not_allowed', dame_test.run(c3, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('a share that is not there', 'bad_request', dame_test.run(c1, $q$select public.dame_tool_share_end('zz-one', 'own', 'zz-two')$q$));
    perform dame_test.expect('the admin of space three takes the tile out of his space', 'ok', dame_test.run(c3, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-three')$q$));
    perform dame_test.expect('his people lose the tool', 'not_allowed', dame_test.run(cm3, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('the admin of space one ends the share with space two', 'ok', dame_test.run(c1, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('space two loses the tool', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('the rows space two added stay', '2', dame_test.val(cm1, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('both ends are in the audit', '2|2', (select (select count(*) from core.audit where action = 'tool.share_ended' and space = 'zz-one')::text || '|' || (select count(*) from core.audit where action = 'tool.share_ended_in' and space in ('zz-two', 'zz-three'))::text));

    -- ------------------- 9b. a share for picked people only, and its keepers
    perform dame_test.expect('the tool''s manager shares it himself: picked people only, at most contribute', 'ok', dame_test.run(cg1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'contribute', 'picked')$q$));
    perform dame_test.expect('an unknown kind of share: refused', 'bad_request', dame_test.run(cg1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'contribute', 'some')$q$));
    perform dame_test.expect('the share is kept as picked', 'contribute|picked', (select level || '|' || mode from core.tool_shares where tool = 'plan' and with_space = 'zz-two'));
    perform dame_test.expect('nobody picked yet: a member of space two has nothing', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('and sees no tile', '0', dame_test.val(cm2, $q$select jsonb_array_length(public.dame_space_get('zz-two') -> 'shared')$q$));
    perform dame_test.expect('the admin of space two has the tool and is keeper', 'contribute|picked|true', dame_test.val(c2, $q$select (x ->> 'level') || '|' || (x ->> 'share_mode') || '|' || (x ->> 'keeper') from jsonb_array_elements(public.dame_space_get('zz-two') -> 'shared') x$q$));
    perform dame_test.expect('signed out cannot name a keeper', 'signed_out', dame_test.run(null, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('pending cannot name a keeper', 'pending', dame_test.run(cp, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('switched off cannot name a keeper', 'disabled', dame_test.run(cf, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('a member of the tool''s space cannot name a keeper', 'not_allowed', dame_test.run(cm1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('the admin of the other space cannot name a keeper', 'not_allowed', dame_test.run(c2, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('the admin of a third space cannot name a keeper', 'not_allowed', dame_test.run(c3, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('a member of the other space cannot name a keeper', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('a keeper must belong to that space', 'bad_request', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m3)));
    perform dame_test.expect('a pending person cannot be keeper', 'bad_request', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, pen)));
    perform dame_test.expect('a keeper for a share that is not there', 'bad_request', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-three', %L, true)$q$, m3)));
    perform dame_test.expect('nobody was named by the refused tries', '0', (select count(*)::text from core.share_keepers));
    perform dame_test.expect('the tool''s manager names a member of space two as keeper', 'ok', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('naming him again changes nothing', 'ok', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('one keeper, one line in each audit', '1|1|1', (select (select count(*) from core.share_keepers)::text || '|' || (select count(*) from core.audit where action = 'tool.keeper_added' and space = 'zz-one' and tool = 'plan')::text || '|' || (select count(*) from core.audit where action = 'tool.keeper_added_in' and space = 'zz-two')::text));
    perform dame_test.expect('the tool''s side sees the keeper by name', 'Zz Member Two|0', dame_test.val(cg1, $q$select (x -> 'keepers' -> 0 ->> 'name') || '|' || (x ->> 'picked') from jsonb_array_elements(public.dame_tool_admin_get('zz-one', 'plan') -> 'shares') x$q$));
    perform dame_test.expect('the keeper sees the tile and is keeper', 'contribute|true', dame_test.val(cm2, $q$select (x ->> 'level') || '|' || (x ->> 'keeper') from jsonb_array_elements(public.dame_space_get('zz-two') -> 'shared') x$q$));
    perform dame_test.expect('the keeper adds a record (the level of the share)', 'ok', dame_test.run(cm2, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"From the keeper"}')$q$));
    perform dame_test.expect('the keeper cannot open the tool''s admin page', 'not_allowed', dame_test.run(cm2, $q$select public.dame_tool_admin_get('zz-one', 'plan')$q$));
    perform dame_test.expect('nor see or export all records', 'not_allowed', dame_test.run(cm2, $q$select public.dame_data_rows('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('nor give access on the tool itself', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_tool_access_set('zz-one', 'plan', %L, 'approve')$q$, k2)));
    perform dame_test.expect('nor change the share', 'not_allowed', dame_test.run(cm2, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'contribute', 'all')$q$));
    perform dame_test.expect('nor name another keeper', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, k2)));
    perform dame_test.expect('nor change a field of the tool', 'not_allowed', dame_test.run(cm2, $q$select public.dame_table_fields_set('zz-one', 'plan', 'tasks', '[{"name":"task","label":"X"}]')$q$));
    perform dame_test.expect('nor delete the tool', 'not_allowed', dame_test.run(cm2, $q$select public.dame_tool_delete('zz-one', 'plan', 'plan')$q$));
    perform dame_test.expect('signed out cannot open the who-has-it window', 'signed_out', dame_test.run(null, $q$select public.dame_share_get('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('pending cannot open the who-has-it window', 'pending', dame_test.run(cp, $q$select public.dame_share_get('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('switched off cannot open the who-has-it window', 'disabled', dame_test.run(cf, $q$select public.dame_share_get('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('a member who is not keeper cannot open the who-has-it window', 'not_allowed', dame_test.run(ck2, $q$select public.dame_share_get('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('a member of the tool''s space cannot open the who-has-it window', 'not_allowed', dame_test.run(cm1, $q$select public.dame_share_get('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('the admin of a third space cannot open the who-has-it window', 'not_allowed', dame_test.run(c3, $q$select public.dame_share_get('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('the keeper opens it: the level, and his own space''s people to pick from', 'contribute|picked|true|yes', dame_test.val(cm2, $q$select (j ->> 'level') || '|' || (j ->> 'mode') || '|' || (j ->> 'keeper') || '|' || case when exists (select 1 from jsonb_array_elements(j -> 'members') e where e ->> 'name' = 'Zz Kept Two') then 'yes' else 'no' end from public.dame_share_get('zz-one', 'plan', 'zz-two') j$q$));
    perform dame_test.expect('pending and switched-off people are not offered', '0', dame_test.val(cm2, $q$select count(*) from jsonb_array_elements(public.dame_share_get('zz-one', 'plan', 'zz-two') -> 'members') e where e ->> 'name' in ('Zz Pending', 'Zz Off')$q$));
    perform dame_test.expect('the tool''s manager opens it but gets no list of the other space''s people', 'false|0', dame_test.val(cg1, $q$select (j ->> 'keeper') || '|' || jsonb_array_length(j -> 'members') from public.dame_share_get('zz-one', 'plan', 'zz-two') j$q$));
    perform dame_test.expect('a share that is not there', 'not_allowed', dame_test.run(cm2, $q$select public.dame_share_get('zz-one', 'plan', 'zz-three')$q$));
    perform dame_test.expect('signed out cannot pick a person', 'signed_out', dame_test.run(null, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('pending cannot pick a person', 'pending', dame_test.run(cp, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('switched off cannot pick a person', 'disabled', dame_test.run(cf, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('a member who is not keeper cannot pick a person', 'not_allowed', dame_test.run(ck2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('a member of the tool''s space cannot pick a person', 'not_allowed', dame_test.run(cm1, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('the admin of a third space cannot pick a person', 'not_allowed', dame_test.run(c3, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('a level above contribute: refused', 'bad_request', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'edit')$q$, k2)));
    perform dame_test.expect('a person of another space: refused', 'bad_request', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, m3)));
    perform dame_test.expect('a pending person: refused', 'bad_request', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, pen)));
    perform dame_test.expect('nobody was picked by the refused tries', '0', (select count(*)::text from core.share_people));
    perform dame_test.expect('before he is picked he has nothing', 'not_allowed', dame_test.run(ck2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('the keeper picks a member of his space, read', 'ok', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('the picked person reads the records', '3', dame_test.val(ck2, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('and sees the tile, not as keeper', 'read|false', dame_test.val(ck2, $q$select (x ->> 'level') || '|' || (x ->> 'keeper') from jsonb_array_elements(public.dame_space_get('zz-two') -> 'shared') x$q$));
    perform dame_test.expect('read does not add', 'not_allowed', dame_test.run(ck2, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"x"}')$q$));
    perform dame_test.expect('the keeper raises him to contribute', 'ok', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'contribute')$q$, k2)));
    perform dame_test.expect('now he adds a record', 'ok', dame_test.run(ck2, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"From a picked person"}')$q$));
    perform dame_test.expect('each change is one line in each audit', '2|2', (select (select count(*) from core.audit where action = 'tool.share_person_set' and space = 'zz-one' and tool = 'plan')::text || '|' || (select count(*) from core.audit where action = 'tool.share_person_set_in' and space = 'zz-two')::text));
    perform dame_test.expect('the tool''s manager lowers the share to read', 'ok', dame_test.run(cg1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read')$q$));
    perform dame_test.expect('it stays a share for picked people', 'read|picked', (select level || '|' || mode from core.tool_shares where tool = 'plan' and with_space = 'zz-two'));
    perform dame_test.expect('the picked person can no longer add', 'not_allowed', dame_test.run(ck2, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"x"}')$q$));
    perform dame_test.expect('but still reads', '4', dame_test.val(ck2, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('nor can the keeper add', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_add('zz-one', 'plan', 'tasks', '{"task":"x"}')$q$));
    perform dame_test.expect('the keeper cannot give more than the share allows', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'contribute')$q$, m2)));
    perform dame_test.expect('the admin of space two picks too', 'ok', dame_test.run(c2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, m2)));
    perform dame_test.expect('and IT', 'ok', dame_test.run(ca, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, null)$q$, m2)));
    perform dame_test.expect('the tool''s manager can take a picked person out', 'ok', dame_test.run(cg1, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, null)$q$, k2)));
    perform dame_test.expect('he has nothing again', 'not_allowed', dame_test.run(ck2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('the keeper picks him again', 'ok', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('the same tool, picked people only, with space three', 'ok', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-three', 'read', 'picked')$q$));
    perform dame_test.expect('a keeper of space two cannot pick for space three', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-three', %L, 'read')$q$, m3)));
    perform dame_test.expect('nor put his own people into space three''s share', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-three', %L, 'read')$q$, k2)));
    perform dame_test.expect('the admin of space three cannot pick a person of space two', 'bad_request', dame_test.run(c3, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-three', %L, 'read')$q$, k2)));
    perform dame_test.expect('he picks his own member', 'ok', dame_test.run(c3, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-three', %L, 'read')$q$, m3)));
    perform dame_test.expect('who reads the records', 'ok', dame_test.run(cm3, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('the admin of space two takes the picked person out of the space', 'ok', dame_test.run(c2, format($q$select public.dame_space_member_remove('zz-two', %L)$q$, k2)));
    perform dame_test.expect('his pick went with him', '0', (select count(*)::text from core.share_people where user_id = '00000000-0000-4000-8000-0000000001e9'));
    perform dame_test.expect('and he has nothing', 'not_allowed', dame_test.run(ck2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('the keeper is taken out of the space', 'ok', dame_test.run(c2, format($q$select public.dame_space_member_remove('zz-two', %L)$q$, m2)));
    perform dame_test.expect('he is no keeper any more', '0', (select count(*)::text from core.share_keepers where with_space = 'zz-two'));
    perform dame_test.expect('and cannot open the window', 'not_allowed', dame_test.run(cm2, $q$select public.dame_share_get('zz-one', 'plan', 'zz-two')$q$));
    insert into core.space_members (space, user_id, added_by) values ('zz-two', m2, a), ('zz-two', k2, a);
    perform dame_test.expect('back in the space, he does not get the tool back by himself', 'not_allowed', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('keeper and pick again', 'ok', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('(the pick)', 'ok', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('the manager takes the keeper away', 'ok', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, false)$q$, m2)));
    perform dame_test.expect('who can then no longer pick', 'not_allowed', dame_test.run(cm2, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, null)$q$, k2)));
    perform dame_test.expect('(keeper again)', 'ok', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('the manager opens the share to everyone in space two', 'ok', dame_test.run(cg1, $q$select public.dame_tool_share_set('zz-one', 'plan', 'zz-two', 'read', 'all')$q$));
    perform dame_test.expect('keepers and picks of that share are cleared, those of space three stay', '0|0|1', (select (select count(*) from core.share_keepers where with_space = 'zz-two')::text || '|' || (select count(*) from core.share_people where with_space = 'zz-two')::text || '|' || (select count(*) from core.share_people where with_space = 'zz-three')::text));
    perform dame_test.expect('every member of space two reads', 'ok', dame_test.run(cm2, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('a share for everyone has no keepers', 'bad_request', dame_test.run(cg1, format($q$select public.dame_share_keeper_set('zz-one', 'plan', 'zz-two', %L, true)$q$, m2)));
    perform dame_test.expect('and nobody to pick', 'bad_request', dame_test.run(cg1, format($q$select public.dame_share_person_set('zz-one', 'plan', 'zz-two', %L, 'read')$q$, k2)));
    perform dame_test.expect('the tool''s manager ends the share with space two', 'ok', dame_test.run(cg1, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-two')$q$));
    perform dame_test.expect('the admin of space three takes the tile out', 'ok', dame_test.run(c3, $q$select public.dame_tool_share_end('zz-one', 'plan', 'zz-three')$q$));
    perform dame_test.expect('the picks went with the share', '0|0', (select (select count(*) from core.share_people)::text || '|' || (select count(*) from core.share_keepers)::text));
    perform dame_test.expect('the picked person of space three has nothing', 'not_allowed', dame_test.run(cm3, $q$select public.dame_rows_list('zz-one', 'plan', 'tasks')$q$));
    perform dame_test.expect('no record was deleted', '4', dame_test.val(cm1, $q$select jsonb_array_length(public.dame_rows_list('zz-one', 'plan', 'tasks'))$q$));
    perform dame_test.expect('the site cannot reach the picked people', 'denied', dame_test.run(c1, 'select count(*) from core.share_people'));
    perform dame_test.expect('nor the keepers', 'denied', dame_test.run(c1, 'select count(*) from core.share_keepers'));

    -- ------------------- 10. limits and clean-up
    insert into core.spaces (id, name, created_by) select 'zz-s' || x.n, 'Zz S' || x.n, a from generate_series(1, 21) x (n);
    for g in 1..20 loop
      perform dame_test.run(c1, format('select public.dame_tool_share_set(%L, %L, %L, %L)', 'zz-one', 'own', 'zz-s' || g, 'read'));
    end loop;
    perform dame_test.expect('twenty shares of one tool are kept', '20', (select count(*)::text from core.tool_shares where tool = 'own'));
    perform dame_test.expect('the twenty-first is refused', 'quota_full', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'own', 'zz-s21', 'read')$q$));
    perform dame_test.expect('changing the level of one of the twenty is allowed', 'ok', dame_test.run(c1, $q$select public.dame_tool_share_set('zz-one', 'own', 'zz-s5', 'contribute')$q$));
    perform dame_test.expect('IT deletes a space a tool is shared with', 'ok', dame_test.run(ca, $q$select public.dame_space_delete('zz-s5', 'zz-s5')$q$));
    perform dame_test.expect('its share went with it', '19', (select count(*)::text from core.tool_shares where tool = 'own'));
    perform dame_test.expect('the admin deletes the shared tool', 'ok', dame_test.run(c1, $q$select public.dame_tool_delete('zz-one', 'own', 'own')$q$));
    perform dame_test.expect('its shares went with it', '0', (select count(*)::text from core.tool_shares where tool = 'own'));
    perform dame_test.expect('the site cannot reach the table', 'denied', dame_test.run(c1, 'select count(*) from core.tool_shares'));

    -- ------------------- 11. security check
    perform dame_test.expect('core.security_check() finds nothing', '0',
      (select count(*)::text from core.security_check()));

    select coalesce(jsonb_agg(jsonb_build_object('n', r.n, 'test', r.test, 'expected', r.expected, 'got', r.got) order by r.n), '[]'::jsonb)
      into v_results from dame_test.results r;
    raise exception using errcode = 'DTEST', message = 'undo';
  exception
    when sqlstate 'DTEST' then
      null;  -- everything the test did is undone here; only v_results is kept
    when others then
      v_error := sqlstate || ': ' || sqlerrm;
  end;

  create temp table dame_test_result as
    select (r ->> 'n')::int as n, (r ->> 'expected') = (r ->> 'got') as pass,
           r ->> 'test' as test, r ->> 'expected' as expected, r ->> 'got' as got
      from jsonb_array_elements(v_results) r;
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
