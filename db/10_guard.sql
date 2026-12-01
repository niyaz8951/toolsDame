-- db/10_guard.sql - the guard: the database's own check of every page before
-- it can go live, and its watch over what a live tool does to the data.
-- Serves: contract 6 (Releases: upload > check > preview > make live) and
-- contract 7 (Audit), SECURITY "The guard".
-- Must not change:
--  - the sealed frame is the wall; this is the alarm. Nothing here is a reason
--    to loosen the frame, its policy or the shell's checks;
--  - a page is checked from its own text, and only after the database proved
--    that the text is the stored file (same SHA-256, same size). A check in the
--    uploader's browser decides nothing;
--  - no version goes live unless every one of its pages passed the check of
--    today's rules, or an IT admin let it through after looking (held only;
--    a refused page can never be let through);
--  - the rule list here and the list in kit/v1/pack.js are the same list
--    (tests/guard-rules.mjs proves it). A new rule raises guard_rules_version;
--  - the watch counts from inside the data service, where a tool cannot reach;
--    what a browser reports (dame_tool_signal) is written down, never acted on;
--  - only an IT admin starts a paused tool again.
-- How to run: as part of db/install.sql (psql), or pasted in number
-- order. Only into an empty database; see db/README.md.

-- ---------------------------------------------------------------------------
-- 1. The rules
-- ---------------------------------------------------------------------------

-- The number of the rule list below. Raise it with every change of the list:
-- versions checked with an older list must be checked again before they go live.
create function core.guard_rules_version() returns integer
language sql immutable set search_path = '' as $$ select 1; $$;

