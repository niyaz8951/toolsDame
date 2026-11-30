/*
 * tests/browser/shares.mjs - a tool shared with a second space, in a real
 * browser, at desktop width and at 390 px: the admin of the tool's space
 * shares it from the tool's window, the people of the other space see the
 * tile and work on the same rows, the level is changed, the other admin takes
 * the tile out, the share is ended; and the hub without Relay.
 * Serves: contract 2 (Structure: one tool, one address, one database) and 3
 * (Access: the database decides).
 * Must not change: it uses the pages exactly as they are in the repo; only the
 * database address is pointed at the stand-in.
 *
 * Needs once:  npm install --no-save @electric-sql/pglite playwright-core
 * Run:         node tests/browser/shares.mjs      (exit code 0 = all passed)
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
const SITE_PORT = 8181;
const MOCK_PORT = 8182;
const SITE = 'http://127.0.0.1:' + SITE_PORT + '/toolsDame/';
const MOCK = 'http://127.0.0.1:' + MOCK_PORT;
const REAL = ((await readFile(join(ROOT, 'kit/v1/config.js'), 'utf8')).match(/supabaseUrl:\s*'([^']*)'/) || [])[1];
const REAL_KEY = ((await readFile(join(ROOT, 'kit/v1/config.js'), 'utf8')).match(/publishableKey:\s*'([^']*)'/) || [])[1];
const PW = 'Correct-Horse-42';
const EVIL = 'Plans <img src=x onerror=alert(1)>';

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

  async function person(who) {
    const ctx = await browser.newContext({ viewport: { width, height } });
    const page = await ctx.newPage();
    page.on('console', (m) => {
      if (m.type() === 'error' && !/Failed to load resource.*(40[013]|422)/.test(m.text())) { problems.push(m.text()); }
    });
    page.on('pageerror', (e) => problems.push(String(e)));
    page.on('dialog', (d) => { problems.push('dialog opened: ' + d.message()); d.dismiss(); });
    await page.goto(SITE);
    await page.waitForSelector('#panel-signin:not([hidden])');
    await page.fill('#si-email', who);
    await page.fill('#si-password', PW);
    await page.click('#form-signin button[type=submit]');
    await page.waitForURL(SITE + 'hub.html');
    await page.waitForSelector('#main:not([hidden])');
    return page;
  }
  const fits = async (page) => (await page.evaluate(() => document.documentElement.scrollWidth)) <= width;
  const shot = async (page, name) => {
    if (SHOTS) { await mkdir(SHOTS, { recursive: true }); await page.screenshot({ path: join(SHOTS, label + '-' + name + '.png'), fullPage: true }); }
  };
  async function twice(page, selector) {
    await page.click(selector);
    await page.click(selector);
  }
  const call = (page, name, args) => page.evaluate(([n, a]) => window.DameApi.rpc(n, a).then(() => 'ALLOWED', (e) => e.code), [name, args || {}]);
  async function open(page, address, ready) {
    await page.goto(SITE + address);
    await page.waitForSelector('#body:not([hidden])');
    await page.waitForSelector(ready);
  }
  const text = async (page, selector) => { await page.part(selector); return page.textContent(selector); };

  try {
    await mock.addUser('ada@work.test', 'Ada IT', PW, true);
    const beaId = await mock.addUser('bea@work.test', 'Bea Sales Admin', PW);
    const calId = await mock.addUser('cal@work.test', 'Cal Sales', PW);
    const danId = await mock.addUser('dan@work.test', 'Dan Factory Admin', PW);
    const eveId = await mock.addUser('eve@work.test', 'Eve Factory', PW);
    const finId = await mock.addUser('fin@work.test', 'Fin Finance', PW);
    const adaId = (await mock.sql("select id::text as id from core.profiles where email = 'ada@work.test'")).rows[0].id;
    await mock.sql("insert into core.spaces (id, name, created_by) values ('sales', 'Sales', '" + adaId + "'), ('factory', 'Factory', '" + adaId + "'), ('finance', 'Finance', '" + adaId + "')");
    await mock.sql("insert into core.space_admins (space, user_id, added_by) values ('sales', '" + beaId + "', '" + adaId + "'), ('factory', '" + danId + "', '" + adaId + "')");
    await mock.sql("insert into core.space_members (space, user_id, added_by) values ('sales', '" + calId + "', '" + adaId + "'), ('factory', '" + eveId + "', '" + adaId + "'), ('finance', '" + finId + "', '" + adaId + "')");
    await mock.sql("insert into core.tools (space, id, name, description, open_to_space, open_level, created_by) values ('sales', 'planner', '" + EVIL + "', 'Tasks of the week', true, 'contribute', '" + adaId + "'), ('sales', 'private-tool', 'Sales only', '', true, 'read', '" + adaId + "'), ('factory', 'line', 'Line check', '', true, 'read', '" + adaId + "')");
    const rows = (page) => page.evaluate(() => window.DameApi.rpc('dame_rows_list', { p_space: 'sales', p_tool: 'planner', p_table: 'tasks' }).then((r) => r.map((x) => x.task).sort().join(','), (e) => e.code));
    const add = (page, task) => call(page, 'dame_rows_add', { p_space: 'sales', p_tool: 'planner', p_table: 'tasks', p_row: { task } });
    async function space(page, id) {
      await page.goto(SITE + 'space.html?space=' + id);
      await page.waitForSelector('#main:not([hidden])');
      await page.waitForFunction(() => document.querySelector('#tools .hub-tile') || !document.querySelector('#empty').hidden || !document.querySelector('#msg').hidden);
    }

    // ------------------------------------------------ the hub without Relay
    const bea = await person('bea@work.test');
    check((await bea.locator('#work-part, #chain-part, a[href*="relay"]').count()) === 0 && (await bea.locator('#short-part').count()) === 1 && /Sales/.test(await bea.textContent('#spaces')), T + 'the hub shows shortcuts and spaces; no My work, no chain, no link to Relay');
    check((await (await bea.request.get(SITE + 'relay.html')).status()) === 404, T + 'relay.html is gone');
    check(await fits(bea), T + 'the hub fits the screen');
    await shot(bea, '1-hub');

    // ------------------------------------------------ before the share
    check((await call(bea, 'dame_table_create', { p_space: 'sales', p_tool: 'planner', p_name: 'tasks', p_sharing: 'team', p_columns: [{ name: 'task', type: 'text' }] })) === 'ALLOWED', T + 'the Sales admin makes a table');
    const cal = await person('cal@work.test');
    check((await add(cal, 'from Sales')) === 'ALLOWED', T + 'a Sales member adds a row');
    const eve = await person('eve@work.test');
    await space(eve, 'factory');
    check((await eve.locator('#tools .hub-tile').count()) === 1 && (await rows(eve)) === 'not_allowed', T + 'before: Factory has its own tool only and cannot read the planner');

    // ------------------------------------------------ the Sales admin shares the tool
    await open(bea, 'admin/space.html?space=sales', '#tools [data-tool="planner"]');
    check(await bea.locator('#shared-in-block').isHidden(), T + 'nothing is shown in Sales from other spaces yet');
    await bea.click('#tools [data-tool="planner"]');
    await bea.waitForSelector('#share-form');
    check(/Not shared/.test(await bea.textContent('#share-list')) && /same records/.test(await bea.textContent('#tool-win')), T + 'the tool window has "Share with another space" and says what sharing means');
    const options = await bea.locator('#share-space option').allTextContents();
    check(options.join('|') === 'Choose a space|Factory|Finance', T + 'the list offers the other spaces, not Sales itself (' + options.join('|') + ')');
    await bea.click('#share-go');
    await bea.waitForSelector('#tool-win-msg.hub-warn');
    check(/Choose the space/.test(await bea.textContent('#tool-win-msg')), T + 'pressing Share without a space asks for one');
    await bea.selectOption('#share-space', 'factory');
    await bea.click('#share-go');
    await bea.waitForSelector('#share-list [data-share="factory"]');
    check(/Factory/.test(await bea.textContent('#share-list')) && /can read/.test(await bea.textContent('#share-list')) && /also shows in Factory/.test(await bea.textContent('#tool-win-msg')), T + 'shared with Factory, read: the window says so');
    check((await bea.locator('#share-space option').allTextContents()).join('|') === 'Choose a space|Finance', T + 'Factory is no longer offered');
    check(await fits(bea), T + 'the tool window fits the screen');
    await shot(bea, '2-share-window');
    await bea.click('#tool-win-close');
    check(/Shared with Factory/.test(await text(bea, '#tools [data-tool="planner"]')) && !/Shared with/.test(await text(bea, '#tools [data-tool="private-tool"]')), T + 'the tile on the admin page says "Shared with Factory"');

    // ------------------------------------------------ the other space sees the tile and the same rows
    await space(eve, 'factory');
    await eve.waitForSelector('#tools [data-pin="sales/planner"]');
    const tiles = await eve.locator('#tools .hub-tile').count();
    const sharedTile = eve.locator('#tools .hub-tile-wrap', { has: eve.locator('[data-pin="sales/planner"]') });
    check(tiles === 2 && /Shared by Sales/.test(await sharedTile.textContent()) && /You can read/.test(await sharedTile.textContent()), T + 'a Factory member sees the tile, marked "Shared by Sales", "You can read"');
    check((await eve.locator('#tools img, #tools script').count()) === 0 && (await sharedTile.textContent()).includes('<img'), T + 'a tool name with markup stays text');
    check(/space=sales&tool=planner/.test(await sharedTile.locator('a.hub-tile').getAttribute('href')), T + 'the tile opens the one tool at its own address');
    check((await rows(eve)) === 'from Sales' && (await add(eve, 'x')) === 'not_allowed', T + 'she reads the row Sales wrote; read does not add');
    check((await call(eve, 'dame_tool_open', { p_space: 'sales', p_tool: 'private-tool' })) === 'not_allowed', T + 'the unshared tool of Sales stays closed');
    await eve.click('#tools [data-pin="sales/planner"]');
    await eve.waitForSelector('#msg.hub-ok');
    await eve.goto(SITE + 'hub.html');
    await eve.waitForSelector('#shorts .hub-short');
    check(/Sales/.test(await eve.textContent('#shorts')), T + 'she pins the shared tool to her hub');
    check(await fits(eve), T + 'the space page fits the screen');
    await shot(eve, '3-space-with-shared-tile');
    const fin = await person('fin@work.test');
    check((await rows(fin)) === 'not_allowed', T + 'Finance, not shared with, gets nothing');

    // ------------------------------------------------ contribute: one database
    await open(bea, 'admin/space.html?space=sales', '#tools [data-tool="planner"]');
    await bea.click('#tools [data-tool="planner"]');
    await bea.waitForSelector('#share-list [data-share="factory"]');
    await bea.click('#share-list [data-share="factory"] button:has-text("Let them add records")');
    await bea.waitForSelector('#share-list [data-share="factory"] button:has-text("Make it read only")');
    check(/can read and add records/.test(await bea.textContent('#share-list')), T + 'the admin lets Factory add rows');
    await bea.click('#tool-win-close');
    check((await add(eve, 'from Factory')) === 'ALLOWED' && (await rows(cal)) === 'from Factory,from Sales' && (await rows(eve)) === 'from Factory,from Sales', T + 'a row added in Factory is seen in Sales: one tool, one database');

    // ------------------------------------------------ what the other admin can and cannot do
    const dan = await person('dan@work.test');
    check((await call(dan, 'dame_tool_admin_get', { p_space: 'sales', p_tool: 'planner' })) === 'not_allowed' && (await call(dan, 'dame_tool_share_set', { p_space: 'sales', p_tool: 'planner', p_with: 'finance', p_level: 'read' })) === 'not_allowed' && (await call(dan, 'dame_tool_share_set', { p_space: 'sales', p_tool: 'private-tool', p_with: 'factory', p_level: 'read' })) === 'not_allowed', T + 'the Factory admin cannot manage the tool, share it on, or pull another Sales tool in');
    await open(bea, 'admin/tool.html?space=sales&tool=planner', '#spaces-box');
    await bea.waitForSelector('#share-list [data-share="factory"]');
    check(/Factory/.test(await text(bea, '#share-list')) && /Everyone there can read and add records/.test(await bea.textContent('#share-list')), T + 'the tool\'s admin page lists the spaces it is shared with, under Access');
    await open(dan, 'admin/space.html?space=factory', '#shared-in [data-shared-in="sales/planner"]');
    check(/From Sales/.test(await dan.textContent('#shared-in')) && (await dan.locator('#shared-in img').count()) === 0, T + 'the Factory admin sees which tools of other spaces show in his space');
    check(await fits(dan), T + 'the admin page with a shared-in tool fits the screen');
    await shot(dan, '4-shared-in');
    await twice(dan, '#shared-in [data-shared-in="sales/planner"] button');
    await dan.waitForSelector('#msg.hub-ok');
    check(await dan.locator('#shared-in-block').isHidden() && (await rows(eve)) === 'not_allowed' && (await rows(cal)) === 'from Factory,from Sales', T + 'he takes the tile out: Factory loses the tool, Sales keeps every row');
    await space(eve, 'factory');
    check((await eve.locator('#tools .hub-tile').count()) === 1, T + 'the tile is gone from Factory');
    await eve.goto(SITE + 'hub.html');
    await eve.waitForSelector('#shorts-empty:not([hidden])');
    check(true, T + 'her shortcut to it is gone too');

    // ------------------------------------------------ IT shares, the owner ends
    const ada = await person('ada@work.test');
    await open(ada, 'admin/space.html?space=sales', '#tools [data-tool="planner"]');
    await ada.click('#tools [data-tool="planner"]');
    await ada.waitForSelector('#share-form');
    await ada.selectOption('#share-space', 'finance');
    await ada.selectOption('#share-level', 'contribute');
    await ada.click('#share-go');
    await ada.waitForSelector('#share-list [data-share="finance"]');
    check((await add(fin, 'from Finance')) === 'ALLOWED', T + 'IT shares the tool with Finance; Finance adds a row');
    await ada.click('#tool-win-close');
    await open(bea, 'admin/space.html?space=sales', '#tools [data-tool="planner"]');
    await bea.click('#tools [data-tool="planner"]');
    await bea.waitForSelector('#share-list [data-share="finance"]');
    await twice(bea, '#share-list [data-share="finance"] button:last-child');
    await bea.waitForSelector('#share-list:has-text("Not shared")');
    check((await rows(fin)) === 'not_allowed' && (await rows(cal)) === 'from Factory,from Finance,from Sales', T + 'the Sales admin ends the share: Finance is out, nothing was deleted');
    await bea.click('#tool-win-close');
    const audit = (await mock.sql("select string_agg(distinct action, ',' order by action) as a from core.audit where action like 'tool.share%'")).rows[0].a;
    check(audit === 'tool.share_ended,tool.share_ended_in,tool.shared,tool.shared_in', T + 'every step is in the audit of both spaces (' + audit + ')');

    // ------------------------------------------------ picked people only, and keepers
    const halId = await mock.addUser('hal@work.test', 'Hal Planner Manager', PW);
    const gilId = await mock.addUser('gil@work.test', 'Gil Factory', PW);
    await mock.sql("insert into core.tool_managers (space, tool, user_id, added_by) values ('sales', 'planner', '" + halId + "', '" + adaId + "')");
    await mock.sql("insert into core.space_members (space, user_id, added_by) values ('factory', '" + gilId + "', '" + adaId + "')");
    const hal = await person('hal@work.test');
    await open(hal, 'admin/tool.html?space=sales&tool=planner', '#spaces-box');
    await hal.waitForSelector('#share-form');
    check(/Not shared/.test(await text(hal, '#share-list')) && (await hal.locator('#share-space option').allTextContents()).join('|') === 'Choose a space|Factory|Finance', T + 'a manager who is not space admin finds "Spaces" under Access, with the other spaces to pick');
    await hal.selectOption('#share-space', 'factory');
    await hal.selectOption('#share-level', 'contribute');
    await hal.selectOption('#share-who', 'picked');
    await hal.click('#share-go');
    await hal.waitForSelector('#share-list [data-share-more="factory"]');
    check(/Only people picked by their side/.test(await hal.textContent('#share-list [data-share="factory"]')) && /0 picked/.test(await hal.textContent('#share-list [data-share="factory"]')) && /No keeper named/.test(await hal.textContent('[data-share-more="factory"]')), T + 'the manager shares it for picked people only; the keepers part opens');
    const gil = await person('gil@work.test');
    check((await rows(eve)) === 'not_allowed' && (await rows(gil)) === 'not_allowed' && (await rows(dan)) === 'from Factory,from Finance,from Sales', T + 'nobody picked: Factory members have nothing, the Factory admin has the tool');
    // a person of another space cannot be keeper; a Factory member can
    await hal.fill('[data-share-more="factory"] input[type=search]', 'Fin Finance');
    await hal.click('[data-share-more="factory"] .hub-picker button:has-text("Find")');
    await hal.click('[data-share-more="factory"] .hub-picker button:has-text("Name as keeper")');
    await hal.waitForSelector('#msg.hub-warn, #msg.hub-bad, #msg.hub-err, #msg:not([hidden]):has-text("not in that space")');
    check(/not in that space/.test(await hal.textContent('#msg')), T + 'a person of another space cannot be named keeper, in words');
    await hal.fill('[data-share-more="factory"] input[type=search]', 'Eve Factory');
    await hal.click('[data-share-more="factory"] .hub-picker button:has-text("Find")');
    await hal.click('[data-share-more="factory"] .hub-picker button:has-text("Name as keeper")');
    await hal.waitForSelector('[data-share-more="factory"] .hub-person:has-text("Eve Factory")');
    check(/hands out/.test(await hal.textContent('#msg')), T + 'the manager names a Factory member as keeper');
    check(await fits(hal), T + 'the Access part with Spaces fits the screen');
    await shot(hal, '5-access-spaces');

    // the keeper, in her own space
    await space(eve, 'factory');
    await eve.waitForSelector('#tools [data-keep="sales/planner"]');
    check(/You can add/.test(await eve.textContent('#tools')), T + 'the keeper sees the tile with a "Who has it" button');
    await space(gil, 'factory');
    check((await gil.locator('#tools [data-pin="sales/planner"]').count()) === 0, T + 'a member who is not picked sees no tile');
    await eve.click('#tools [data-keep="sales/planner"]');
    await eve.waitForSelector('#keep-members .hub-person');
    check(/belongs to the space Sales/.test(await eve.textContent('#keep-win')) && /cannot change the tool/.test(await eve.textContent('#keep-win')) && /Nobody is picked yet/.test(await eve.textContent('#keep-people')), T + 'the window says whose tool it is and what a keeper cannot do');
    check((await eve.locator('#keep-win img').count()) === 0 && (await eve.textContent('#keep-win')).includes('<img'), T + 'the tool name with markup stays text in the window');
    const offered = await eve.locator('#keep-members .hub-person').allTextContents();
    check(offered.length === 1 && /Gil Factory/.test(offered[0]), T + 'she is offered the people of her own space only (' + offered.length + ')');
    await eve.click('#keep-members .hub-person button');
    await eve.waitForSelector('#keep-people .hub-person:has-text("Gil Factory")');
    check((await rows(gil)) === 'from Factory,from Finance,from Sales' && (await add(gil, 'x')) === 'not_allowed', T + 'she gives it to a colleague at read: he reads and cannot add');
    await eve.selectOption('#keep-people .hub-person select', 'contribute');
    await eve.waitForSelector('#keep-win-msg.hub-ok:has-text("can read and add records")');
    check((await add(gil, 'from Gil')) === 'ALLOWED', T + 'she raises him to contribute: he adds a record');
    check(await fits(eve), T + 'the "Who has it" window fits the screen');
    await shot(eve, '6-who-has-it');
    await eve.click('#keep-win-close');
    await space(gil, 'factory');
    await gil.waitForSelector('#tools [data-pin="sales/planner"]');
    check((await gil.locator('#tools [data-keep]').count()) === 0, T + 'the picked person sees the tile, without the keeper button');
    check((await call(eve, 'dame_tool_admin_get', { p_space: 'sales', p_tool: 'planner' })) === 'not_allowed' && (await call(eve, 'dame_data_rows', { p_space: 'sales', p_tool: 'planner', p_table: 'tasks' })) === 'not_allowed' && (await call(eve, 'dame_tool_share_set', { p_space: 'sales', p_tool: 'planner', p_with: 'factory', p_level: 'contribute', p_mode: 'all' })) === 'not_allowed' && (await call(eve, 'dame_share_person_set', { p_space: 'sales', p_tool: 'planner', p_with: 'factory', p_user: finId, p_level: 'read' })) === 'bad_request' && (await call(gil, 'dame_share_person_set', { p_space: 'sales', p_tool: 'planner', p_with: 'factory', p_user: gilId, p_level: 'contribute' })) === 'not_allowed', T + 'the keeper cannot open the tool\'s admin page, export, change the share or pick outside her space; a picked person cannot pick');
    await eve.goto(SITE + 'admin/tool.html?space=sales&tool=planner');
    await eve.waitForSelector('#msg:not([hidden])');
    check(await eve.locator('#body').isHidden(), T + 'the tool\'s admin page stays closed to the keeper');

    // the lower ceiling, the Factory admin, and the end
    await open(hal, 'admin/tool.html?space=sales&tool=planner', '#spaces-box');
    await hal.waitForSelector('#share-list [data-share="factory"]');
    check(/1 picked/.test(await text(hal, '#share-list [data-share="factory"]')), T + 'the manager sees how many were picked');
    await hal.click('#share-list [data-share="factory"] button:has-text("Make it read only")');
    await hal.waitForSelector('#share-list [data-share="factory"] button:has-text("Let them add records")');
    check((await add(gil, 'y')) === 'not_allowed' && (await add(eve, 'y')) === 'not_allowed' && (await rows(gil)) === 'from Factory,from Finance,from Gil,from Sales', T + 'the manager lowers the share to read: nobody in Factory adds any more, whatever the keeper gave');
    await open(dan, 'admin/space.html?space=factory', '#shared-in [data-keep="sales/planner"]');
    await dan.click('#shared-in [data-keep="sales/planner"]');
    await dan.waitForSelector('#keep-people .hub-person:has-text("Gil Factory")');
    check((await dan.locator('#keep-level option').count()) === 1 && (await dan.locator('#keep-people select').count()) === 0, T + 'the Factory admin opens the same window from his admin page; only "read" can be given now');
    await twice(dan, '#keep-people .hub-person:has-text("Gil Factory") button');
    await dan.waitForSelector('#keep-people:has-text("Nobody is picked yet")');
    check((await rows(gil)) === 'not_allowed', T + 'he takes the person out: the tool is gone for him');
    await dan.click('#keep-win-close');
    await open(hal, 'admin/tool.html?space=sales&tool=planner', '#spaces-box');
    await hal.waitForSelector('#share-list [data-share="factory"]');
    await twice(hal, '#share-list [data-open-all="factory"]');
    await hal.waitForSelector('#share-list [data-share="factory"] [data-pick-only]');
    check((await rows(gil)) === 'from Factory,from Finance,from Gil,from Sales' && (await mock.sql('select count(*)::int as n from core.share_keepers')).rows[0].n === 0, T + 'opened to everyone in Factory: every member reads, the keepers are cleared');
    await twice(hal, '#share-list [data-share="factory"] button:last-child');
    await hal.waitForSelector('#share-list:has-text("Not shared")');
    check((await rows(gil)) === 'not_allowed' && (await rows(cal)) === 'from Factory,from Finance,from Gil,from Sales', T + 'the manager ends the share: Factory is out, every record stays');

    check(problems.length === 0, T + 'no script error, no dialog' + (problems.length ? ' -> ' + problems.join(' | ') : ''));
  } catch (err) {
    check(false, T + 'the test ran to the end -> ' + String(err && err.stack || err).slice(0, 700));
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
