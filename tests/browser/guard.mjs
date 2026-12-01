/*
 * tests/browser/guard.mjs - the guard in a real browser, at desktop width and at 390 px
 * (db/10_guard.sql, pages/tool.js, pages/admin-tool.js, pages/health.js):
 *   - a page with a way of hiding code is uploaded through the builder, waits for IT, cannot go
 *     live; a second IT admin looks and lets it through; then it goes live;
 *   - a live page checked with older rules is checked again by one press (tool admin and IT Health);
 *   - IT sets the guard's limits; a tool deletes many records: the database pauses it for
 *     everyone, the screen says why, the manager puts the records back, only IT starts it again;
 *   - a tool that is refused again and again is stopped on the screen, the audit gets one line,
 *     Health says so.
 * Serves: SECURITY "The guard". Must not change: it uses the pages exactly as they are in the repo;
 * only the database address is pointed at the stand-in. A later delivery adds checks, never removes one.
 *
 * Needs once:  npm install --no-save @electric-sql/pglite playwright-core
 * Run:         node tests/browser/guard.mjs      (exit code 0 = all passed)
 */
import { readFile, mkdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { follow } from './parts.mjs';
import { start } from '../../tools/serve.mjs';
import { startMock, KEY } from './mock-supabase.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SHOTS = process.env.SHOTS || '';
const SITE_PORT = 8231;
const MOCK_PORT = 8232;
const SITE = 'http://127.0.0.1:' + SITE_PORT + '/toolsDame/';
const MOCK = 'http://127.0.0.1:' + MOCK_PORT;
const REAL = ((await readFile(join(ROOT, 'kit/v1/config.js'), 'utf8')).match(/supabaseUrl:\s*'([^']*)'/) || [])[1];
const REAL_KEY = ((await readFile(join(ROOT, 'kit/v1/config.js'), 'utf8')).match(/publishableKey:\s*'([^']*)'/) || [])[1];
const PW = 'Correct-Horse-42';

// A small calculator that turns text into code (eval): the check holds it for IT.
const HELD = '<!doctype html><html><head><link rel="stylesheet" href="/_dame/v1/dame.css"><script src="/_dame/v1/dame.js"></script></head>' +
  '<body><main class="dame-page"><div class="dame-head"><h1>Sum</h1></div><div class="dame-card"><p id="out">0</p></div></main>' +
  '<script>try { document.getElementById("out").textContent = String(eval("1 + 1")); } catch (e) { document.getElementById("out").textContent = "2"; }</script></body></html>';
// A list of items with one button that deletes them all.
const NOTES = '<!doctype html><html><head><link rel="stylesheet" href="/_dame/v1/dame.css"><script src="/_dame/v1/dame.js"></script></head>' +
  '<body><main class="dame-page"><div class="dame-card"><p id="count">...</p><button class="dame-btn" id="all" type="button">Delete all</button><p id="done"></p></div></main>' +
  '<script>(async function () { await Dame.ready(); var t = Dame.table("items"); var rows = await t.list({ limit: 100 });' +
  ' document.getElementById("count").textContent = rows.length + " items";' +
  ' document.getElementById("all").onclick = async function () { var n = 0, last = ""; for (var i = 0; i < rows.length; i += 1) {' +
  ' try { await t.remove(rows[i].id); n += 1; } catch (e) { last = e.code || "error"; } }' +
  ' document.getElementById("done").textContent = n + " deleted " + last; document.getElementById("done").setAttribute("data-done", "1"); }; })();</script></body></html>';
// A tool with a mistake in a loop: it asks for a list that is not there, again and again.
const LOOP = '<!doctype html><html><head><link rel="stylesheet" href="/_dame/v1/dame.css"><script src="/_dame/v1/dame.js"></script></head>' +
  '<body><main class="dame-page"><div class="dame-card"><p id="n">0</p></div></main>' +
  '<script>(async function () { await Dame.ready(); for (var i = 0; i < 80; i += 1) { try { await Dame.table("not_there").list(); } catch (e) { document.getElementById("n").textContent = String(i + 1); } } })();</script></body></html>';

let failed = 0;
function check(ok, what) {
  if (!ok) { failed += 1; }
  console.log((ok ? 'ok    ' : 'FAIL  ') + what);
}

async function run(width, height, label) {
  const mock = await startMock(MOCK_PORT);
  const site = await start(SITE_PORT, (rel, text) => text.split(REAL).join(MOCK).split(REAL_KEY).join(KEY));
  const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--no-sandbox'] });
  follow(browser);
  const problems = [];
  const T = label + ': ';
  let quiet = false;

  async function person(who) {
    const ctx = await browser.newContext({ viewport: { width, height } });
    const page = await ctx.newPage();
    page.on('console', (m) => {
      if (!quiet && m.type() === 'error' && !/Failed to load resource.*(40[013]|422)/.test(m.text())) { problems.push(m.text()); }
    });
    page.on('pageerror', (e) => { if (!quiet) { problems.push(String(e)); } });
    page.on('dialog', (d) => { problems.push('dialog opened: ' + d.message()); d.dismiss(); });
    await page.goto(SITE);
    await page.waitForSelector('#panel-signin:not([hidden])');
    await page.fill('#si-email', who);
    await page.fill('#si-password', PW);
    await page.click('#form-signin button[type=submit]');
    await page.waitForURL((u) => /\/(hub|space)\.html$/.test(u.pathname));
    await page.waitForSelector('#main:not([hidden])');
    return page;
  }
  const fits = async (page) => (await page.evaluate(() => document.documentElement.scrollWidth)) <= width;
  const shot = async (page, name) => {
    if (SHOTS) { await mkdir(SHOTS, { recursive: true }); await page.screenshot({ path: join(SHOTS, label + '-' + name + '.png'), fullPage: true }); }
  };
  async function admin(page, tool) {
    await page.goto(SITE + 'admin/tool.html?space=ops&tool=' + tool);
    await page.waitForSelector('#body:not([hidden])');
  }
  async function sealed(page, selector) {
    for (let i = 0; i < 100; i += 1) {
      for (const f of page.frames()) {
        if (f.url() === 'about:srcdoc' && await f.locator(selector).count().catch(() => 0)) { return f; }
      }
      await page.waitForTimeout(100);
    }
    throw new Error('the tool did not show ' + selector);
  }
  // What the builder does after its checks, done straight with the API: begin, send, the database's check, close.
  const put = (page, tool, html) => page.evaluate(async ([t, h]) => {
    const api = window.DameApi;
    const bytes = new TextEncoder().encode(h);
    const sha = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes))).map((b) => ('0' + b.toString(16)).slice(-2)).join('');
    const v = await api.rpc('dame_version_begin', { p_space: 'ops', p_tool: t, p_note: '', p_files: [{ name: 'index.html', size: bytes.length, sha256: sha }] });
    await api.fileSend('ops/' + t + '/' + v + '/index.html', new Blob([bytes], { type: 'text/html' }));
    const verdict = (await api.rpc('dame_version_scan', { p_space: 'ops', p_tool: t, p_version: v, p_page: 'index.html', p_html: h })).verdict;
    await api.rpc('dame_version_seal', { p_space: 'ops', p_tool: t, p_version: v });
    const live = await api.rpc('dame_version_make_live', { p_space: 'ops', p_tool: t, p_version: v }).then(() => 'live', (e) => e.code);
    return { v, verdict, live };
  }, [tool, html]);
  const call = (page, name, args) => page.evaluate(([n, a]) => window.DameApi.rpc(n, a).then(() => 'ALLOWED', (e) => e.code), [name, args || {}]);
  const q = async (sql) => (await mock.sql(sql)).rows[0];

  try {
    await mock.addUser('ada@work.test', 'Ada IT', PW, true);
    await mock.addUser('ivo@work.test', 'Ivo IT', PW, true);
    const danId = await mock.addUser('dan@work.test', 'Dan Manager', PW);
    const rexId = await mock.addUser('rex@work.test', 'Rex Member', PW);
    const adaId = (await q("select id::text as id from core.profiles where email = 'ada@work.test'")).id;
    await mock.sql(`insert into core.spaces (id, name, created_by) values ('ops', 'Operations', '${adaId}')`);
    await mock.sql(`insert into core.space_members (space, user_id, added_by) values ('ops', '${danId}', '${adaId}'), ('ops', '${rexId}', '${adaId}')`);
    await mock.sql(`insert into core.tools (space, id, name, created_by) values ('ops', 'sum', 'Sum', '${adaId}'), ('ops', 'notes', 'Notes', '${adaId}'), ('ops', 'loop', 'Loop', '${adaId}')`);
    await mock.sql(`insert into core.tool_managers (space, tool, user_id, added_by) values ('ops', 'sum', '${danId}', '${adaId}'), ('ops', 'notes', '${danId}', '${adaId}'), ('ops', 'loop', '${danId}', '${adaId}')`);
    await mock.sql(`insert into core.tool_access (space, tool, user_id, level, added_by) values ('ops', 'sum', '${rexId}', 'read', '${adaId}'), ('ops', 'notes', '${rexId}', 'approve', '${adaId}'), ('ops', 'loop', '${rexId}', 'read', '${adaId}')`);
    const dan = await person('dan@work.test');
    const rex = await person('rex@work.test');
    const ada = await person('ada@work.test');
    const ivo = await person('ivo@work.test');

    // ------------------------------------------------ 1. held for IT, through the builder
    await admin(dan, 'sum');
    await dan.click('#go-own');
    await dan.setInputFiles('#up-files', [{ name: 'sum.html', mimeType: 'text/html', buffer: Buffer.from(HELD) }]);
    await dan.waitForSelector('#verdict.is-ok, #verdict.is-bad');
    check(/IT looks at it before it goes live/.test(await dan.textContent('#verdict')) && /IT looks first: .*turns text into code/.test(await dan.textContent('#up-report')),
      T + 'the builder says at once: the page fits, IT looks at it before it goes live, and why');
    if (await dan.locator('#wz-next').isVisible()) { await dan.click('#wz-next'); }
    await dan.click('#up-send');
    await dan.waitForSelector('#after-upload:not([hidden])');
    check(/Before it can go live, IT looks at it/.test(await dan.textContent('#after-text')) && (await dan.locator('#after-live button').count()) === 0,
      T + 'after the upload: it waits for IT, there is no Make live');
    check(await dan.locator('#guard').isVisible() && /waits for IT/.test(await dan.textContent('#guard')) && /eval/.test(await dan.textContent('#guard-found'))
      && await dan.locator('#guard-it').isHidden() && (await dan.locator('#ver-live-btn button').count()) === 0,
      T + 'the Build part says it waits for IT, with what was found; no Make live, no IT button for the manager');
    check(await call(dan, 'dame_version_make_live', { p_space: 'ops', p_tool: 'sum', p_version: 1 }) === 'check_held', T + 'going around the page: the database refuses (check_held)');
    check(await fits(dan), T + 'the Build part with the guard fits the screen');
    await shot(dan, '1-held');
    await ada.goto(SITE + 'admin/it.html');
    await ada.waitForSelector('#health .hub-verdict');
    check(/Sum: version 1 waits for you/.test(await ada.textContent('#health')), T + 'IT Health: "version 1 waits for you"');
    await admin(ada, 'sum');
    check(await ada.locator('#guard-it').isVisible() && /Let version 1 go live/.test(await ada.textContent('#guard-go')), T + 'IT sees "Let version 1 go live" on the tool\'s page');
    await ada.fill('#guard-note', 'ok');
    await ada.click('#guard-go');
    await ada.waitForSelector('#msg:not([hidden])');
    check(/at least 10 characters/.test(await ada.textContent('#msg')), T + 'IT must say in a sentence what it looked at');
    await ada.fill('#guard-note', 'Read the page: the eval adds two numbers, nothing else.');
    await ada.click('#guard-go');
    await ada.waitForSelector('#msg.hub-ok');
    check(/may go live now/.test(await ada.textContent('#msg')), T + 'IT lets it through');
    await admin(dan, 'sum');
    check(await dan.locator('#guard').isHidden() && (await dan.locator('#ver-live-btn button').count()) === 1, T + 'the manager now has Make live, and no guard note');
    await dan.click('#ver-live-btn button:text-is("Make live")');
    await dan.click('#ver-live-btn button:text-is("Press again to confirm")');
    await dan.waitForSelector('#msg.hub-ok');
    check(/is live/.test(await dan.textContent('#msg')), T + 'it goes live');

    // ------------------------------------------------ 2. checked with older rules: checked again by one press
    await mock.sql("update core.version_checks set rules = 0 where space = 'ops' and tool = 'sum'");
    await admin(dan, 'sum');
    check(/checked with older rules/.test(await dan.textContent('#guard-text')) && await dan.locator('#guard-check').isVisible(), T + 'a live page checked with older rules: the manager is told, with "Check it now"');
    await dan.click('#guard-check');
    await dan.waitForSelector('#msg.hub-ok');
    check((await q("select core.version_check_state('ops', 'sum', 1) as s")).s === 'cleared' && await dan.locator('#guard').isHidden(), T + '"Check it now": checked again from the stored page, the note goes');
    await mock.sql("update core.version_checks set rules = 0 where space = 'ops' and tool = 'sum'");
    await ada.goto(SITE + 'admin/it.html');
    await ada.waitForSelector('#health .hub-verdict');
    await ada.click('#health button:text-matches("Check them now")');
    await ada.waitForSelector('#health span:text-matches("Checked 1 of 1")');
    check((await q("select min(rules) as r from core.version_checks where space = 'ops' and tool = 'sum'")).r === 1, T + 'IT Health: "Check them now" checks every live page again');

    // ------------------------------------------------ 3. the watch: many deletions pause the tool
    await ada.goto(SITE + 'admin/it.html#settings');
    await ada.waitForSelector('#guard-block:not([hidden])');
    await ada.part('#guard-harms');
    check((await ada.inputValue('#guard-changes')) === '300' && (await ada.inputValue('#guard-harms')) === '100', T + 'IT Settings: the guard\'s two limits, as they are');
    await ada.fill('#guard-harms', '5');
    await ada.click('#guard-save');
    await ada.waitForSelector('#msg:not([hidden])');
    check(/10 to 10,000/.test(await ada.textContent('#msg')), T + 'a limit out of bounds is refused, in words');
    await ada.fill('#guard-harms', '10');
    await ada.click('#guard-save');
    await ada.waitForSelector('#msg.hub-ok');
    check(await fits(ada), T + 'IT Settings with the guard fits the screen');
    await dan.evaluate(async () => {
      const api = window.DameApi;
      await api.rpc('dame_table_create', { p_space: 'ops', p_tool: 'notes', p_name: 'items', p_sharing: 'team', p_columns: [{ name: 'title', type: 'text' }] });
      for (let i = 0; i < 15; i += 1) { await api.rpc('dame_rows_add', { p_space: 'ops', p_tool: 'notes', p_table: 'items', p_row: { title: 'Item ' + i } }); }
    });
    const notes = await put(dan, 'notes', NOTES);
    check(notes.verdict === 'pass' && notes.live === 'live', T + 'the notes tool passes the check and is live');
    await rex.goto(SITE + 'tool.html?space=ops&tool=notes');
    let fr = await sealed(rex, '#count:text-matches("15 items")');
    quiet = true;
    await fr.click('#all');
    await rex.waitForSelector('#msg:not([hidden])');
    check(/paused by the site/.test(await rex.textContent('#msg')) && await rex.locator('#frame').isHidden(), T + 'the 11th deletion paused the tool: the screen says so in words and puts the tool away');
    quiet = false;
    check((await q("select count(*)::int as n from t_ops__notes.items")).n === 4, T + 'eleven deletions went through, the twelfth was refused');
    await rex.goto(SITE + 'tool.html?space=ops&tool=notes');
    await rex.waitForSelector('#msg:not([hidden])');
    check(/paused by the site/.test(await rex.textContent('#msg')) && await rex.locator('#frame').isHidden(), T + 'opened again: still paused, said in words');
    await admin(dan, 'notes');
    check(/paused by the site/.test(await dan.textContent('#guard-text')) && await dan.locator('#guard-it').isHidden(), T + 'the manager sees why it is paused; starting it is not his');
    check(/Rex Member deleted 11 records/.test(await dan.textContent('#guard-removed')), T + 'the manager sees who deleted how many');
    await dan.click('#guard-removed button:text-is("Put them back")');
    await dan.click('#guard-removed button:text-is("Press again to confirm")');
    await dan.waitForSelector('#msg.hub-ok');
    check((await q("select count(*)::int as n from t_ops__notes.items")).n === 15, T + 'the manager puts the 11 back');
    await shot(dan, '3-paused');
    await admin(ada, 'notes');
    check(/Start the tool again/.test(await ada.textContent('#guard-go')), T + 'IT sees "Start the tool again"');
    await ada.fill('#guard-note', 'Looked at it: a test of the guard, the records are back.');
    await ada.click('#guard-go');
    await ada.waitForSelector('#msg.hub-ok');
    await rex.goto(SITE + 'tool.html?space=ops&tool=notes');
    fr = await sealed(rex, '#count:text-matches("15 items")');
    check(!!fr, T + 'it runs again for the member');
    check(await call(dan, 'dame_tool_unpause', { p_space: 'ops', p_tool: 'notes', p_note: 'I want to start it myself.' }) === 'not_allowed', T + 'a manager cannot start a tool again, also not by the API');
    await admin(ada, 'notes');
    await ada.click('#guard-pause');
    await ada.waitForSelector('#guard-it:not([hidden])');
    await ada.fill('#guard-note', 'IT looks at this tool today.');
    await ada.click('#guard-go');
    await ada.waitForSelector('#msg.hub-ok');
    await rex.goto(SITE + 'tool.html?space=ops&tool=notes');
    await rex.waitForSelector('#msg:not([hidden])');
    check(/paused by IT: IT looks at this tool today/.test(await rex.textContent('#msg')), T + 'IT pauses by hand; the member reads why');
    await admin(ivo, 'notes');
    await ivo.fill('#guard-note', 'Done looking, it may run again.');
    await ivo.click('#guard-go');
    await ivo.waitForSelector('#msg.hub-ok');

    // ------------------------------------------------ 4. stopped on the screen
    const loop = await put(dan, 'loop', LOOP);
    check(loop.verdict === 'pass' && loop.live === 'live', T + 'the looping tool passes the check (it is a mistake, not a trick)');
    quiet = true;
    await rex.goto(SITE + 'tool.html?space=ops&tool=loop');
    await rex.waitForSelector('#msg:text-matches("stopped this tool on your screen")', { timeout: 20000 });
    quiet = false;
    check(await rex.locator('#frame').isHidden() && /refused by the database many times/.test(await rex.textContent('#msg')), T + 'a tool refused again and again is stopped on the screen, and the person reads why');
    const cut = await q("select count(*)::int as n from core.audit where action = 'tool.cut' and tool = 'loop'");
    const calls = await q("select count(*)::int as n from core.audit where tool = 'loop'");
    check(cut.n === 1 && calls.n >= 1, T + 'one line in the audit for its managers and IT');
    await ada.goto(SITE + 'admin/it.html');
    await ada.waitForSelector('#health .hub-verdict');
    check(/Loop was stopped on 1 screen this week/.test(await ada.textContent('#health')), T + 'IT Health says the tool was stopped on a screen');
    await admin(dan, 'loop');
    await dan.click('#history-open');
    await dan.waitForSelector('#audit tr');
    check(/had the tool stopped on the screen/.test(await dan.textContent('#audit')), T + 'the tool\'s History says it in words');
    await dan.keyboard.press('Escape');

    check(problems.length === 0, T + 'no script error, no dialog' + (problems.length ? ' -> ' + problems.slice(0, 4).join(' | ') : ''));
  } catch (err) {
    check(false, T + 'the test ran to the end -> ' + String(err && err.stack || err).slice(0, 900));
  } finally {
    await browser.close();
    site.close();
    mock.server.close();
  }
}

await run(1280, 900, 'desktop');
await run(390, 844, 'phone');
console.log(failed ? '\n' + failed + ' problem(s)' : '\nAll checks passed');
process.exit(failed ? 1 : 0);
