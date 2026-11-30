/*
 * tests/browser/journey.mjs - the journey of a normal user (review step R7),
 * in a real browser at desktop width and at 390 px. A department admin who
 * is not IT adds a tool, builds it, changes its fields and its page and
 * rolls back; an ordinary member uses it and meets the errors. Every step
 * notes what the screen said, word for word, into a report that
 * docs/JOURNEY.md is written from.
 * Serves: the review's "end-to-end user journey validation".
 * Must not change: the pages are used exactly as they are in the repo; a
 * person is moved only by what a person can press, except where the comment
 * says a step is set up behind the scenes.
 * Report: JOURNEY_OUT=/tmp/journey node tests/browser/journey.mjs
 *
 * Needs once:  npm install --no-save @electric-sql/pglite playwright-core
 * Run:         node tests/browser/journey.mjs       (exit code 0 = all passed)
 */
import { readFile, mkdir, writeFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { follow } from './parts.mjs';
import { start } from '../../tools/serve.mjs';
import { startMock, KEY } from './mock-supabase.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SHOTS = process.env.SHOTS || '';
const SITE_PORT = 8181;
const MOCK_PORT = 8182;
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
  const notes = [];   // { scenario, step, saw }: what the screen said, for the write-up
  const note = (scenario, step, saw) => { notes.push({ scenario, step, saw: String(saw || '').replace(/\s+/g, ' ').trim().slice(0, 600) }); };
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
  const builder = async (page, tool) => { await page.goto(SITE + 'admin/tool.html?space=applied&tool=' + tool); await page.waitForSelector('#body:not([hidden])'); };
  // The builder is a guide with one step on screen: these do what a person does to get to a step.
  const way = async (page, which) => { if (await page.locator('#wz-restart').isVisible()) { await page.click('#wz-restart'); } await page.click('#go-' + which); };
  // Brings one of the repo's example pages as "a page I already have": pasted and checked, as a person would.
  const SAMPLE = { dame: 1, tables: { bids: { sharing: 'team', columns: { project: 'text', capacity_kw: 'number', due: 'date', status: { choice: ['open', 'won', 'lost'] }, lead: 'person', notes: 'longtext' } } } };
  const bring = async (page, which) => {
    let text = (await readFile(join(ROOT, which === 'converter' ? 'examples/converter/index.html' : 'kit/starter/tracker.html'), 'utf8')).replace(/<!--[\s\S]*?-->\s*/, '');
    if (which !== 'converter') { text = text.split('{{TOOL}}').join('Tracker').split('{{TABLES}}').join(JSON.stringify(SAMPLE, null, 1)); }
    await way(page, 'own');
    await page.click('#bring-paste summary');
    await page.fill('#code', text);
    await page.click('#code-check');
  };
  const toUpload = async (page) => { if (await page.locator('.hub-focus').count()) { await page.click('#tables-later'); } if (await page.locator('#wz-next').isVisible()) { await page.click('#wz-next'); } };
  const openTool = async (page, tool, extra = '') => { await page.goto(SITE + 'tool.html?space=applied&tool=' + tool + extra); };
  const twice = async (page, box, labelText) => {
    await page.click(box + ' button:text-is("' + labelText + '")');
    await page.click(box + ' button:text-is("Press again to confirm")');
  };
  // Asks the kit inside the tool, as the tool's own code would; returns the value or the refusal's sentence.
  const kit = (frame, code) => frame.evaluate((c) => new Function('return (' + c + ')')().then((v) => v === undefined ? 'done' : v, (e) => 'REFUSED: ' + e.message), code);

  try {
    const ita = await person('ita@test.dame', 'Ita Admin', true);
    const dana = await person('dana@test.dame', 'Dana Dept');     // admin of the space, not IT, not a developer
    const uma = await person('uma@test.dame', 'Uma User');        // a member
    const rao = await person('rao@test.dame', 'Rao Reader');      // a member who may only read
    // Behind the scenes (IT's part, not the journey): the space, its admin, its members.
    await ita.page.evaluate(async (ids) => {
      await window.DameApi.rpc('dame_space_create', { p_id: 'applied', p_name: 'Applied', p_description: 'The Applied team', p_admin: ids.dana });
      await window.DameApi.rpc('dame_space_member_add', { p_space: 'applied', p_user: ids.uma });
      await window.DameApi.rpc('dame_space_member_add', { p_space: 'applied', p_user: ids.rao });
    }, { dana: dana.id, uma: uma.id, rao: rao.id });
    const page = dana.page;
    const tracker = (await readFile(join(ROOT, 'kit/starter/tracker.html'), 'utf8')).replace(/<!--[\s\S]*?-->\s*/, '').split('{{TOOL}}').join('Selection log');
    const withTables = (cols) => tracker.split('{{TABLES}}').join(JSON.stringify({ dame: 1, tables: { selections: { sharing: 'team', columns: cols } } }, null, 1));
    const V1 = { project: 'text', model: 'text', capacity_kw: 'number', selected_on: 'date' };
    const paste = async (code) => { await page.click('#bring-paste summary'); await page.fill('#code', code); await page.click('#code-check'); await page.waitForSelector('#verdict.is-ok, #verdict.is-bad'); };
    const goLive = async () => {
      await page.click('#wz-next'); await page.click('#up-send');
      await page.waitForSelector('#after-upload:not([hidden])');
      const after = await page.textContent('#after-upload');
      await page.click('#after-live button'); await page.click('#after-live button');
      await page.waitForSelector('#msg.hub-ok:has-text("is live")');
      return after;
    };

    // ================================================================ A. Tool integration
    await page.goto(SITE + 'admin/space.html?space=applied');
    await page.waitForSelector('#body:not([hidden])');
    await page.click('#tool-add');
    note('A1 add a tool', 'the form', await page.textContent('#form-tool'));
    await page.fill('#tl-name', 'Selection log');
    await page.check('#tl-open');
    await page.selectOption('#tl-level', 'contribute');
    await shot(page, 'A1-add-tool');
    await page.click('#form-tool button[type=submit]');
    await page.waitForURL(/admin\/tool\.html/);
    await page.waitForSelector('#body:not([hidden])');
    note('A1 add a tool', 'lands on', (await page.textContent('#msg')) + ' || ' + (await page.textContent('#ver-state')) + ' || ' + (await page.textContent('#wz-start')));
    check(/selection-log/.test(page.url()) && await page.locator('#go-ai').isVisible() && !(await page.locator('#go-imp').isVisible()), T + 'A1 a new tool lands on its Build part with two ways to start, and no "Improve" yet');
    check(await fits(page), T + 'A1 the Build part fits the screen');

    await uma.page.goto(SITE + 'tool.html?space=applied&tool=selection-log');
    await uma.page.waitForSelector('#notbuilt:not([hidden])');
    note('A2 a member opens it too early', 'sees', await uma.page.textContent('#notbuilt'));
    check(/being prepared/.test(await uma.page.textContent('#notbuilt')) && !(await uma.page.locator('#notbuilt-go').isVisible()), T + 'A2 a member who opens it before it is built is told it is being prepared, with no way into the builder');

    // A3 configure: from nothing, the four questions, then the AI's page (here: the site's own tracker) comes back
    await page.click('#go-ai');
    note('A3 build', 'question 1', await page.textContent('#step-1'));
    await page.fill('#brief', 'Engineers log each unit selection: project, model, capacity and the day. They find it again later and correct it.');
    await page.click('#wz-next');
    note('A3 build', 'question 2', await page.textContent('#step-data'));
    await page.check('#need-data');
    await page.click('#wz-next');
    note('A3 build', 'question 3', await page.textContent('#step-files'));
    await page.click('#wz-next');
    note('A3 build', 'ready for the AI', await page.textContent('#step-2'));
    await shot(page, 'A3-ready-for-ai');
    const dl = page.waitForEvent('download');
    await page.click('#kit-save');
    const kitFile = await readFile(await (await dl).path(), 'utf8');
    note('A3 build', 'the AI instructions', kitFile.length + ' characters; starts: ' + kitFile.slice(0, 200));
    await page.click('#wz-next');
    note('A3 build', 'bring the page', await page.textContent('#step-3'));
    await paste(withTables(V1));
    note('A3 build', 'the check', (await page.textContent('#verdict')) + ' || window: ' + (await page.locator('.hub-focus').count() ? await page.textContent('.hub-focus') : '(no window)'));
    await shot(page, 'A3-tables-window');
    check(await page.locator('.hub-focus').count() === 1, T + 'A3 a page that keeps records opens the window with its tables before anything is made');
    await page.click('#tables-go');
    await page.waitForSelector('#msg.hub-ok');
    note('A3 build', 'tables made', await page.textContent('#msg'));
    const after1 = await goLive();
    note('A3 build', 'after the upload', after1 + ' || ' + (await page.textContent('#msg')));
    check(/Guide tab/.test(after1), T + 'A3 the guide inside the page went to the Guide tab');

    // A4 execute and view results
    await uma.page.goto(SITE + 'tool.html?space=applied&tool=selection-log');
    let f = await sealed(uma.page, '#form-card:not([hidden])');
    note('A4 use', 'the tool, empty', await f.textContent('main'));
    await shot(uma.page, 'A4-tool-empty');
    await f.fill('#fields label:has-text("Project") input', 'Tower A');
    await f.fill('#fields label:has-text("Model") input', 'EWAD-390');
    await f.fill('#fields label:has-text("Capacity kw") input', '390');
    await f.click('#form-save');
    await f.waitForSelector('#body tr:has-text("Tower A")');
    note('A4 use', 'after saving', await f.textContent('#body'));
    await uma.page.reload();
    f = await sealed(uma.page, '#body tr:has-text("Tower A")');
    check(true, T + 'A4 a member saves a record and finds it again after closing and opening the tool');
    await uma.page.click('.hub-info');
    await uma.page.waitForSelector('.hub-sheet');
    note('A4 use', 'the information button', await uma.page.textContent('.hub-sheet'));
    check(/Fill in the form and press Add/.test(await uma.page.textContent('.hub-sheet')) && /What is saved/.test(await uma.page.textContent('.hub-sheet')), T + 'A4 the information button shows the guide the page brought and what is saved');
    await uma.page.keyboard.press('Escape');
    check(await fits(uma.page), T + 'A4 the tool fits the screen');

    // ================================================================ B. Database changes
    await builder(page, 'selection-log');
    note('B0 a built tool', 'the Build part', (await page.textContent('#imp-start')) + ' || ' + (await page.textContent('#wz-start')));
    // B1 add a field
    await page.click('#go-imp');
    note('B1 add a field', 'the question', await page.textContent('#imp-1'));
    await page.check('#imp-new');
    await page.click('#wz-next');
    note('B1 add a field', 'the form', await page.textContent('#imp-field'));
    await page.fill('#imp-label', 'Refrigerant');
    await page.selectOption('#imp-type', 'choice');
    await page.fill('#imp-choices', 'R32, R410A, R134a');
    await page.click('#wz-next');
    note('B1 add a field', 'the plan', await page.textContent('#imp-plan'));
    await shot(page, 'B1-plan');
    await page.click('#imp-apply');
    await page.waitForSelector('#msg.hub-ok');
    note('B1 add a field', 'applied', (await page.textContent('#msg')) + ' || ' + (await page.textContent('#imp-plan')));
    await uma.page.reload();
    f = await sealed(uma.page, '#form-card:not([hidden])');
    check(/Refrigerant/.test((await f.locator('#head th').allTextContents()).join('|')), T + 'B1 the member sees the new field without any upload');

    // B2 rename a field
    await builder(page, 'selection-log');
    await page.click('#go-imp');
    await page.check('#imp-existing');
    await page.click('#wz-next');
    note('B2 rename a field', 'where the site sends her', (await page.textContent('#msg')) + ' || tab: ' + (await page.getAttribute('#part-data', 'aria-selected')));
    await page.waitForSelector('[data-table="selections"] .hub-grid-used');
    note('B2 rename a field', 'the Data part', await page.textContent('[data-table="selections"]'));
    await shot(page, 'B2-data');
    await page.click('[data-fields="selections"] summary');
    note('B2 rename a field', 'one field under Fields', await page.textContent('[data-fields="selections"] [data-field="model"]'));
    await page.click('[data-fields="selections"] [data-field="model"] button:text-is("Rename in the database")');
    note('B2 rename a field', 'the rename box', await page.textContent('[data-fields="selections"] [data-field="model"] .hub-rename-form'));
    await page.fill('[data-fields="selections"] [data-field="model"] .hub-rename-form input', 'Unit model');
    await page.click('[data-fields="selections"] [data-field="model"] .hub-rename-form button:text-is("Rename")');
    await page.waitForSelector('#msg.hub-ok');
    note('B2 rename a field', 'renamed', await page.textContent('#msg'));
    await shot(page, 'B2-fields');
    await uma.page.reload();
    f = await sealed(uma.page, '#body tr:has-text("EWAD-390")');
    check(/Unit model/.test((await f.locator('#head th').allTextContents()).join('|')), T + 'B2 after the rename the member still sees the value, under the new name');

    // B3 remove a field: she wants to stop keeping "selected_on"
    await builder(page, 'selection-log');
    await page.click('#part-data');
    await page.waitForSelector('[data-table="selections"] .hub-grid-used');
    const xs = await page.locator('[data-table="selections"] .hub-grid-x').count();
    note('B3 remove a field', 'what Data offers for a field the page uses', 'retire buttons on used fields: ' + xs + ' || ' + (await page.textContent('#data-how')) + ' || ' + (await page.textContent('[data-table="selections"] .hub-grid-names')));
    const tryRetire = await page.evaluate(() => window.DameApi.rpc('dame_table_retire_column', { p_space: 'applied', p_tool: 'selection-log', p_table: 'selections', p_column: 'selected_on' }).then(() => 'done', (e) => e.message));
    note('B3 remove a field', 'the database, asked directly', tryRetire);
    check(/live page uses the field/.test(tryRetire), T + 'B3 a field the live page uses cannot be retired');
    // The way that works at once: hide it.
    await page.click('[data-fields="selections"] summary');
    await page.check('[data-fields="selections"] [data-field="selected_on"] input[type=checkbox] >> nth=1');
    await page.click('[data-fields="selections"] button:text-is("Save the fields of selections")');
    await page.waitForSelector('#msg.hub-ok');
    note('B3 remove a field', 'hidden instead', await page.textContent('#msg'));
    await uma.page.reload();
    f = await sealed(uma.page, '#form-card:not([hidden])');
    check(!/Selected on/.test((await f.locator('#head th').allTextContents()).join('|')), T + 'B3 hiding takes the field off the member\'s screen at once');

    // B4 change a field's type: capacity_kw from number to text
    note('B4 change a type', 'what Fields says about the kind', await page.textContent('[data-fields="selections"] [data-field="capacity_kw"]'));
    note('B4 change a type', 'the whole Fields box, first lines', (await page.textContent('[data-fields="selections"] .hub-more-body')).slice(0, 400));
    check(/kind of a field .* cannot be changed/.test(await page.textContent('[data-fields="selections"] .hub-more-body')) && /tick Hidden/.test(await page.textContent('#data-how')), T + 'B3/B4 the Data part says what to do with a field that is in use, and that a kind cannot be changed');

    // ================================================================ C. Application updates
    // C1 upload an updated page (one more field, declared by the page)
    await builder(page, 'selection-log');
    await page.click('#go-own');
    await paste(withTables({ project: 'text', unit_model: 'text', capacity_kw: 'number', selected_on: 'date', refrigerant: { choice: ['R32', 'R410A', 'R134a'] }, remarks: 'longtext' }));
    note('C1 upload an updated page', 'the check', (await page.textContent('#verdict')) + ' || ' + (await page.textContent('#tables-need')) + ' || window: ' + (await page.locator('.hub-focus').count() ? (await page.textContent('.hub-focus')).slice(0, 500) : '(none)'));
    await shot(page, 'C1-change-plan');
    await page.click('#tables-go');
    await page.waitForSelector('#msg.hub-ok');
    const after2 = await goLive();
    note('C1 upload an updated page', 'after', after2 + ' || ' + (await page.textContent('#msg')) + ' || ' + (await page.textContent('#ver-state')));
    // C2 replace it with a page made elsewhere
    await builder(page, 'selection-log');
    await page.click('#go-own');
    await page.setInputFiles('#up-files', [{ name: 'my old log.html', mimeType: 'text/html', buffer: Buffer.from('<html><head><style>body{font-family:Arial;background:#eef}</style></head><body><header>Log</header><h1>Selection log</h1><input id="p"><button onclick="localStorage.setItem(\'p\', document.getElementById(\'p\').value); alert(\'saved\')">Save</button></body></html>') }]);
    await page.waitForSelector('#verdict.is-bad');
    note('C2 replace with a page made elsewhere', 'the verdict', (await page.textContent('#verdict')) + ' || ' + (await page.textContent('#fix-box')) + ' || ' + (await page.textContent('#report-sum')));
    await shot(page, 'C2-refused');
    check((await page.locator('#step-4 .hub-verdict:visible, #step-4 .hub-warn:visible').count()) === 1 && await fits(page), T + 'C2 a page made elsewhere gets one red line and three steps, and fits the screen');
    await page.click('#report-sum');
    note('C2 replace with a page made elsewhere', 'the points, opened', await page.textContent('#up-report'));
    // C3 restore the previous version
    await builder(page, 'selection-log');
    note('C3 roll back', 'the versions list', await page.textContent('#versions'));
    await page.click('#versions button:text-is("Roll back to this")');
    await page.click('#versions button:text-is("Press again to confirm")');
    await page.waitForSelector('#msg.hub-ok');
    note('C3 roll back', 'rolled back', (await page.textContent('#msg')) + ' || ' + (await page.textContent('#ver-state')));
    await shot(page, 'C3-versions');
    await uma.page.reload();
    f = await sealed(uma.page, '#body tr:has-text("EWAD-390")');
    check(true, T + 'C3 after the roll back the member\'s tool works and still shows the saved record');
    await page.click('#versions button:text-is("Make live")');
    await page.click('#versions button:text-is("Press again to confirm")');
    await page.waitForSelector('#msg.hub-ok');

    // ================================================================ D. Errors
    // D1 a page that saves into a table it never lists ("missing mapping")
    await builder(page, 'selection-log');
    await page.click('#go-own');
    await paste('<main class="dame-page"><div class="dame-head"><h1>Orders</h1></div><button class="dame-btn" id="s" type="button">Save an order</button><p class="dame-note" id="out"></p></main><script>var t = Dame.table("orders"); document.getElementById("s").onclick = function () { t.add({ what: "x" }).then(function () { return t.list(); }).then(function () {}, function (e) { document.getElementById("out").textContent = e.message; }); t.update; };</scr' + 'ipt>');
    note('D1 a table the page never lists', 'the check', (await page.textContent('#verdict')) + ' || ' + (await page.textContent('#up-report')));
    check(/with one warning/.test(await page.textContent('#verdict')) && /saving there will not work/.test(await page.textContent('#verdict')), T + 'D1 a page that saves into a table it never lists is told so in the headline, before the upload');
    await shot(page, 'D1-undeclared');
    // D2 a tool that sends a field the table does not have; D3 a table that is not there; D4 a level too low
    await uma.page.reload();
    f = await sealed(uma.page, '#form-card:not([hidden])');
    note('D2 an invalid field', 'the site answers the tool', await kit(f, "Dame.table('selections').add({ project: 'X', colour: 'blue' })"));
    note('D2 a value that does not fit', 'the site answers the tool', await kit(f, "Dame.table('selections').add({ project: 'X', capacity_kw: 'a lot' })"));
    note('D3 a table that is not there', 'the site answers the tool', await kit(f, "Dame.table('orders').list()"));
    await rao.page.goto(SITE + 'admin/tool.html?space=applied&tool=selection-log');
    await rao.page.waitForSelector('#msg:not([hidden])');
    note('D4 permission', 'a member opens the tool admin page', await rao.page.textContent('#msg'));
    await ita.page.evaluate((id) => window.DameApi.rpc('dame_tool_update', { p_space: 'applied', p_tool: 'selection-log', p_name: 'Selection log', p_description: '', p_icon: '', p_colour: '', p_open_to_space: true, p_open_level: 'read' }).catch(() => null), rao.id);
    await rao.page.goto(SITE + 'tool.html?space=applied&tool=selection-log');
    const fr = await sealed(rao.page, '#list-title');
    note('D4 permission', 'a reader in the tool', 'form shown: ' + (await fr.locator('#form-card:not([hidden])').count()) + ' || tries to add: ' + (await kit(fr, "Dame.table('selections').add({ project: 'Sneak' })")));
    await shot(rao.page, 'D4-reader');
    // D5 a tool whose own code fails ("broken workflow")
    await builder(page, 'selection-log');
    await page.click('#go-own');
    await paste('<main class="dame-page"><div class="dame-head"><h1>Broken</h1></div><button class="dame-btn" id="go" type="button">Calculate</button></main><script>document.getElementById("go").onclick = function () { totals.compute(); };</scr' + 'ipt>');
    await goLive();
    await uma.page.reload();
    const fb = await sealed(uma.page, '#go');
    await fb.click('#go');
    await uma.page.waitForSelector('#oops:not([hidden])');
    note('D5 a tool whose code fails', 'what the member sees', await uma.page.textContent('#oops'));
    await shot(uma.page, 'D5-member');
    await page.goto(SITE + 'tool.html?space=applied&tool=selection-log');
    const fb2 = await sealed(page, '#go');
    await fb2.click('#go');
    await page.waitForSelector('#oops:not([hidden])');
    note('D5 a tool whose code fails', 'what the admin sees', await page.textContent('#oops'));
    check(!/totals/.test(await uma.page.textContent('#oops')) && /totals is not defined/.test(await page.textContent('#oops')) && /roll back to the version before/.test(await page.textContent('#oops')), T + 'D5 a member is told to tell the manager; the manager gets the error and a request for the AI');
    // The way out: roll back.
    await builder(page, 'selection-log');
    await page.click('#versions tr:has-text("' + 2 + '") button:text-is("Roll back to this")').catch(() => null);
    note('D5 a tool whose code fails', 'the way out', await page.textContent('#versions'));

    if (process.env.JOURNEY_OUT) { await mkdir(process.env.JOURNEY_OUT, { recursive: true }); await writeFile(join(process.env.JOURNEY_OUT, label + '.json'), JSON.stringify(notes, null, 1)); }
    // The tool of D5 is broken on purpose: its own error is expected, anything else is not.
    for (let i = problems.length - 1; i >= 0; i -= 1) { if (/totals is not defined/.test(problems[i])) { problems.splice(i, 1); } }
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