-- What a stored page may not hold (refuse), and what IT must look at first
-- (hold: ways of hiding what code does; an honest tool has no reason for them).
-- The patterns are written so that PostgreSQL and the browser read them the
-- same way: no \b (a backspace for PostgreSQL), no repeat count above 255.
-- nocase: the pattern ignores capitals. says: plain words, shown to the
-- person, to IT and in the request for the AI.
create function core.guard_rules() returns table (id text, verdict text, nocase boolean, pattern text, says text)
language sql immutable set search_path = '' as $$
  select * from (values
    ('password', 'refuse', true,
     '<input[^>]*type\s*=\s*["'']?password',
     'asks for a password. A tool never asks for a password: people sign in on the site''s start page only. Remove the field.'),
    ('network', 'refuse', false,
     '(^|[^A-Za-z0-9_$])(fetch|XMLHttpRequest|WebSocket|EventSource|RTCPeerConnection|webkitRTCPeerConnection|sendBeacon)\s*\(',
     'calls a server or another computer (fetch, XMLHttpRequest, WebSocket, EventSource, WebRTC or a beacon). A tool has no network: data is read and saved only with Dame.table.'),
    ('worker', 'refuse', false,
     '(^|[^A-Za-z0-9_$])(Worker|SharedWorker|importScripts)\s*\(|serviceWorker\s*\.',
     'starts a background worker. Tools have none: do long work in small steps with "await Dame.pause();" between them.'),
    ('import', 'refuse', false,
     '(^|[^A-Za-z0-9_$.])import\s*\(',
     'loads more code while it runs (import). Everything a tool runs is in its page.'),
    ('storage', 'refuse', false,
     '(^|[^A-Za-z0-9_$])(localStorage|sessionStorage|indexedDB)\s*[.\[]|document\s*\.\s*cookie',
     'keeps data in the browser (localStorage, sessionStorage, indexedDB or cookies). What must be kept goes into a table of the site, with Dame.table.'),
    ('frame', 'refuse', true,
     '<(iframe|frame|frameset|object|embed|portal|applet)[\s>/]',
     'holds a frame or a plug-in (iframe, object, embed). A tool cannot show other pages inside itself.'),
    ('base', 'refuse', true,
     '<base[\s>/]|<meta[^>]*http-equiv',
     'tries to change where the page points to or the rules it runs under (<base> or <meta http-equiv>). Remove that line.'),
    ('outside-script', 'refuse', true,
     '<script[^>]*\ssrc\s*=(?!\s*["'']?/_dame/v1/(dame\.js|lib/[a-z0-9-]{2,30}\.js)["''\s>])',
     'loads a script from somewhere else. Only the site''s kit and the libraries on the site''s shelf are loaded; everything else is inside the page.'),
    ('outside-link', 'refuse', true,
     '<link[^>]*\shref\s*=(?!\s*["'']?/_dame/v1/dame\.css["''\s>])',
     'links a file from somewhere else (<link>). Only the site''s own style sheet is linked; remove the other <link> lines.'),
    ('escape', 'refuse', false,
     '(^|[^A-Za-z0-9_$.])(parent|top|opener)\s*\.\s*(location|document|postMessage|frames|window|DameApi|localStorage)|window\s*\.\s*(parent|top|opener|frameElement)([^A-Za-z0-9_$]|$)|document\s*\.\s*domain',
     'reaches for the page around the tool (parent, top, opener or document.domain). A tool talks to the site only through Dame.'),
    ('eval', 'hold', false,
     '(^|[^A-Za-z0-9_$.])eval\s*\(',
     'turns text into code while it runs (eval). That hides what the tool does, so IT must look at it first. Write the code out instead.'),
    ('function-maker', 'hold', false,
     '(^|[^A-Za-z0-9_$.])Function\s*\(',
     'turns text into code while it runs (new Function). That hides what the tool does, so IT must look at it first. Write the code out instead.'),
    ('string-timer', 'hold', false,
     'set(Timeout|Interval)\s*\(\s*["''`]',
     'gives a timer text to run instead of a function (setTimeout("...")). That hides what the tool does, so IT must look at it first. Give the timer a function.'),
    ('char-codes', 'hold', false,
     'fromCharCode\s*\(\s*[0-9]+(\s*,\s*[0-9]+){7,}',
     'writes text as a list of character numbers (String.fromCharCode). That hides what it says, so IT must look at it first. Write the text itself.'),
    ('escaped-text', 'hold', false,
     '(\\x[0-9A-Fa-f]{2}){12,}|(\\u[0-9A-Fa-f]{4}){12,}',
     'writes long text as escape codes (\x.. or \u..). That hides what it says, so IT must look at it first. Write the text itself.'),
    ('long-blob', 'hold', false,
     '["''`][A-Za-z0-9+/]{200}([A-Za-z0-9+/]{200}){4,}',
     'carries a long block of encoded text inside its code. That can hide code, so IT must look at it first. Put pictures in the page as pictures, and leave other blocks out.'),
    ('script-maker', 'hold', true,
     'createElement\s*\(\s*["''`]script|document\s*\.\s*write(ln)?\s*\(',
     'writes new code into its own page while it runs (createElement("script") or document.write). That hides what the tool does, so IT must look at it first.'),
    ('hidden-characters', 'hold', false,
     '[‪-‮⁦-⁩]',
     'contains invisible characters that change the order in which text is shown. They can make code read differently from what it does, so IT must look at it first. Remove them.')
  ) r (id, verdict, nocase, pattern, says);
$$;

-- Checks one page's text against the rules. Returns
-- { "verdict": "pass" | "hold" | "refuse", "rules": n, "findings": [{ rule, verdict, says, seen }] }.
-- seen: the 60 characters from where the rule matched, as plain text, for IT.
-- Pictures put inside the page (data:...;base64,...) are skipped: they are
-- not code, and reading them would only make the check slow.
create function core.page_scan(p_html text) returns jsonb
language plpgsql immutable set search_path = '' as $$
declare
  v_text     text;
  v_found    jsonb := '[]'::jsonb;
  v_verdict  text := 'pass';
  v_at       integer;
  r          record;
begin
  v_text := pg_catalog.regexp_replace(coalesce(p_html, ''), 'data:[A-Za-z0-9.+/-]{1,80};base64,[A-Za-z0-9+/=]+', 'data:,', 'g');
  for r in select * from core.guard_rules() loop
    v_at := pg_catalog.regexp_instr(v_text, r.pattern, 1, 1, 0, case when r.nocase then 'i' else '' end);
    if v_at > 0 then
      v_found := v_found || pg_catalog.jsonb_build_object('rule', r.id, 'verdict', r.verdict, 'says', r.says,
                   'seen', core.clean_line(pg_catalog.substr(v_text, v_at, 60), 60));
      if r.verdict = 'refuse' then
        v_verdict := 'refuse';
      elsif v_verdict = 'pass' then
        v_verdict := 'hold';
      end if;
    end if;
  end loop;
  return pg_catalog.jsonb_build_object('verdict', v_verdict, 'rules', core.guard_rules_version(), 'findings', v_found);
