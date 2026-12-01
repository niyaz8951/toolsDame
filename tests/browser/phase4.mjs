/*
 * tests/browser/phase4.mjs - the phase 4 test in a real browser, at desktop
 * width and at 390 px: the test space, a stand-alone tool, and a tool that
 * saves shared rows in a table made from the site, used by people of every
 * level.
 * Serves: phase 4 test ("a tracker saves shared rows; every refused case
 * fails correctly") and contract 5 (Data). Must not change: the pages are
 * used exactly as they are in the repo; only the database address is pointed
 * at the stand-in.
 *
 * Needs once:  npm install --no-save @electric-sql/pglite playwright-core
 * Run:         node tests/browser/phase4.mjs        (exit code 0 = all passed)
 */
import { readFile, mkdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { follow, bringCode } from './parts.mjs';
import { start } from '../../tools/serve.mjs';
import { startMock, KEY } from './mock-supabase.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SHOTS = process.env.SHOTS || '';
const SITE_PORT = 8171;
const MOCK_PORT = 8172;
const SITE = 'http://127.0.0.1:' + SITE_PORT + '/toolsDame/';
const MOCK = 'http://127.0.0.1:' + MOCK_PORT;
const CONFIG = await readFile(join(ROOT, 'kit/v1/config.js'), 'utf8');
const REAL = (CONFIG.match(/supabaseUrl:\s*'([^']*)'/) || [])[1];
const REAL_KEY = (CONFIG.match(/publishableKey:\s*'([^']*)'/) || [])[1];
const PW = 'correct horse battery 42';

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

  async function person(email, name, isIt) {
    const id = await mock.addUser(email, name, PW, !!isIt);
    const ctx = await browser.newContext({ viewport: { width, height } });
    await ctx.grantPermissions(['clipboard-read', 'clipboard-write']);
    const page = await ctx.newPage();
    page.on('console', (m) => {
      if (m.type() === 'error' && !/Failed to load resource.*(40[013])/.test(m.text())) { problems.push(m.text()); }
    });
    page.on('pageerror', (e) => problems.push(String(e)));
    page.on('dialog', (d) => { problems.push('dialog opened: ' + d.message()); d.dismiss(); });
    await page.goto(SITE);
    await page.waitForSelector('#panel-signin:not([hidden])');
    await page.fill('#si-email', email);
    await page.fill('#si-password', PW);
    await page.click('#form-signin button[type=submit]');
    await page.waitForURL(SITE + 'hub.html');
    await page.waitForSelector('#main:not([hidden])');
    return { page, id, name };
  }
  const fits = async (page) => (await page.evaluate(() => document.documentElement.scrollWidth)) <= width;
  const shot = async (page, name) => {
    if (SHOTS) { await mkdir(SHOTS, { recursive: true }); await page.screenshot({ path: join(SHOTS, label + '-' + name + '.png'), fullPage: true }); }
  };
  const said = async (page, text) => {
    try { await page.waitForSelector('#msg.hub-ok:has-text("' + text + '")', { timeout: 10000 }); }
    catch (e) { throw new Error('expected "' + text + '", the page says: ' + (await page.textContent('#msg')) + ' / ' + (await page.textContent('#up-report').catch(() => ''))); }
  };
  async function sealed(page, selector) {
    for (let i = 0; i < 100; i += 1) {
      for (const f of page.frames()) {
        if (f.url() === 'about:srcdoc' && await f.locator(selector).count().catch(() => 0)) { return f; }
      }
      await page.waitForTimeout(100);
    }
    throw new Error('the tool did not show ' + selector);
  }
  const builder = async (page, tool) => { await page.goto(SITE + 'admin/tool.html?space=test-space&tool=' + tool); await page.waitForSelector('#body:not([hidden])'); };
  // The builder is a guide with one step on screen: these do what a person does to get to a step.
  const way = async (page, which) => { if (await page.locator('#wz-restart').isVisible()) { await page.click('#wz-restart'); } await page.click('#go-' + which); };
  // Brings one of the repo's example pages as "a page I already have": pasted and checked, as a person would.
  const SAMPLE = { dame: 1, tables: { bids: { sharing: 'team', columns: { project: 'text', capacity_kw: 'number', due: 'date', status: { choice: ['open', 'won', 'lost'] }, lead: 'person', notes: 'longtext' } } } };
  const bring = async (page, which) => {
    let text = (await readFile(join(ROOT, which === 'converter' ? 'examples/converter/index.html' : 'kit/starter/tracker.html'), 'utf8')).replace(/<!--[\s\S]*?-->\s*/, '');
    if (which !== 'converter') { text = text.split('{{TOOL}}').join('Tracker').split('{{TABLES}}').join(JSON.stringify(SAMPLE, null, 1)); }
    await way(page, 'own');
    await bringCode(page, text);
  };
  const toUpload = async (page) => { if (await page.locator('.hub-focus').count()) { await page.click('#tables-later'); } if (await page.locator('#wz-next').isVisible()) { await page.click('#wz-next'); } };
  const openTool = async (page, tool, extra = '') => { await page.goto(SITE + 'tool.html?space=test-space&tool=' + tool + extra); };
  const twice = async (page, box, labelText) => {
    await page.click(box + ' button:text-is("' + labelText + '")');
    await page.click(box + ' button:text-is("Press again to confirm")');
  };
  // Asks the kit inside the tool, as the tool's own code would; returns the value or the refusal's sentence.
  const kit = (frame, code) => frame.evaluate((c) => new Function('return (' + c + ')')().then((v) => v === undefined ? 'done' : v, (e) => 'REFUSED: ' + e.message), code);

  try {
    const ita = await person('ita@test.dame', 'Ita Admin', true);
    const ray = await person('ray@test.dame', 'Ray Reader');
    const cat = await person('cat@test.dame', 'Cat Contributor');
    const edi = await person('edi@test.dame', 'Edi Editor');
    const app = await person('app@test.dame', 'App Approver');

    // --- the test space in one press
    await ita.page.goto(SITE + 'admin/it.html');
    await ita.page.waitForSelector('#body:not([hidden])');
    await ita.page.click('#test-make');
    await said(ita.page, 'The test space is made');
    check((await ita.page.locator('#spaces [data-space="test-space"]').count()) === 1 && !(await ita.page.locator('#test-make').isVisible()), T + 'the test space is made once, then it is a tile');
    await ita.page.click('#spaces [data-space="test-space"]');
    await ita.page.click('#space-win a:text-is("Open its admin page")');
    await ita.page.waitForSelector('#body:not([hidden])');
    check((await ita.page.textContent('#back')) === 'Back to IT admin' && /admin\/it\.html#spaces$/.test(await ita.page.getAttribute('#back', 'href')), T + 'opened from IT admin, the space admin page leads back to IT admin');
    check((await ita.page.locator('#tools [data-tool="converter"] .hub-ic-calc').count()) === 1, T + 'the test tools have picture icons');
    check((await ita.page.locator('#tools [data-tool]').count()) === 2 && /Converter/.test(await ita.page.textContent('#tools')) && /Tracker/.test(await ita.page.textContent('#tools')), T + 'it holds two empty tools: Converter and Tracker');
    for (const [who, level] of [[ray, 'read'], [cat, 'contribute'], [edi, 'edit'], [app, 'approve']]) {
      await mock.sql(`insert into core.tool_access (space, tool, user_id, level, added_by) values ('test-space', 'tracker', '${who.id}', '${level}', '${ita.id}'), ('test-space', 'converter', '${who.id}', 'read', '${ita.id}')`);
    }

    // --- sub tile 1: stand-alone, from a ready-made page
    await builder(ita.page, 'converter');
    check((await ita.page.locator('#go-ai, #go-own').count()) === 2 && (await ita.page.locator('#go-ready, #example').count()) === 0 && (await ita.page.locator('#wz-start .hub-choice').count()) === 2, T + 'the builder offers two ways; there is no ready-made page');
    await bring(ita.page, 'converter');
    await ita.page.waitForSelector('#up-report li.hub-ok');
    check(/The check passed: index\.html .*Next: upload/.test(await ita.page.textContent('#up-report')) && !(await ita.page.locator('#tables-need').isVisible()), T + 'stand-alone: the check passes and no table is asked for');
    await toUpload(ita.page); await ita.page.click('#up-send');
    await said(ita.page, 'Version 1 is uploaded');
    await twice(ita.page, '#ver-live-btn', 'Make live');
    await said(ita.page, 'Version 1 is live');
    mock.calls.length = 0;
    await openTool(ray.page, 'converter');
    let f = await sealed(ray.page, '#fields input');
    await f.fill('#fields input >> nth=0', '35.168525');
    check((await f.inputValue('#fields input >> nth=1')) === '10' && /Hello, Ray Reader/.test(await f.textContent('#hello')), T + 'stand-alone: a reader uses it (35.17 kW = 10 TR); nothing is saved');
    check(mock.calls.every((c) => !/dame_rows|dame_table/.test(c.path)), T + 'stand-alone: it never touched the data service');
    // --- day and night: the button of the bar, kept in this browser, followed by the tool
    const before = await f.evaluate(() => getComputedStyle(document.body).backgroundColor);
    await ray.page.click('.hub-theme');
    await f.waitForFunction(() => document.documentElement.getAttribute('data-theme') === 'night');
    const night = await f.evaluate(() => getComputedStyle(document.body).backgroundColor);
    check(before !== night && (await ray.page.evaluate(() => localStorage.getItem('dame.theme'))) === 'night' && (await f.inputValue('#fields input >> nth=0')) === '35.168525', T + 'the day and night button changes the site and the running tool; what was typed stays');
    await ray.page.reload();
    f = await sealed(ray.page, '#fields input');
    check((await ray.page.evaluate(() => document.documentElement.getAttribute('data-theme'))) === 'night' && (await f.evaluate(() => document.documentElement.getAttribute('data-theme'))) === 'night', T + 'the choice is kept: the page and the tool open in night again');
    await ray.page.click('.hub-theme');
    await f.waitForFunction(() => document.documentElement.getAttribute('data-theme') === 'day');
    await f.fill('#fields input >> nth=0', '35.168525');
    await shot(ray.page, '1-converter');
    check(await fits(ray.page), T + 'the stand-alone tool fits the screen');

    // --- sub tile 2: saves rows. The page says which tables it needs; the site makes them.
    await builder(ita.page, 'tracker');
    await bring(ita.page, 'tracker');
    await ita.page.waitForSelector('#tables-need:not([hidden])');
    const need = await ita.page.textContent('#tables-need');
    check(/One thing left/.test(await ita.page.textContent('#up-report')) && /New list bids \(team\): project text, capacity_kw number, due date, status choice \(open, won, lost\), lead person, notes longtext/.test(need), T + 'the site reads which table the page needs and lists it in plain words');
    check(await ita.page.locator('#up-send').isDisabled(), T + 'the page cannot be uploaded before its table exists');
    await shot(ita.page, '2-tables-needed');
    // The review window: the columns read from the page, and one more added before anything is made.
    await ita.page.waitForSelector('.hub-focus');
    const win = await ita.page.textContent('.hub-focus');
    check(/bids/.test(win) && /New list/.test(win) && /capacity_kw/.test(win) && /From your page/.test(win) && /The whole team: everyone with the tool sees all records/.test(win), T + 'after the check a window shows the table and the columns read from the page');
    await ita.page.fill('.hub-focus-add input >> nth=0', 'id');
    await ita.page.click('.hub-focus-add button');
    check(/already has id by itself/.test(await ita.page.textContent('.hub-focus .hub-warn')), T + 'a column name the site keeps for itself is refused in words');
    await ita.page.fill('.hub-focus-add input >> nth=0', 'Unit Price!');
    await ita.page.selectOption('.hub-focus-add select', 'number');
    await ita.page.click('.hub-focus-add button');
    await ita.page.waitForSelector('.hub-focus li:has-text("unit_price")');
    check(/unit_price\s*Number\s*Added by you/.test((await ita.page.textContent('.hub-focus li:has-text("unit_price")')).replace(/\s+/g, ' ')), T + 'a column is added in the window: "Unit Price!" becomes unit_price, a number');
    check((await mock.sql("select to_regclass('t_test_space__tracker.bids') is null as none")).rows[0].none, T + 'nothing is made in the database before the button is pressed');
    await shot(ita.page, '2b-review-window');
    await ita.page.click('#tables-go');
    await said(ita.page, 'The tables are made');
    check(/shows the added columns by itself/.test(await ita.page.textContent('#msg')) && !(await ita.page.locator('.hub-focus').count()) && !(await ita.page.locator('#cols-copy').isVisible()), T + 'a page that draws its form from its table list draws its form from the list, so no request for the AI is needed');
    check((await mock.sql("select count(*)::int as n from information_schema.columns where table_name = 'bids' and column_name = 'unit_price' and table_schema in ('t_test_space__tracker', 'p_test_space__tracker')")).rows[0].n === 2, T + 'the added column exists in the live table and in the preview copy');
    check(!(await ita.page.locator('#tables-need').isVisible()) && !(await ita.page.locator('#up-send').isDisabled()), T + 'one press makes the table; nobody typed SQL');
    check((await ita.page.locator('#data-tables [data-table="bids"] .hub-grid-head').count()) > 0 && /0 records saved/.test(await ita.page.textContent('[data-table="bids"]')), T + 'the Data section lists the new table with its columns');
    const made = await mock.sql("select (to_regclass('t_test_space__tracker.bids') is not null and to_regclass('p_test_space__tracker.bids') is not null) as both, (select relforcerowsecurity from pg_class where oid = to_regclass('t_test_space__tracker.bids')) as locked");
    check(made.rows[0].both && made.rows[0].locked, T + 'in the database: a live table and a preview copy, both locked');
    await toUpload(ita.page); await ita.page.click('#up-send');
    await said(ita.page, 'Version 1 is uploaded');

    // --- the preview has its own rows
    await openTool(ita.page, 'tracker', '&preview=1');
    f = await sealed(ita.page, '#form-card:not([hidden])');
    await f.fill('#fields input >> nth=0', 'Trial in preview');
    await f.click('#form-save');
    await f.waitForSelector('#body tr:has-text("Trial in preview")');
    check(/Ita Admin/.test(await f.textContent('#body')), T + 'in the preview a manager adds a row and sees who added it');
    const emptyRow = await kit(f, `Dame.table('bids').add({ project: 'Fields left empty', due: '', capacity_kw: '  ', status: '' })`);
    check(emptyRow.project === 'Fields left empty' && emptyRow.due === null && emptyRow.capacity_kw === null && emptyRow.status === null, T + 'a date, number or choice left empty on a form is saved as "no value", not refused');
    await kit(f, `Dame.table('bids').remove('${emptyRow.id}')`);
    await builder(ita.page, 'tracker');
    await bring(ita.page, 'tracker');
    await ita.page.waitForSelector('.hub-focus');
    const again = await ita.page.textContent('.hub-focus');
    check(/Already in the database/.test(again) && /In the database/.test(again) && /Nothing new to create/.test(await ita.page.textContent('#tables-go')), T + 'a page whose tables already exist still opens the window, to see the columns and add more');
    await ita.page.click('#tables-go');
    check((await ita.page.locator('.hub-focus').count()) === 0 && await ita.page.locator('#wz-next').isVisible(), T + 'with nothing new to create, the window closes and the upload is next');
    await builder(ita.page, 'tracker');
    check(/0 records saved/.test(await ita.page.textContent('[data-table="bids"]')) && (await mock.sql('select count(*)::int as n from p_test_space__tracker.bids')).rows[0].n === 1, T + 'the preview row is counted apart from the real rows');
    await twice(ita.page, '#ver-live-btn', 'Make live');
    await said(ita.page, 'Version 1 is live');

    // --- contribute: add, change own
    await openTool(cat.page, 'tracker');
    f = await sealed(cat.page, '#form-card:not([hidden])');
    check((await f.locator('#body tr').count()) === 0 && await f.locator('#empty').isVisible(), T + 'the live tool starts empty: the preview row is not there');
    await f.fill('#fields input >> nth=0', 'Alpha');
    await f.fill('#fields input[type=number]', '120.5');
    await f.fill('#fields input[type=date]', '2026-12-31');
    await f.selectOption('#fields select >> nth=0', 'open');
    await f.selectOption('#fields select >> nth=1', { label: 'Edi Editor' });
    await f.fill('#fields textarea', 'first row');
    await f.click('#form-save');
    await f.waitForSelector('#body tr:has-text("Alpha")');
    const alpha = await f.textContent('#body tr:has-text("Alpha")');
    check(/120\.5/.test(alpha) && /2026-12-31/.test(alpha) && /open/.test(alpha) && /Edi Editor/.test(alpha) && /Cat Contributor,/.test(alpha), T + 'a contributor adds a row: number, date, choice and person are saved and shown');
    await shot(cat.page, '3-tracker');
    check(await fits(cat.page), T + 'the tracker fits the screen');

    await openTool(edi.page, 'tracker');
    let fe = await sealed(edi.page, '#body tr:has-text("Alpha")');
    check(true, T + 'another person sees the same row at once: the rows are shared');
    await fe.fill('#fields input >> nth=0', 'Beta');
    await fe.click('#form-save');
    await fe.waitForSelector('#body tr:has-text("Beta")');

    await openTool(cat.page, 'tracker');
    f = await sealed(cat.page, '#body tr:has-text("Beta")');
    check((await f.locator('#body tr:has-text("Alpha") button:text-is("Change")').count()) === 1 && (await f.locator('#body tr:has-text("Beta") button').count()) === 0 && (await f.locator('#body button:text-is("Delete")').count()) === 0, T + 'a contributor may change his own row, not another\'s, and delete none');
    const betaId = (await mock.sql("select id from t_test_space__tracker.bids where project = 'Beta'")).rows[0].id;
    const alphaId = (await mock.sql("select id from t_test_space__tracker.bids where project = 'Alpha'")).rows[0].id;
    check(/your own rows only/.test(await kit(f, `Dame.table('bids').update('${betaId}', { project: 'Mine now' })`)), T + 'changing another person\'s row is refused by the database, not just hidden');
    check(/needs the level "approve"/.test(await kit(f, `Dame.table('bids').remove('${alphaId}')`)), T + 'deleting is refused for a contributor, even his own row');

    // --- edit: change anyone's
    await fe.click('#body tr:has-text("Alpha") button:text-is("Change")');
    await fe.selectOption('#fields select >> nth=0', 'won');
    await fe.click('#form-save');
    await fe.waitForSelector('#body tr:has-text("Alpha"):has-text("won")');
    check((await fe.locator('#body button:text-is("Delete")').count()) === 0, T + 'an editor changes another person\'s row; he cannot delete');

    // --- read: sees, cannot change
    await openTool(ray.page, 'tracker');
    f = await sealed(ray.page, '#body tr:has-text("Alpha")');
    check(!(await f.locator('#form-card').isVisible()) && (await f.locator('#body button').count()) === 0 && (await f.locator('#body tr').count()) === 2, T + 'a reader sees both rows and has no form and no buttons');
    check(/lets you read, not add/.test(await kit(f, `Dame.table('bids').add({ project: 'Sneak' })`)), T + 'adding is refused for a reader by the database');
    await f.fill('#find', 'beta');
    check((await f.locator('#body tr').count()) === 1 && /found of 2/.test(await f.textContent('#stats')), T + 'the list can be searched');
    const [csv] = await Promise.all([ray.page.waitForEvent('download', { timeout: 15000 }), f.click('#csv')]);
    const csvText = await readFile(await csv.path(), 'utf8');
    check(csv.suggestedFilename() === 'bids.csv' && /Alpha,120\.5,2026-12-31,won,Edi Editor,first row,,Cat Contributor/.test(csvText) && /unit_price/i.test(csvText.split('\n')[0].replace(/ /g, '_')), T + 'the list is saved as a file the person can open in Excel, with the column that was added in the window');

    // --- approve: delete
    await openTool(app.page, 'tracker');
    f = await sealed(app.page, '#body tr:has-text("Beta")');
    await f.click('#body tr:has-text("Beta") button:text-is("Delete")');
    check((await f.locator('#body tr').count()) === 2, T + 'one press on Delete changes nothing');
    await f.click('#body tr:has-text("Beta") button:text-is("Press again to delete")');
    await f.waitForFunction(() => document.querySelectorAll('#body tr').length === 1);
    check(true, T + 'an approver deletes a row with two presses');

    // --- what a tool's own code cannot do, asked through the kit like any tool would
    f = await sealed(cat.page, '#body tr');
    const tries = [
      ['a table name that is SQL', `Dame.table('bids; drop table core.profiles; --').list()`, /not valid/],
      ['a table of the platform', `Dame.table('profiles').list()`, /no table named profiles/],
      ['a filter on a column that does not exist', `Dame.table('bids').list({ where: { 'project = \\'x\\' or 1=1 --': 'x' } })`, /cannot be filtered/],
      ['a sort that is SQL', `Dame.table('bids').list({ sort: 'project; drop table core.profiles' })`, /cannot be sorted/],
      ['a value that does not fit', `Dame.table('bids').add({ status: 'maybe' })`, /must be one of: open, won, lost/],
      ['a column that does not exist', `Dame.table('bids').add({ nosuch: 1 })`, /no field named nosuch/],
      ['a row id that is not an id', `Dame.table('bids').get('1 or 1=1')`, /not found/]
    ];
    for (const [what, code, expect] of tries) {
      const got = await kit(f, code);
      check(/^REFUSED/.test(got) && expect.test(got), T + 'refused with a plain sentence: ' + what);
    }
    const spoof = await kit(f, `Dame.table('bids').add({ project: 'Spoof', owner: '${ita.id}', id: '${alphaId}', updated_by: '${ita.id}', created_at: '2001-01-01' })`);
    check(spoof.owner === cat.id && spoof.updated_by === cat.id && spoof.id !== alphaId && !/^2001/.test(spoof.created_at), T + 'a tool cannot set who owns a row, its id or its dates: the site sets them');
    const quote = await kit(f, `Dame.table('bids').list({ where: { project: "x' or '1'='1" } })`);
    check(Array.isArray(quote) && quote.length === 0, T + 'a value that looks like SQL is only a value');
    const people = await kit(f, 'Dame.people()');
    check(people.length === 5 && Object.keys(people[0]).sort().join(',') === 'id,name', T + 'the tool gets the names of the people who have it, and no email');
    check((await mock.sql('select count(*)::int as n from core.profiles')).rows[0].n === 5, T + 'the platform\'s own tables are untouched');

    // --- the Data part is for looking: nothing is made there; only what the live page does not use can go
    await builder(ita.page, 'converter');
    check(/This tool keeps nothing/.test(await ita.page.textContent('#data-empty')) && (await ita.page.locator('#data-empty[hidden]').count()) === 0 && (await ita.page.locator('#form-table, #tb-name').count()) === 0 && (await ita.page.locator('#data-how[hidden]').count()) === 1, T + 'a tool that saves nothing: Data says so and offers nothing to make');
    await builder(ita.page, 'tracker');
    await ita.page.evaluate(() => window.DameApi.rpc('dame_table_add_column', { p_space: 'test-space', p_tool: 'tracker', p_table: 'bids', p_column: { name: 'spare', type: 'text' } }));
    await builder(ita.page, 'tracker');
    await ita.page.waitForSelector('[data-table="bids"] .hub-grid-head');
    const heads = async (name) => (await ita.page.locator('[data-table="' + name + '"] .hub-grid-head').allTextContents());
    const fieldWin = async (name, field) => { await ita.page.click('[data-table="' + name + '"] .hub-grid-head[data-field="' + field + '"]'); await ita.page.waitForSelector('#field-win'); };
    const saveField = async (said_) => { await ita.page.click('#field-win button:text-is("Save")'); await said(ita.page, said_); };
    check((await ita.page.locator('#form-table, #tb-name, button:text-is("+ Column")').count()) === 0, T + 'no table and no column can be made on the Data part');
    const sheet = await ita.page.textContent('[data-table="bids"]');
    check(!/capacity_kw|unit_price|Used by|in the preview|Text \(short\)/.test(sheet) && (await ita.page.locator('.hub-grid-letters, #grid-site').count()) === 0 && (await heads('bids')).includes('Capacity kw'), T + 'the sheet speaks the words people see: no field id, no kind, no letters, no preview count, no site columns');
    check(/Some text/.test(await ita.page.textContent('[data-table="bids"] .hub-grid tbody')) && (await ita.page.locator('[data-table="bids"] .hub-grid tbody tr').count()) === 2 && !(await ita.page.textContent('[data-table="bids"] .hub-grid')).includes('Trial in preview'), T + 'the sheet shows two made-up lines and never a saved row');
    // A field the live page uses: Hidden is offered, Delete is not.
    await fieldWin('bids', 'project');
    check((await ita.page.locator('#field-win .hub-delete').count()) === 0 && /cannot be deleted\. Tick Hidden/.test(await ita.page.textContent('#field-win')), T + 'a field the live page uses offers Hidden, not Delete');
    await ita.page.click('#field-win-close');
    check(/live page uses the field project/.test((await ita.page.evaluate(() => window.DameApi.rpc('dame_table_retire_column', { p_space: 'test-space', p_tool: 'tracker', p_table: 'bids', p_column: 'project' }).then(() => 'done', (e) => e.message)))), T + 'the database itself refuses to retire a field the live page uses');
    check((await ita.page.locator('[data-table="bids"] [data-retire]').count()) === 0, T + 'a table the live page uses cannot be taken out');
    // A field the page no longer uses: delete for good from its window, after its name is typed.
    await mock.sql("update t_test_space__tracker.bids set spare = 'kept value' where true");
    await fieldWin('bids', 'spare');
    check(await ita.page.locator('#field-win .hub-delete button').isDisabled(), T + 'deleting a field the page does not use is locked until its name is typed');
    await ita.page.fill('#field-win .hub-delete input', 'spare');
    check(await ita.page.locator('#field-win .hub-delete button').isDisabled(), T + 'a name typed wrongly does not unlock it (the name on screen is "Spare")');
    await ita.page.fill('#field-win .hub-delete input', 'Spare');
    await ita.page.click('#field-win .hub-delete button');
    await said(ita.page, 'Spare is deleted');
    check(!(await heads('bids')).includes('Spare') && (await mock.sql("select count(*)::int as n from information_schema.columns where table_name = 'bids' and column_name = 'spare' and table_schema in ('t_test_space__tracker', 'p_test_space__tracker')")).rows[0].n === 0, T + 'the field is gone from the sheet, the live table and the preview copy');
    // A field taken out earlier (a roll back or an older delivery can leave one): listed, brought back with its values.
    await ita.page.evaluate(() => window.DameApi.rpc('dame_table_add_column', { p_space: 'test-space', p_tool: 'tracker', p_table: 'bids', p_column: { name: 'spare2', type: 'text' } }));
    await mock.sql("update t_test_space__tracker.bids set spare2 = 'kept value' where true");
    await ita.page.evaluate(() => window.DameApi.rpc('dame_table_retire_column', { p_space: 'test-space', p_tool: 'tracker', p_table: 'bids', p_column: 'spare2' }));
    await builder(ita.page, 'tracker');
    await ita.page.waitForSelector('[data-retired="bids"]');
    await ita.page.click('[data-retired="bids"] summary');
    check(/Spare2/.test(await ita.page.textContent('[data-retired="bids"]')) && !(await heads('bids')).includes('Spare2'), T + 'a field taken out earlier is listed apart, not on the sheet');
    await openTool(cat.page, 'tracker');
    f = await sealed(cat.page, '#form-card:not([hidden])');
    check(!(await kit(f, "Dame.table('bids').list()")).some((r) => 'spare2' in r) && !(await kit(f, "Dame.fields('bids')")).some((x) => x.name === 'spare2'), T + 'the tool does not get a field taken out');
    await ita.page.click('[data-retired="bids"] button:text-is("Bring back")');
    await said(ita.page, 'Spare2 is back');
    check((await heads('bids')).includes('Spare2') && (await kit(f, "Dame.table('bids').list()")).some((r) => r.spare2 === 'kept value'), T + 'brought back, it has its values again');
    await fieldWin('bids', 'spare2');
    await ita.page.fill('#field-win .hub-delete input', 'Spare2');
    await ita.page.click('#field-win .hub-delete button');
    await said(ita.page, 'Spare2 is deleted');
    // A table no page uses (made here straight through the site's function, as an older delivery could): it can be taken out, not deleted.
    await ita.page.evaluate(() => window.DameApi.rpc('dame_table_create', { p_space: 'test-space', p_tool: 'tracker', p_name: 'prices', p_sharing: 'reference', p_columns: [{ name: 'item', type: 'text' }, { name: 'unit', type: 'choice', choices: ['each', 'metre'] }] }));
    await builder(ita.page, 'tracker');
    await ita.page.waitForSelector('[data-table="prices"] [data-retire]');
    check(/Prices/.test(await ita.page.textContent('[data-table="prices"] h3')) && /Bids/.test(await ita.page.textContent('[data-table="bids"] h3')) && (await ita.page.locator('[data-table="prices"] .hub-delete').count()) === 0, T + 'with two tables each has its name; a table the live page does not use can be taken out, not deleted');
    // --- field settings on the site: a name, the order, required, hidden; the tool follows without a new page
    check((await ita.page.locator('[data-table="bids"] .hub-warn').count()) === 0, T + 'a page that follows the settings gets no warning');
    await fieldWin('bids', 'project');
    await ita.page.fill('#field-win label:has-text("Name on screen") input', 'Project name');
    await ita.page.fill('#field-win label:has-text("Line of help") input', 'As written in the enquiry');
    await saveField('Saved: Project name');
    await fieldWin('bids', 'capacity_kw');
    await ita.page.check('#field-win label:has-text("Must be filled in") input');
    await saveField('Saved: Capacity kw');
    await fieldWin('bids', 'notes');
    await ita.page.check('#field-win label:has-text("Hidden") input');
    await saveField('Saved: Notes');
    await fieldWin('bids', 'status');
    check(/Place 4 of 7/.test(await ita.page.textContent('#field-win')), T + 'the window says where the field stands');
    for (let i = 0; i < 3; i += 1) { await ita.page.click('#field-win button:text-is("Move left")'); }
    check(/Place 1 of 7/.test(await ita.page.textContent('#field-win')) && await ita.page.locator('#field-win button:text-is("Move left")').isDisabled(), T + 'Move left goes to the first column and stops there');
    await ita.page.fill('#field-win label:has-text("The choices") input', 'open, won, lost, on hold');
    await saveField('Saved: Status');
    await fieldWin('bids', 'lead');
    await ita.page.check('#field-win label:has-text("Must be filled in") input');
    await ita.page.check('#field-win label:has-text("Hidden") input');
    check(!(await ita.page.isChecked('#field-win label:has-text("Must be filled in") input')), T + 'hidden and required exclude each other on the page');
    await ita.page.click('#field-win-close');
    check((await heads('bids'))[0] === 'Status' && /Must be filled in/.test(await ita.page.textContent('[data-table="bids"] th:has([data-field="capacity_kw"])')) && /Hidden/.test(await ita.page.textContent('[data-table="bids"] th:has([data-field="notes"])')), T + 'the sheet shows the new order and marks required and hidden fields');
    await openTool(cat.page, 'tracker');
    f = await sealed(cat.page, '#form-card:not([hidden])');
    const heads2 = (await f.locator('#head th').allTextContents()).join('|');
    check(/^Status\|Project name\|Capacity kw\|Due\|Lead\|Unit price\|Added by/.test(heads2) && !/Notes/.test(heads2), T + 'the live tool follows at once, with no new page: new name, new order, the hidden field gone (' + heads2 + ')');
    check(/As written in the enquiry/.test(await f.textContent('#fields')) && /Capacity kw \(required\)/.test(await f.textContent('#fields')) && (await f.locator('#fields select option:text-is("on hold")').count()) === 1, T + 'the form shows the help line, marks the required field and has the new choice');
    check(/Fill in "Capacity kw"/.test(await kit(f, "Dame.table('bids').add({ project: 'No capacity' })")), T + 'the database refuses a record without the required field, whatever the page does');
    check((await kit(f, "Dame.table('bids').add({ project: 'With capacity', capacity_kw: 5, notes: 'kept though hidden', status: 'on hold' })")).notes === 'kept though hidden', T + 'a hidden field is still stored; the new choice is accepted');
    const viaKit = await kit(f, "Dame.fields('bids')");
    check(viaKit[0].name === 'status' && viaKit[1].label === 'Project name' && viaKit.find((x) => x.name === 'notes').hidden === true && viaKit.find((x) => x.name === 'capacity_kw').required === true && viaKit.find((x) => x.name === 'due').label === 'Due', T + 'Dame.fields gives the tool the fields as the site holds them, every label filled in');
    check(/^REFUSED/.test(await kit(f, "Dame.fields('nope')")) && /^REFUSED/.test(await kit(f, "Dame.fields('core.profiles')")), T + 'Dame.fields names only a table of this tool');
    // --- renaming in the database is no longer on screen (the name on screen is), but stays in the
    // database for older pages: values stay, the old name still answers, the live tool goes on.
    await builder(ita.page, 'tracker');
    check((await ita.page.locator('button:text-is("Rename in the database"), button:has-text("Give up the old name")').count()) === 0, T + 'the Data part offers no rename in the database');
    await ita.page.evaluate(() => window.DameApi.rpc('dame_table_rename_column', { p_space: 'test-space', p_tool: 'tracker', p_table: 'bids', p_column: 'unit_price', p_new: 'price_each' }));
    await builder(ita.page, 'tracker');
    await ita.page.waitForSelector('[data-table="bids"] .hub-grid-head');
    check((await heads('bids')).includes('Price each') && !/price_each|unit_price/.test(await ita.page.textContent('[data-table="bids"]')), T + 'after a rename the sheet shows the name on screen, never the ids');
    await fieldWin('bids', 'price_each');
    check((await ita.page.locator('#field-win .hub-delete').count()) === 0, T + 'the renamed field still counts as used by the live page, which knows it by its old name');
    await ita.page.click('#field-win-close');
    await openTool(cat.page, 'tracker');
    f = await sealed(cat.page, '#form-card:not([hidden])');
    check(/Price each/.test((await f.locator('#head th').allTextContents()).join('|')), T + 'the live tool, which draws its fields from the site, shows the new name with no new page');
    const oldWay = await kit(f, "Dame.table('bids').add({ project: 'Old name page', capacity_kw: 2, unit_price: 7 })");
    check(oldWay.price_each === 7 && oldWay.unit_price === 7, T + 'a page that still says unit_price saves and reads as before');
    // --- two people on one record: the second save on a stale view is refused, nothing is lost silently
    await openTool(edi.page, 'tracker');
    const sEdi = await sealed(edi.page, '#form-card:not([hidden])');
    await openTool(app.page, 'tracker');
    const sApp = await sealed(app.page, '#form-card:not([hidden])');
    const shared = (await kit(sEdi, "Dame.table('bids').list()")).find((r) => r.project === 'Old name page');
    await kit(sApp, "Dame.table('bids').list()");
    const save1 = await kit(sEdi, `Dame.table('bids').update('${shared.id}', { capacity_kw: 11 })`);
    check(save1.capacity_kw === 11, T + 'the first of two people saves his change');
    const save2 = await kit(sApp, `Dame.table('bids').update('${shared.id}', { project: 'Overwritten?' })`);
    check(/^REFUSED/.test(save2) && /Edi Editor changed this record after you opened it/.test(save2), T + 'the second, who still looks at the old record, is refused and told who changed it (' + String(save2).slice(0, 60) + ')');
    const afterRefusal = await kit(sApp, `Dame.table('bids').get('${shared.id}')`);
    check(afterRefusal.project === 'Old name page' && afterRefusal.capacity_kw === 11, T + 'nothing of the refused save was written');
    const save3 = await kit(sApp, `Dame.table('bids').update('${shared.id}', { project: 'On top, knowingly' })`);
    check(save3.project === 'On top, knowingly' && save3.capacity_kw === 11, T + 'after looking at the record again, the save goes through and keeps the other change');
    check((await kit(sEdi, `Dame.table('bids').update('${shared.id}', { capacity_kw: 12 })`.replace('12', '12'))).toString().startsWith('REFUSED'), T + 'and now the first person is the one with the old view');
    // The starter tool tells the person what happened and keeps what he typed.
    await kit(sEdi, "Dame.table('bids').list()");
    await openTool(edi.page, 'tracker');
    const sEdi2 = await sealed(edi.page, '#body tr:has-text("On top, knowingly")');
    await sEdi2.click('#body tr:has-text("On top, knowingly") button:text-is("Change")');
    await kit(sApp, `Dame.table('bids').update('${shared.id}', { capacity_kw: 99 })`);
    await sEdi2.fill('#fields label:has-text("Project name") input', 'Typed by Edi');
    await sEdi2.click('#form-save');
    await sEdi2.waitForSelector('#form-note:has-text("Press")');
    check(/changed this record after you opened it/.test(await sEdi2.textContent('#form-note')) && (await sEdi2.inputValue('#fields label:has-text("Project name") input')) === 'Typed by Edi' && /99/.test(await sEdi2.textContent('#body tr:has-text("On top, knowingly")')), T + 'the tool says who changed the record, shows their version in the list and keeps what was typed');
    await sEdi2.click('#form-save');
    await sEdi2.waitForSelector('#body tr:has-text("Typed by Edi")');
    check(true, T + 'a second press of Save, made knowingly, puts the change on top');

    // --- the saved records, for the people who look after the tool: look, sort, open one, export as CSV
    await mock.sql("insert into t_test_space__tracker.bids (owner, updated_by, project, capacity_kw) values ('" + cat.id + "', '" + cat.id + "', '=HYPERLINK(\"http://evil.test\")', 1)");
    await builder(ita.page, 'tracker');
    const rb = '[data-records="bids"] ';
    const rw = '#records-win ';
    check(await ita.page.locator(rb + 'button:text-is("Show the saved records")').count() === 1 && (await ita.page.locator('#records-win').count()) === 0, T + 'the saved records are not fetched until asked for');
    const viewsBefore = (await mock.sql("select count(*)::int as n from core.audit where action = 'data.viewed'")).rows[0].n;
    await ita.page.click('#part-data');
    await ita.page.click(rb + 'button:text-is("Show the saved records")');
    await ita.page.waitForSelector(rw + '.hub-records-grid tbody tr');
    const winBox = await ita.page.locator('#records-win').boundingBox();
    check(winBox.width >= width - 40 && winBox.height >= height - 40, T + 'the records open in a window of their own that takes the whole screen (' + Math.round(winBox.width) + ' x ' + Math.round(winBox.height) + ')');
    const gridText = await ita.page.textContent(rw + '.hub-records-grid');
    check(/Typed by Edi/.test(gridText) && /Cat Contributor/.test(gridText) && /Project name/.test(gridText) && /Added by/.test(gridText) && /Last changed/.test(gridText), T + 'the grid shows the real records with the names on screen, who added each and when it was changed');
    check((await mock.sql("select count(*)::int as n from core.audit where action = 'data.viewed'")).rows[0].n === viewsBefore + 1, T + 'the look is written to the audit, once');
    check((await ita.page.locator(rw + '.hub-records-grid input, ' + rw + '.hub-records-grid select').count()) === 0, T + 'the grid is for looking: nothing in it can be changed');
    await ita.page.click(rw + 'button[aria-label="Sort by Capacity kw"]');
    await ita.page.waitForSelector(rw + 'button[aria-label="Sort by Capacity kw"]:has-text("▲")');
    const firstCap = await ita.page.textContent(rw + '.hub-records-grid tbody tr >> nth=0');
    await ita.page.click(rw + 'button[aria-label="Sort by Capacity kw"]');
    await ita.page.waitForSelector(rw + 'button[aria-label="Sort by Capacity kw"]:has-text("▼")');
    check(firstCap !== await ita.page.textContent(rw + '.hub-records-grid tbody tr >> nth=0'), T + 'a press on a column name sorts, a second press turns the order');
    await ita.page.fill(rw + 'input[type=search]', 'typed by edi');
    check((await ita.page.locator(rw + '.hub-records-grid tbody tr').count()) === 1, T + 'the search narrows what is shown');
    await ita.page.click(rw + '.hub-records-grid tbody tr');
    await ita.page.waitForSelector('#record-win');
    check(/Typed by Edi/.test(await ita.page.textContent('#record-win')) && /Last changed by/.test(await ita.page.textContent('#record-win')) && /changed and deleted in the tool itself/.test(await ita.page.textContent('#record-win')) && (await ita.page.locator('#record-win input').count()) === 0, T + 'a record opens with every value and who changed it last, to look at');
    await shot(ita.page, '6-record');
    await ita.page.click('#record-win-close');
    await ita.page.fill(rw + 'input[type=search]', '');
    await shot(ita.page, '6-records');
    check(await fits(ita.page), T + 'the Data part with the records fits the screen');
    const recDl = ita.page.waitForEvent('download');
    await ita.page.click(rw + 'button:text-is("Export as CSV")');
    const recFile = await recDl;
    const recCsv = await readFile(await recFile.path(), 'utf8');
    const recLines = recCsv.replace(/^﻿/, '').split('\r\n');
    const liveCount = (await mock.sql('select count(*)::int as n from t_test_space__tracker.bids')).rows[0].n;
    check(/^tracker-bids-\d{4}-\d{2}-\d{2}\.csv$/.test(recFile.suggestedFilename()) && recLines.length === liveCount + 1 && /^Status,Project name,/.test(recLines[0]) && /Added by,Added on,Last changed by,Last changed on,Record number$/.test(recLines[0]), T + 'Export as CSV gives every record (' + liveCount + ') with the names on screen as the head line');
    check(recCsv.includes("'=HYPERLINK") && !/\r\n=HYPERLINK|,=HYPERLINK/.test(recCsv) && /Typed by Edi/.test(recCsv) && /Edi Editor/.test(recCsv), T + 'a value that a spreadsheet would run as a formula is exported as plain text');
    check((await mock.sql("select count(*)::int as n from core.audit where action = 'data.exported' and detail ->> 'table' = 'bids' and detail ->> 'records' = '" + liveCount + "'")).rows[0].n === 1 && /in the audit under your name/.test(await ita.page.textContent('#records-win-msg')), T + 'the export is written to the audit with the number of records, and the page says so');
    await ita.page.click('#records-win-close');
    check((await ita.page.locator('#records-win').count()) === 0 && await ita.page.locator(rb + 'button:text-is("Show the saved records")').isVisible(), T + 'Close brings the Data part back');
    // A checklist kept in one "structured data" field: read as words on screen, one column per tick in the file.
    await ita.page.evaluate(() => window.DameApi.rpc('dame_table_create', { p_space: 'test-space', p_tool: 'tracker', p_name: 'checks', p_sharing: 'team', p_columns: [{ name: 'project', type: 'text' }, { name: 'items', type: 'json' }] }));
    await mock.sql("insert into t_test_space__tracker.checks (owner, updated_by, project, items) values ('" + cat.id + "', '" + cat.id + "', 'P1', '{\"c1\":true,\"c2\":true,\"c3\":false}'), ('" + cat.id + "', '" + cat.id + "', 'P2', '{\"c1\":false,\"c2\":true,\"c3\":false,\"c4\":true}')");
    await builder(ita.page, 'tracker');
    await ita.page.click('#part-data');
    await ita.page.click('[data-records="checks"] button:text-is("Show the saved records")');
    await ita.page.waitForSelector(rw + '.hub-records-grid tbody tr');
    check(/2 of 3 yes: c1 Yes, c2 Yes, c3 No/.test(await ita.page.textContent(rw + '.hub-records-grid')) && !/\{"c1"/.test(await ita.page.textContent(rw + '.hub-records-grid')), T + 'a checklist kept in one structured field is shown as words, not as code');
    await ita.page.click(rw + '.hub-records-grid tbody tr:has-text("P1")');
    await ita.page.waitForSelector('#record-win');
    check(/Items: c3\s*No/.test((await ita.page.textContent('#record-win')).replace(/\s+/g, ' ')), T + 'opened, each tick has its own line');
    await ita.page.click('#record-win-close');
    const chkDl = ita.page.waitForEvent('download');
    await ita.page.click(rw + 'button:text-is("Export as CSV")');
    const chkCsv = (await readFile(await (await chkDl).path(), 'utf8')).replace(/^﻿/, '').split('\r\n');
    check(/^Project,Items: c1,Items: c2,Items: c3,Items: c4,Added by/.test(chkCsv[0]) && chkCsv.some((l) => /^P1,Yes,Yes,No,,/.test(l)) && chkCsv.some((l) => /^P2,No,Yes,No,Yes,/.test(l)), T + 'the export gives one column per tick: ' + chkCsv[0].slice(0, 60));
    await ita.page.click('#records-win-close');
    await ita.page.evaluate(async () => {
      await window.DameApi.rpc('dame_table_retire', { p_space: 'test-space', p_tool: 'tracker', p_table: 'checks' });
      await window.DameApi.rpc('dame_table_drop', { p_space: 'test-space', p_tool: 'tracker', p_table: 'checks', p_confirm: 'checks' });
    });
    // A table where each person sees only his own records stays closed to managers; it can be opened only while it is empty.
    await ita.page.evaluate(async () => {
      await window.DameApi.rpc('dame_table_create', { p_space: 'test-space', p_tool: 'tracker', p_name: 'memos', p_sharing: 'private', p_columns: [{ name: 'memo', type: 'text' }] });
      await window.DameApi.rpc('dame_table_create', { p_space: 'test-space', p_tool: 'tracker', p_name: 'drafts', p_sharing: 'private', p_columns: [{ name: 'draft', type: 'text' }] });
    });
    await mock.sql("insert into t_test_space__tracker.memos (owner, updated_by, memo) values ('" + cat.id + "', '" + cat.id + "', 'for my eyes only')");
    await builder(ita.page, 'tracker');
    await ita.page.click('#part-data');
    await ita.page.waitForSelector('[data-records="memos"]');
    const memoBox = await ita.page.textContent('[data-records="memos"]');
    check(/not shown to the people who look after the tool/.test(memoBox) && /cannot be opened now/.test(memoBox) && (await ita.page.locator('[data-records="memos"] button').count()) === 0, T + 'a private table with records shows nothing to the manager and cannot be opened afterwards');
    const sneak = await ita.page.evaluate(() => window.DameApi.rpc('dame_data_rows', { p_space: 'test-space', p_tool: 'tracker', p_table: 'memos' }).then(() => 'READ', (e) => e.message));
    check(/each person sees only his own records/.test(sneak), T + 'asked directly, the database refuses too, also for an IT admin (' + sneak.slice(0, 50) + ')');
    // A tool that copies what its user can see into a shared table: it can (it is his own data, in his
    // own tool), but only his own, and every copy carries his name, set by the database, not by the tool.
    await mock.sql("insert into t_test_space__tracker.memos (owner, updated_by, memo) values ('" + edi.id + "', '" + edi.id + "', 'edi keeps this')");
    await openTool(cat.page, 'tracker');
    f = await sealed(cat.page, '#body tr');
    const copied = await kit(f, `Dame.table('memos').list({ limit: 1000 }).then((rows) => Promise.all(rows.map((r) => Dame.table('bids').add({ project: 'COPY ' + r.memo, capacity_kw: 1 }))))`);
    check(Array.isArray(copied) && copied.length === 1 && copied[0].project === 'COPY for my eyes only' && copied[0].owner === cat.id && copied[0].updated_by === cat.id,
      T + 'a tool that copies private records into a shared table gets only its own user\'s records, and each copy is marked as his' + (Array.isArray(copied) ? '' : ' -> ' + String(copied).slice(0, 120)));
    await openTool(edi.page, 'tracker');
    fe = await sealed(edi.page, '#body tr');
    const ediMemos = await kit(fe, `Dame.table('memos').list({ limit: 1000 })`);
    const ediCopies = await kit(fe, `Dame.table('bids').list({ where: { project: 'COPY for my eyes only' } })`);
    check(Array.isArray(ediMemos) && ediMemos.length === 1 && ediMemos[0].memo === 'edi keeps this' && Array.isArray(ediCopies) && ediCopies.length === 1 && ediCopies[0].owner === cat.id,
      T + 'another person still sees only his own private records; the copy shows whose data it was');
    await mock.sql("delete from t_test_space__tracker.bids where project like 'COPY %'");
    await mock.sql("delete from t_test_space__tracker.memos where owner = '" + edi.id + "'");

    await ita.page.click('[data-records="drafts"] [data-report="drafts"]');
    await ita.page.click('[data-records="drafts"] [data-report="drafts"]');
    await said(ita.page, 'can now see and export the records of drafts');
    check(await ita.page.locator('[data-records="drafts"] [data-export="drafts"]').count() === 1, T + 'an empty private table can be opened to managers, after two presses; then it has the export');
    await ita.page.evaluate(async () => {
      for (const name of ['memos', 'drafts']) {
        await window.DameApi.rpc('dame_table_retire', { p_space: 'test-space', p_tool: 'tracker', p_table: name });
        await window.DameApi.rpc('dame_table_drop', { p_space: 'test-space', p_tool: 'tracker', p_table: name, p_confirm: name });
      }
    });

    // --- "Improve this tool": the site asks about the work and does what it can without the AI
    await builder(ita.page, 'converter');
    check(await ita.page.locator('#go-imp').isVisible() && /Or replace its page/.test(await ita.page.textContent('#wz-start-title')), T + 'a built tool offers "Improve this tool" first');
    await ita.page.click('#go-imp');
    await ita.page.click('#wz-next');
    check(/Choose one of the three answers/.test(await ita.page.textContent('#msg')), T + 'the first question must be answered');
    await ita.page.check('#imp-new');
    await ita.page.click('#wz-next');
    check(/keeps nothing yet/.test(await ita.page.textContent('#msg')) && await ita.page.locator('#imp-1').isVisible(), T + 'a tool that keeps nothing has no place for a new field, and is told the way');
    await builder(ita.page, 'tracker');
    await ita.page.click('#go-imp');
    await ita.page.check('#imp-existing');
    await ita.page.click('#wz-next');
    check((await ita.page.getAttribute('#part-data', 'aria-selected')) === 'true' && /Press a column.s name to change what people see/.test(await ita.page.textContent('#msg')), T + 'changing a field that is there leads straight to Data: no questions, no AI');
    await builder(ita.page, 'tracker');
    await ita.page.click('#go-imp');
    await ita.page.check('#imp-new');
    await ita.page.click('#wz-next');
    await ita.page.click('#wz-next');
    check(/Say what the new information is called/.test(await ita.page.textContent('#msg')), T + 'a new field needs a name');
    await ita.page.fill('#imp-label', 'Project');
    await ita.page.click('#wz-next');
    check(/already has a field called "Project"/.test(await ita.page.textContent('#msg')), T + 'a name the tool already has is refused before anything is made');
    await ita.page.fill('#imp-label', 'Site Visit Date');
    await ita.page.selectOption('#imp-type', 'date');
    await ita.page.fill('#imp-help', 'The day of the last visit');
    await ita.page.click('#wz-next');
    const planText = await ita.page.textContent('#imp-plan');
    check(/new field "Site Visit Date" \(date\) is added in bids/.test(planText) && /shows in its form and list by itself/.test(planText) && /No AI and no upload are needed/.test(planText) && !(await ita.page.locator('#wz-next').isVisible()), T + 'the site decides: this tool draws its fields from the site, so the plan needs no AI and no upload');
    check((await mock.sql("select count(*)::int as n from information_schema.columns where table_name = 'bids' and column_name = 'site_visit_date'")).rows[0].n === 0, T + 'nothing is made before Apply');
    await shot(ita.page, '5-improve-plan');
    await ita.page.click('#imp-apply');
    await said(ita.page, 'People see it the next time they open the tool');
    check(await ita.page.locator('#imp-open').isVisible() && !(await ita.page.locator('#imp-apply').isVisible()) && /Nothing to upload/.test(await ita.page.textContent('#imp-plan')), T + 'after Apply it says so and offers to open the tool');
    await openTool(cat.page, 'tracker');
    f = await sealed(cat.page, '#form-card:not([hidden])');
    check(/Site Visit Date/.test((await f.locator('#head th').allTextContents()).join('|')) && /The day of the last visit/.test(await f.textContent('#fields')) && (await f.locator('#fields input[type=date]').count()) === 2, T + 'the live tool shows the new field at once, with its help line: no AI, no upload, no new version');
    check((await kit(f, "Dame.table('bids').add({ project: 'Visited', capacity_kw: 1, site_visit_date: '2026-12-02' })")).site_visit_date === '2026-12-02', T + 'and saves into it');
    // A change in how the tool works: the instructions carry the change and the page as it is now.
    await builder(ita.page, 'tracker');
    await ita.page.click('#go-imp');
    await ita.page.check('#imp-how-pick');
    await ita.page.click('#wz-next');
    await ita.page.click('#wz-next');
    check(/Say in a sentence or two what should change/.test(await ita.page.textContent('#msg')), T + 'a change must be described');
    await ita.page.fill('#imp-brief', 'Show the total capacity of all open bids above the list.');
    await ita.page.click('#wz-next');
    check(!(await ita.page.locator('#wz-next').isVisible()) && await ita.page.locator('#imp-attach').isHidden(), T + 'the AI step has no Next until the instructions are taken');
    const impDl = ita.page.waitForEvent('download');
    await ita.page.click('#imp-save');
    const impText = await readFile(await (await impDl).path(), 'utf8');
    check(/total capacity of all open bids/.test(impText.split('## Part 2.')[0]) && /Part 3\. The tool as it is now/.test(impText) && /Download as CSV/.test(impText.split('Part 3. The tool as it is now')[1]) && /my own work for my company/.test(impText) && /Dame\.fields/.test(impText), T + 'the instructions hold the change, the rules and the tool\'s page as it runs today');
    check(!impText.includes(MOCK) && !(REAL_KEY && impText.includes(REAL_KEY)) && !/test\.dame|supabase\.co/.test(impText) && !/\{\{[A-Z]+\}\}/.test(impText) && impText.length < 40000, T + 'and no address, key or person, and no unfilled gap (' + impText.length + ' characters)');
    await ita.page.click('#wz-next');
    check(await ita.page.locator('#pick').isVisible() && /Bring the AI's page/.test(await ita.page.textContent('#bring-title')), T + 'then the AI\'s page is brought and checked like any other');
    await builder(ita.page, 'tracker');
    await ita.page.waitForSelector('[data-table="prices"] [data-retire]');
    await shot(ita.page, '4-data');
    check(await fits(ita.page), T + 'the builder with the Data section fits the screen');
    await way(ita.page, 'ai');
    await ita.page.fill('#brief', 'Keep a list of site visits with date, customer segment and outcome.');
    await ita.page.click('#wz-next');
    await ita.page.check('#need-data');
    await ita.page.check('#share-report');
    check(/managers for reports/.test(await ita.page.textContent('#share-box')) && /The tool says so to everyone/.test(await ita.page.textContent('#share-box')), T + 'when a tool is made, "each person his own, and the managers for reports" is one of the answers');
    await ita.page.click('#wz-next');
    await ita.page.click('#wz-next');
    await ita.page.click('#kit-copy');
    const kitText = await ita.page.evaluate(() => navigator.clipboard.readText());
    check(/works like any app/.test(kitText) && /t\.update\(row\.id/.test(kitText) && /Asked for here: `private`/.test(kitText) && /"report": true/.test(kitText) && /can also see and export them/.test(kitText) && /Dame\.fields\('bids'\)/.test(kitText) && /id="dame-guide"/.test(kitText) && kitText.length < 16000 && /my own work for my company/.test(kitText), T + 'a tool that keeps records: the instructions say it must work like any app (list, open, change), give the sharing that was chosen, the fields from the site and the guide, say whose work it is, and stay short (' + kitText.length + ' characters)');
    check(/id="dame-tables"/.test(kitText) && /Dame\.table\('bids'\)/.test(kitText) && /already has these tables.*bids \(team\).*prices \(reference\)/.test(kitText) && !/saves nothing/.test(kitText), T + 'the starter kit teaches the AI the tables, and names the ones this tool already has');
    await ita.page.click('[data-table="prices"] [data-retire]');
    await ita.page.click('[data-table="prices"] [data-retire]');
    await said(ita.page, 'Prices is taken out');
    check(/Taken out/.test(await ita.page.textContent('[data-table="prices"] h3')) && await ita.page.locator('[data-table="prices"] .hub-delete button').isDisabled(), T + 'a table taken out is kept and shown so; deleting it for good is locked until its name is typed');
    await ita.page.click('[data-table="prices"] button:text-is("Bring back")');
    await said(ita.page, 'Prices is back');
    await ita.page.click('[data-table="prices"] [data-retire]');
    await ita.page.click('[data-table="prices"] [data-retire]');
    await said(ita.page, 'Prices is taken out');
    await ita.page.fill('[data-table="prices"] .hub-delete input', 'Prices');
    await ita.page.click('[data-table="prices"] .hub-delete button');
    await said(ita.page, 'Prices and its records are deleted');
    check((await ita.page.locator('[data-table="prices"]').count()) === 0, T + 'a retired table is deleted for good after its name is typed');

    // --- a page that needs a retired field again: the build flow brings it back, with its values
    const lean = JSON.parse(JSON.stringify(SAMPLE)); delete lean.tables.bids.columns.notes; delete lean.tables.bids.columns.lead;
    const trackerText = (await readFile(join(ROOT, 'kit/starter/tracker.html'), 'utf8')).replace(/<!--[\s\S]*?-->\s*/, '').split('{{TOOL}}').join('Tracker');
    await builder(ita.page, 'tracker');
    await way(ita.page, 'own');
    await bringCode(ita.page, trackerText.split('{{TABLES}}').join(JSON.stringify(lean, null, 1)));
    await ita.page.waitForSelector('#verdict.is-ok');
    await toUpload(ita.page); await ita.page.click('#up-send');
    await ita.page.waitForSelector('#after-upload:not([hidden])');
    await ita.page.click('#after-live button'); await ita.page.click('#after-live button');
    await said(ita.page, 'is live');
    const retireLead = await ita.page.evaluate(() => window.DameApi.rpc('dame_table_retire_column', { p_space: 'test-space', p_tool: 'tracker', p_table: 'bids', p_column: 'lead' }).then(() => 'done', (e) => e.message));
    check(retireLead === 'done', T + 'once a version that no longer uses a field is live, the field can be retired (' + retireLead + ')');
    await builder(ita.page, 'tracker');
    await bring(ita.page, 'tracker');
    await ita.page.waitForSelector('#tables-need:not([hidden])');
    check(/Brought back: the field lead of bids, taken out earlier/.test(await ita.page.textContent('#tables-need')) && await ita.page.locator('#up-send').isDisabled(), T + 'a page that needs a retired field again is told it will be brought back, before the upload');
    await ita.page.click('#tables-go');
    await said(ita.page, 'The tables are made');
    check((await mock.sql("select (c ? 'retired') as r from core.tool_tables t, jsonb_array_elements(t.columns) c where t.space = 'test-space' and t.tool = 'tracker' and t.name = 'bids' and c ->> 'name' = 'lead'")).rows[0].r === false, T + 'and it is back after one press');

    // --- health at a glance: for IT the whole site, for the space its tools
    await ita.page.goto(SITE + 'admin/it.html');
    await ita.page.waitForSelector('#health .hub-verdict');
    check((await ita.page.getAttribute('#part-health', 'aria-selected')) === 'true', T + 'the IT admin page opens on Health');
    const siteHealth = await ita.page.textContent('#health');
    check(/Checked/.test(siteHealth) && /security check/.test(siteHealth) && /Clean/.test(siteHealth) && /tools live/.test(siteHealth) && /Test space/.test(siteHealth) && /one IT admin/.test(siteHealth), T + 'it shows the verdict, the numbers, a clean security check, the spaces and what is good to know');
    check(!/kept value|Typed by Edi|@test\.dame/.test(siteHealth), T + 'no saved value and no email is on the health page');
    await shot(ita.page, '7-health-site');
    check(await fits(ita.page), T + 'the site\'s health fits the screen');
    await mock.sql("update core.space_quotas set max_rows = 100, rows_used = 100 where space = 'test-space'");
    await mock.sql("insert into core.profiles (id, email, name, status) values ('00000000-0000-4000-8000-00000000aaaa', 'wait@test.dame', 'Wanda Waiting', 'pending')");
    await ita.page.click('#health-again');
    await ita.page.waitForSelector('#health .hub-verdict.is-bad');
    const badHealth = await ita.page.textContent('#health');
    check(/Something stops people from working/.test(badHealth) && /Test space: All 100 records of this space are used/.test(badHealth) && /1 person waits for approval/.test(badHealth) && /People are stopped/.test(badHealth), T + 'a full space and a person waiting are named first, in words, with a way there');
    await ita.page.click('#health tr:has-text("Test space") a:text-is("Open")');
    await ita.page.waitForSelector('#health .hub-verdict');
    check(/admin\/space\.html\?space=test-space#health$/.test(ita.page.url()) && (await ita.page.getAttribute('#part-health', 'aria-selected')) === 'true', T + 'Open leads to that space\'s own health');
    const spaceHealth = await ita.page.textContent('#health');
    check(/All 100 records of this space are used/.test(spaceHealth) && /Tracker/.test(spaceHealth) && /Converter/.test(spaceHealth) && /Live, version/.test(spaceHealth) && /keeps nothing/.test(spaceHealth), T + 'the space\'s health lists its tools with their state and records, and says what stops people');
    await shot(ita.page, '7-health-space');
    check(await fits(ita.page), T + 'the space\'s health fits the screen');
    const notIt = await cat.page.evaluate(() => window.DameApi.rpc('dame_health_site', {}).then(() => 'READ', (e) => e.code));
    const notAdmin = await cat.page.evaluate(() => window.DameApi.rpc('dame_health_space', { p_space: 'test-space' }).then(() => 'READ', (e) => e.code));
    check(notIt === 'not_allowed' && notAdmin === 'not_allowed', T + 'a member reads neither the site\'s health nor the space\'s (' + notIt + ', ' + notAdmin + ')');
    await mock.sql("update core.space_quotas set max_rows = null where space = 'test-space'");
    await mock.sql("delete from core.profiles where id = '00000000-0000-4000-8000-00000000aaaa'");

    // --- deleting the tool takes its tables with it
    await ita.page.goto(SITE + 'admin/space.html?space=test-space');
    await ita.page.waitForSelector('#body:not([hidden])');
    await ita.page.click('#tools [data-tool="tracker"]');
    await ita.page.fill('#tool-win .hub-delete input', 'Tracker');
    await ita.page.click('#tool-win .hub-delete button.hub-danger');
    await said(ita.page, 'Tracker is deleted');
    const gone = await mock.sql("select to_regnamespace('t_test_space__tracker') is null and to_regnamespace('p_test_space__tracker') is null as gone");
    check(gone.rows[0].gone, T + 'deleting the tool deletes its tables and rows');
    check((await mock.sql('select count(*)::int as n from core.security_check()')).rows[0].n === 0, T + 'the security check finds nothing after all of this');

    check(problems.length === 0, T + 'no page error, blocked load or dialog' + (problems.length ? ' -> ' + problems.slice(0, 4).join(' | ') : ''));
  } catch (err) {
    check(false, label + ': the test stopped: ' + String(err).split('\n').slice(0, 3).join(' ') + (problems.length ? ' | ' + problems.slice(0, 4).join(' | ') : ''));
  } finally {
    await browser.close();
    site.close();
    mock.server.close();
  }
}

await run(1280, 800, 'desktop');
await run(390, 844, 'phone');
console.log(failed ? '\n' + failed + ' check(s) FAILED' : '\nAll checks passed');
process.exit(failed ? 1 : 0);