end $$;

-- Where a version stands with the check, from its pages:
--   unchecked : a page has no check that matches its stored file
--   old       : a page was checked with an older rule list: checked again before it goes live
--               (an IT clearance stays: it was given for this very code)
--   refuse    : a page breaks a rule; it can never go live
--   hold      : a page must be looked at by IT first
--   cleared   : held, and an IT admin let it through
--   pass      : every page passed today's rules
-- null: there is no such version.
create function core.version_check_state(p_space text, p_tool text, p_version integer) returns text
language sql stable set search_path = '' as $$
  select case
    when not exists (select 1 from core.tool_versions v where v.space = p_space and v.tool = p_tool and v.version = p_version) then null
    when exists (select 1 from core.tool_versions v, pg_catalog.jsonb_array_elements(v.files) f
                  where v.space = p_space and v.tool = p_tool and v.version = p_version
                    and not exists (select 1 from core.version_checks c
                                     where c.space = v.space and c.tool = v.tool and c.version = v.version
                                       and c.page = f ->> 'name' and c.sha256 = f ->> 'sha256')) then 'unchecked'
    when exists (select 1 from core.version_checks c where c.space = p_space and c.tool = p_tool and c.version = p_version
                    and c.rules < core.guard_rules_version()) then 'old'
    when exists (select 1 from core.version_checks c where c.space = p_space and c.tool = p_tool and c.version = p_version and c.verdict = 'refuse') then 'refuse'
    when exists (select 1 from core.version_checks c where c.space = p_space and c.tool = p_tool and c.version = p_version and c.verdict = 'hold')
      then case when exists (select 1 from core.version_clearances k where k.space = p_space and k.tool = p_tool and k.version = p_version)
                then 'cleared' else 'hold' end
    else 'pass' end;
$$;

-- What the check found in a version, each finding once: [{ rule, verdict, says, seen, page }].
create function core.version_findings(p_space text, p_tool text, p_version integer) returns jsonb
language sql stable set search_path = '' as $$
  select coalesce(pg_catalog.jsonb_agg(f || pg_catalog.jsonb_build_object('page', c.page) order by c.page, f ->> 'rule'), '[]'::jsonb)
    from core.version_checks c, pg_catalog.jsonb_array_elements(c.findings) f
   where c.space = p_space and c.tool = p_tool and c.version = p_version;
$$;

-- Refuses, in words, when a version may not go live. Used by make live.
create function core.version_may_go_live(p_space text, p_tool text, p_version integer) returns void
language plpgsql volatile set search_path = '' as $$
declare
  v_state text := core.version_check_state(p_space, p_tool, p_version);
  v_says  text;
begin
  select pg_catalog.string_agg(distinct (f ->> 'says'), ' ') into v_says
    from pg_catalog.jsonb_array_elements(core.version_findings(p_space, p_tool, p_version)) f
   where f ->> 'verdict' = case when v_state = 'refuse' then 'refuse' else 'hold' end;
  if v_state in ('unchecked', 'old') then
    perform core.fail('not_checked', 'The site has not checked version ' || p_version || ' against today''s rules yet. Reload the page and press the button again: the page checks it first.', 400);
  elsif v_state = 'refuse' then
    perform core.fail('check_refused', 'Version ' || p_version || ' cannot go live. The page ' || coalesce(v_says, 'breaks a rule of the site.'), 400);
  elsif v_state = 'hold' then
    perform core.fail('check_held', 'Version ' || p_version || ' waits for IT. The page ' || coalesce(v_says, 'must be looked at by IT first.')
      || ' An IT admin sees it under Health.', 400);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 2. Checking a page; IT lets a held version through
-- ---------------------------------------------------------------------------

-- Checks one page of a version from its text. The text must be the stored
-- file, byte for byte (its SHA-256 and size as recorded at upload); else
-- nothing is checked. While uploading: only the person who started the
-- upload. A ready version (checked again, for example after the rules
-- changed): every manager of the tool. The answer is the check's result.
create function public.dame_version_scan(p_space text, p_tool text, p_version integer, p_page text, p_html text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid   uuid := core.require_tool_manager(p_space, p_tool);
  v_row   core.tool_versions;
  v_file  jsonb;
  v_bytes bytea;
  v_scan  jsonb;
begin
  select * into v_row from core.tool_versions v where v.space = p_space and v.tool = p_tool and v.version = p_version;
  if v_row.version is null or v_row.state = 'discarded' or (v_row.state = 'uploading' and v_row.created_by <> v_uid) then
    perform core.fail('bad_request', 'This upload was not found or was replaced by a newer one. Upload again.', 400);
  end if;
  select f into v_file from pg_catalog.jsonb_array_elements(v_row.files) f where f ->> 'name' = p_page;
  if v_file is null then
    perform core.fail('bad_request', 'This version has no page named ' || coalesce(pg_catalog.left(p_page, 60), '(none)') || '.', 400);
  end if;
  if p_html is null or pg_catalog.octet_length(p_html) > 20971520 then
    perform core.fail('bad_request', 'The page sent for the check is not the page that was uploaded. Nothing was checked. Upload again.', 400);
  end if;
  v_bytes := pg_catalog.convert_to(p_html, 'UTF8');
  if pg_catalog.length(v_bytes)::text <> (v_file ->> 'size')
     or pg_catalog.encode(pg_catalog.sha256(v_bytes), 'hex') <> (v_file ->> 'sha256') then
    perform core.fail('bad_request', 'The page sent for the check is not the page that was uploaded. Nothing was checked. Upload again.', 400);
  end if;
  v_scan := core.page_scan(p_html);
  insert into core.version_checks as c (space, tool, version, page, sha256, rules, verdict, findings, checked_by)
  values (p_space, p_tool, p_version, p_page, v_file ->> 'sha256', (v_scan ->> 'rules')::integer, v_scan ->> 'verdict',
          v_scan -> 'findings', v_uid)
  on conflict (space, tool, version, page) do update
     set sha256 = excluded.sha256, rules = excluded.rules, verdict = excluded.verdict, findings = excluded.findings,
         checked_by = excluded.checked_by, checked_at = pg_catalog.now();
  if v_scan ->> 'verdict' <> 'pass' then
    perform core.audit_add(v_uid, case when v_scan ->> 'verdict' = 'refuse' then 'version.check_refused' else 'version.check_held' end, null,
      pg_catalog.jsonb_build_object('version', p_version, 'page', p_page,
        'rules', (select pg_catalog.jsonb_agg(f ->> 'rule') from pg_catalog.jsonb_array_elements(v_scan -> 'findings') f)),
      p_space, p_tool);
  end if;
  return v_scan || pg_catalog.jsonb_build_object('page', p_page);
end $$;

-- An IT admin looked at a held version and lets it go live. Says what he
-- looked at (10 to 300 characters). Refused pages cannot be let through, and
-- nobody lets his own upload through: a second IT admin does.
create function public.dame_version_clear(p_space text, p_tool text, p_version integer, p_note text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_it();
  v_note text := core.clean_line(p_note, 300);
begin
  if core.version_check_state(p_space, p_tool, p_version) is distinct from 'hold' then
    perform core.fail('bad_request', 'This version is not waiting for IT. Reload the page.', 400);
  end if;
  if exists (select 1 from core.tool_versions v where v.space = p_space and v.tool = p_tool and v.version = p_version and v.created_by = v_uid) then
    perform core.fail('not_allowed', 'You uploaded this version yourself. Another IT admin looks at it and lets it through.');
  end if;
  if pg_catalog.char_length(v_note) < 10 then
    perform core.fail('bad_request', 'Say in a sentence what you looked at and why it may go live (at least 10 characters).', 400);
  end if;
  insert into core.version_clearances (space, tool, version, cleared_by, note) values (p_space, p_tool, p_version, v_uid, v_note);
  perform core.audit_add(v_uid, 'version.cleared', null,
    pg_catalog.jsonb_build_object('version', p_version, 'note', v_note), p_space, p_tool);
end $$;

-- ---------------------------------------------------------------------------
-- 3. The watch: counted inside the data service, where no tool reaches
-- ---------------------------------------------------------------------------

-- Pauses a tool: nobody opens the live tool or reaches its live data until an
-- IT admin starts it again. p_by null = the site did it by itself.
create function core.guard_pause(p_space text, p_tool text, p_by uuid, p_why text, p_cause uuid default null) returns void
language plpgsql volatile set search_path = '' as $$
begin
  update core.tools set paused_at = pg_catalog.now(), paused_by = p_by, paused_why = core.clean_line(p_why, 400)
   where space = p_space and id = p_tool and paused_at is null;
  if found then
    perform core.audit_add(p_by, 'tool.paused', p_cause::text,
      pg_catalog.jsonb_build_object('why', core.clean_line(p_why, 400), 'by_site', p_by is null), p_space, p_tool);
  end if;
end $$;

-- The sentence a person gets while a tool is paused.
create function core.guard_paused_text(p_space text, p_tool text) returns text
language sql stable set search_path = '' as $$
  select case when t.paused_by is null
              then 'This tool is paused by the site: ' || coalesce(t.paused_why, 'it did something the site does not allow.')
                   || ' Nothing more is saved until IT has looked at it and starts it again.'
              else 'This tool is paused by IT: ' || coalesce(t.paused_why, 'it is being looked at.') || ' It opens again when IT starts it.' end
    from core.tools t where t.space = p_space and t.id = p_tool;
$$;

-- Counts one change of a person in a live tool. p_harm: the change deletes a
-- record, or overwrites a record of someone else.
--   More than guard_changes changes in one minute: refused ("too_fast"), nothing is written.
--   More than guard_harms harms in 10 minutes: the tool is paused for everyone;
--   this change still goes through (a refusal would undo the pause too), every
--   later one is refused.
create function core.guard_watch(p_uid uuid, p_space text, p_tool text, p_harm boolean) returns void
language plpgsql volatile set search_path = '' as $$
declare
  v_minute  timestamptz := pg_catalog.date_trunc('minute', pg_catalog.now());
  v_max     integer := coalesce((select s.value::integer from core.settings s where s.key = 'guard_changes'), 300);
  v_harmmax integer := coalesce((select s.value::integer from core.settings s where s.key = 'guard_harms'), 100);
  v_changes integer;
  v_harms   bigint;
begin
  delete from core.guard_counts g where g.user_id = p_uid and g.minute < v_minute - interval '1 hour';
  insert into core.guard_counts as g (user_id, space, tool, minute, changes, harms)
  values (p_uid, p_space, p_tool, v_minute, 1, case when p_harm then 1 else 0 end)
  on conflict (user_id, space, tool, minute) do update set changes = g.changes + 1, harms = g.harms + excluded.harms
  returning g.changes into v_changes;
  if v_changes > v_max then
    perform core.fail('too_fast', 'You changed ' || v_max || ' things in this tool within one minute, the most the site allows. '
      || 'This change was not saved. Wait a minute, then go on.', 400);
  end if;
  if p_harm then
    select coalesce(sum(g.harms), 0) into v_harms from core.guard_counts g
     where g.user_id = p_uid and g.space = p_space and g.tool = p_tool and g.minute > v_minute - interval '10 minutes';
    if v_harms > v_harmmax then
      perform core.guard_pause(p_space, p_tool, null,
        'one person deleted or overwrote other people''s records more than ' || v_harmmax || ' times within 10 minutes.', p_uid);
    end if;
  end if;
end $$;

-- An IT admin pauses a tool by hand (for example while he looks at what the check found).
create function public.dame_tool_pause(p_space text, p_tool text, p_why text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_it();
begin
  if not exists (select 1 from core.tools t where t.space = p_space and t.id = p_tool) then
    perform core.fail('bad_request', 'This tool was not found. Reload the page.', 400);
  end if;
  if exists (select 1 from core.tools t where t.space = p_space and t.id = p_tool and t.paused_at is not null) then
    perform core.fail('bad_request', 'This tool is paused already.', 400);
  end if;
  if pg_catalog.char_length(core.clean_line(p_why, 400)) < 10 then
    perform core.fail('bad_request', 'Say in a sentence why the tool is paused (at least 10 characters). People see it.', 400);
  end if;
  perform core.guard_pause(p_space, p_tool, v_uid, p_why);
end $$;

-- Only an IT admin starts a paused tool again, and says why (10 to 300 characters).
create function public.dame_tool_unpause(p_space text, p_tool text, p_note text) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid  uuid := core.require_it();
  v_note text := core.clean_line(p_note, 300);
begin
  if not exists (select 1 from core.tools t where t.space = p_space and t.id = p_tool and t.paused_at is not null) then
    perform core.fail('bad_request', 'This tool is not paused. Reload the page.', 400);
  end if;
  if pg_catalog.char_length(v_note) < 10 then
    perform core.fail('bad_request', 'Say in a sentence what you looked at and why the tool may run again (at least 10 characters).', 400);
  end if;
  update core.tools set paused_at = null, paused_by = null, paused_why = null where space = p_space and id = p_tool;
  perform core.audit_add(v_uid, 'tool.unpaused', null, pg_catalog.jsonb_build_object('note', v_note), p_space, p_tool);
end $$;

-- The shell stopped a tool on one person's screen and says why. Written to the
-- audit for the tool's managers and IT; at most 10 a person, tool and hour (the
-- rest are left out and the answer is false). It pauses nothing: anybody with
-- the tool can call it, so it is only ever a note.
create function public.dame_tool_signal(p_space text, p_tool text, p_kind text, p_detail text) returns boolean
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool(p_space, p_tool, 'read');
begin
  if p_kind is distinct from 'cut' then
    perform core.fail('bad_request', 'Unknown kind of report.', 400);
  end if;
  if (select pg_catalog.count(*) from core.audit a
       where a.space = p_space and a.tool = p_tool and a.action = 'tool.cut' and a.actor = v_uid
         and a.at > pg_catalog.now() - interval '1 hour') >= 10 then
    return false;
  end if;
  perform core.audit_add(v_uid, 'tool.cut', null,
    pg_catalog.jsonb_build_object('why', core.clean_line(p_detail, 300),
      'version', (select t.live_version from core.tools t where t.space = p_space and t.id = p_tool)), p_space, p_tool);
  return true;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Deleted records: kept 30 days, put back by a manager
-- ---------------------------------------------------------------------------

-- Who deleted how many records of this tool in the last 30 days (not yet put
-- back). Counts and names only: the records themselves are never shown here.
create function public.dame_removed_list(p_space text, p_tool text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_tool_manager(p_space, p_tool);
begin
  return coalesce((
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'by', x.removed_by, 'name', coalesce((select p.name from core.profiles p where p.id = x.removed_by), 'Someone'),
             'count', x.n, 'first', x.first_at, 'last', x.last_at) order by x.last_at desc)
      from (select r.removed_by, pg_catalog.count(*) as n, min(r.removed_at) as first_at, max(r.removed_at) as last_at
              from core.removed_rows r
             where r.space = p_space and r.tool = p_tool and r.restored_at is null
               and r.removed_at > pg_catalog.now() - interval '30 days'
             group by r.removed_by) x), '[]'::jsonb);
end $$;

-- Puts back what one person deleted from this tool since p_since (null = the
-- last 30 days), each record where it was, with its own id, owner and dates.
-- A record whose table was retired or deleted since stays out; a field
-- deleted since is left empty. Counted against the space's records first:
-- when they do not fit, nothing is put back. Returns how many came back.
create function public.dame_removed_restore(p_space text, p_tool text, p_by uuid, p_since timestamptz default null) returns integer
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid    uuid := core.require_tool_manager(p_space, p_tool);
  v_since  timestamptz := greatest(coalesce(p_since, pg_catalog.now() - interval '30 days'), pg_catalog.now() - interval '30 days');
  v_max    bigint := (core.quota_limits(p_space)).max_rows;
  v_want   bigint;
  v_done   integer := 0;
  v_n      integer;
  r        record;
begin
  select pg_catalog.count(*) into v_want from core.removed_rows x
   where x.space = p_space and x.tool = p_tool and x.removed_by = p_by and x.restored_at is null and x.removed_at >= v_since
     and exists (select 1 from core.tool_tables d where d.space = x.space and d.tool = x.tool and d.name = x.tbl and d.retired_at is null);
  if v_want = 0 then
    perform core.fail('bad_request', 'There is nothing of this person to put back. Reload the page.', 400);
  end if;
  insert into core.space_quotas (space) values (p_space) on conflict (space) do nothing;
  if (select q.rows_used from core.space_quotas q where q.space = p_space) + v_want > v_max then
    perform core.fail('quota_full', 'Putting back ' || v_want || ' records would go over the ' || v_max || ' records of this space. '
      || 'Nothing was put back. Make room first, or ask IT for more.', 400);
  end if;
  for r in select x.* from core.removed_rows x
            where x.space = p_space and x.tool = p_tool and x.removed_by = p_by and x.restored_at is null and x.removed_at >= v_since
              and exists (select 1 from core.tool_tables d where d.space = x.space and d.tool = x.tool and d.name = x.tbl and d.retired_at is null)
            order by x.id for update loop
    -- The table name was just found in the tool's own list (core.tool_tables); the record stays a parameter.
    execute pg_catalog.format(
      'insert into %1$I.%2$I as t select * from pg_catalog.jsonb_populate_record(null::%1$I.%2$I, $1) on conflict (id) do nothing',
      core.tool_schema(p_space, p_tool, false), r.tbl) using r.data;
    get diagnostics v_n = row_count;
    v_done := v_done + v_n;
    update core.removed_rows set restored_at = pg_catalog.now(), restored_by = v_uid where id = r.id;
  end loop;
  update core.space_quotas q set rows_used = q.rows_used + v_done where q.space = p_space;
  perform core.audit_add(v_uid, 'data.restored', p_by::text,
    pg_catalog.jsonb_build_object('records', v_done, 'since', v_since), p_space, p_tool);
  return v_done;
end $$;

-- ---------------------------------------------------------------------------
-- 5. The guard's two limits, set by IT
-- ---------------------------------------------------------------------------

create function public.dame_guard_settings_get() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_it();
begin
  return pg_catalog.jsonb_build_object(
    'changes', (select s.value::integer from core.settings s where s.key = 'guard_changes'),
    'harms', (select s.value::integer from core.settings s where s.key = 'guard_harms'),
    'rules', core.guard_rules_version());
end $$;

-- p_changes: changes one person may make in one tool in one minute (30 to 10,000).
-- p_harms: deletions or overwrites of other people's records in 10 minutes before the tool is paused (10 to 10,000).
create function public.dame_guard_settings_set(p_changes integer, p_harms integer) returns void
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_uid uuid := core.require_it();
  v_old text;
begin
  if p_changes is null or p_changes not between 30 and 10000 then
    perform core.fail('bad_request', 'Changes in a minute: a number from 30 to 10,000.', 400);
  end if;
  if p_harms is null or p_harms not between 10 and 10000 then
    perform core.fail('bad_request', 'Deletions before a pause: a number from 10 to 10,000.', 400);
  end if;
  select (select s.value from core.settings s where s.key = 'guard_changes') || ' / ' || (select s.value from core.settings s where s.key = 'guard_harms') into v_old;
  update core.settings set value = p_changes::text, updated_at = pg_catalog.now(), updated_by = v_uid where key = 'guard_changes';
  update core.settings set value = p_harms::text, updated_at = pg_catalog.now(), updated_by = v_uid where key = 'guard_harms';
  perform core.audit_add(v_uid, 'site.guard_set', null,
    pg_catalog.jsonb_build_object('from', v_old, 'to', p_changes || ' / ' || p_harms));
end $$;

-- ---------------------------------------------------------------------------
-- 6. For Health and the tool's admin page
-- ---------------------------------------------------------------------------

-- A tool as the guard sees it: paused or not, where its live and newest versions stand, what happened lately.
create function core.guard_tool_json(p_space text, p_tool text) returns jsonb
language sql stable set search_path = '' as $$
  select pg_catalog.jsonb_build_object(
    'paused', t.paused_at is not null, 'paused_at', t.paused_at, 'paused_why', t.paused_why,
    'paused_by_site', t.paused_at is not null and t.paused_by is null,
    'live_check', case when t.live_version is null then null else core.version_check_state(t.space, t.id, t.live_version) end,
    'preview_check', case when t.preview_version is null then null else core.version_check_state(t.space, t.id, t.preview_version) end,
    'cuts_7d', (select pg_catalog.count(*) from core.audit a where a.space = t.space and a.tool = t.id and a.action = 'tool.cut'
                   and a.at > pg_catalog.now() - interval '7 days'),
    'refused_7d', (select pg_catalog.count(*) from core.audit a where a.space = t.space and a.tool = t.id and a.action = 'version.check_refused'
                   and a.at > pg_catalog.now() - interval '7 days'),
    'removed_30d', (select pg_catalog.count(*) from core.removed_rows r where r.space = t.space and r.tool = t.id and r.restored_at is null
                   and r.removed_at > pg_catalog.now() - interval '30 days'))
    from core.tools t where t.space = p_space and t.id = p_tool;
$$;
