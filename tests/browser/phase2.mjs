/*
 * tests/browser/phase2.mjs - the phase 2 test in a real browser, at desktop
 * width and at 390 px: IT admin makes spaces; an admin builds his space; a
 * manager and a member see only what is theirs; everything outside is refused.
 * Serves: phase 2 test ("an admin acts alone inside his space; every action
 * outside it is refused"). Must not change: it uses the pages exactly as they
 * are in the repo; only the database address is pointed at the stand-in.
 *
 * Needs once:  npm install --no-save @electric-sql/pglite playwright-core
 * Run:         node tests/browser/phase2.mjs        (exit code 0 = all passed)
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
const SITE_PORT = 8151;
const MOCK_PORT = 8152;
const SITE = 'http://127.0.0.1:' + SITE_PORT + '/toolsDame/';
const MOCK = 'http://127.0.0.1:' + MOCK_PORT;
const CONFIG = await readFile(join(ROOT, 'kit/v1/config.js'), 'utf8');
const REAL = (CONFIG.match(/supabaseUrl:\s*'([^']*)'/) || [])[1];
const REAL_KEY = (CONFIG.match(/publishableKey:\s*'([^']*)'/) || [])[1];
const PW = 'correct horse battery 42';
const EVIL = '<img src=x onerror=alert(1)>';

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
    await mock.addUser(email, name, PW, isIt);
    const ctx = await browser.newContext({ viewport: { width, height } });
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
    return page;
  }
  const fits = async (page) => (await page.evaluate(() => document.documentElement.scrollWidth)) <= width;
  const shot = async (page, name) => {
    if (SHOTS) { await mkdir(SHOTS, { recursive: true }); await page.screenshot({ path: join(SHOTS, label + '-' + name + '.png'), fullPage: true }); }
  };
  const open = async (page, path, ready = '#body:not([hidden])') => { await page.goto(SITE + path); await page.waitForSelector(ready); };
  const refusedPage = async (page, path) => {
    await page.goto(SITE + path);
    await page.waitForSelector('#msg:not([hidden])');
    const body = await page.locator('#body').count() ? await page.locator('#body').isVisible() : false;
    return (await page.textContent('#msg')) + (body ? ' [BODY SHOWN]' : '');
  };
  const pick = async (page, box, query, choose) => {
    await page.fill(box + ' input[type=search]', query);
    await page.click(box + ' button:has-text("Find")');
    await page.click(box + ' .hub-person button:has-text("' + choose + '")');
  };
  const said = (page, text) => page.waitForSelector('#msg.hub-ok:has-text("' + text + '")');
  const twice = async (page, box, labelText) => {
    await page.click(box + ' button:text-is("' + labelText + '")');
    await page.click(box + ' button:text-is("Press again to confirm")');
  };
  const tryRpc = (page, name, args) => page.evaluate(([n, a]) => window.DameApi.rpc(n, a).then(() => 'ALLOWED', (e) => e.code), [name, args]);

  try {
    const ita = await person('ita@test.dame', 'Ita Admin', true);
    const ben = await person('ben@test.dame', 'Ben Sales', false);
    const cy = await person('cy@test.dame', 'Cy Member', false);
    const di = await person('di@test.dame', 'Di Manager', false);
    const eve = await person('eve@test.dame', 'Eve Service', false);

    // --- IT admin makes two spaces
    await open(ita, 'admin/it.html');
    await ita.part('#spaces-empty');
    check(await ita.locator('#spaces-empty').isVisible(), T + 'IT admin sees "no spaces yet"');
    check(await ita.locator('#space-new').isHidden() && (await ita.locator('#space-win').count()) === 0, T + 'the Spaces part shows only "Add a space" and the tiles; no form until asked');
    await ita.click('#space-add');
    await ita.fill('#sp-name', 'Sales Team');
    check((await ita.inputValue('#sp-id')) === 'sales-team', T + 'the id is suggested from the name');
    await ita.click('#form-space button[type=submit]');
    await ita.waitForSelector('#sp-msg.hub-warn');
    check(/Choose the first admin/.test(await ita.textContent('#sp-msg')), T + 'a space cannot be created without a first admin');
    await pick(ita, '#sp-picker', 'ben', 'Choose');
    check(/Ben Sales/.test(await ita.textContent('#sp-admin')), T + 'the chosen first admin is shown');
    await ita.click('#form-space button[type=submit]');
    await said(ita, 'Sales Team is created');
    check(await ita.locator('#space-new').isHidden() && (await ita.locator('#spaces button[data-space="sales-team"]').count()) === 1, T + 'the window closes and the new space is a tile');
    check((await ita.locator('#spaces input, #spaces .hub-danger').count()) === 0, T + 'a tile holds nothing to change or delete');
    await ita.click('#spaces [data-space="sales-team"]');
    check((await ita.textContent('#space-win')).includes('Ben Sales'), T + 'pressing the tile opens the space; it lists its admin');
    await ita.click('#space-win-close');
    check((await ita.locator('#space-win').count()) === 0, T + 'Done closes the window');
    check((await ita.inputValue('#sp-name')) === '', T + 'the form is emptied after creating');
    await ita.click('#space-add');
    await ita.fill('#sp-name', 'Service');
    await ita.fill('#sp-id', 'service');
    await pick(ita, '#sp-picker', 'eve@', 'Choose');
    await ita.click('#form-space button[type=submit]');
    await said(ita, 'Service is created');
    await ita.click('#space-add');
    await ita.fill('#sp-name', 'Service again');
    await ita.fill('#sp-id', 'service');
    await ita.click('#sp-me');
    await ita.click('#form-space button[type=submit]');
    await ita.waitForSelector('#sp-msg.hub-warn');
    check(/taken or was used before/.test(await ita.textContent('#sp-msg')), T + 'the same id twice is refused in plain words, inside the window');
    check(await fits(ita), T + 'the "Add a space" window fits the screen');
    await ita.waitForTimeout(500);
    await shot(ita, '1-it-add-space');
    await ita.click('#sp-cancel');
    check(await fits(ita), T + 'IT admin page fits the screen');
    await shot(ita, '1-it-spaces');

    // --- the admin builds his space
    await open(ben, 'hub.html', '#spaces a');
    check((await ben.locator('#spaces a').count()) === 1 && /Sales Team/.test(await ben.textContent('#spaces')), T + 'the admin sees only his space on the hub');
    await ben.click('#spaces a');
    await ben.waitForSelector('#admin-card:not([hidden])');
    check(await ben.locator('#empty').isVisible(), T + 'a new space says it has no tools yet');
    await ben.click('#admin-link');
    await ben.waitForSelector('#body:not([hidden])');
    await ben.click('#part-health');
    const oneMk = await ben.evaluate(() => { const on = [...document.querySelectorAll('#body > section.dame-card')].filter((c) => c.offsetParent !== null); return on.length === 1 && on[0].dataset.part === 'health' && location.hash === '#health'; });
    check(oneMk, T + 'an admin page shows one part at a time; a press on a tab opens that part and the address keeps it');
    await ben.reload();
    await ben.waitForSelector('#body:not([hidden])');
    await ben.waitForSelector('#part-health[aria-selected="true"]');
    check(true, T + 'a reload opens the same part');
    await ben.click('#part-tools');
    check(await ben.locator('#tool-new').isHidden() && (await ben.locator('#tool-win').count()) === 0, T + 'the Tools part shows only "Add a tool" and the tiles; no form until asked');
    await ben.click('#tool-add');
    check((await ben.locator('#form-tool input, #form-tool select, #form-tool textarea').count()) === 1, T + '"Add a tool" asks for the name only');
    await ben.fill('#tl-name', 'Bid Tracker');
    await ben.click('#form-tool button[type=submit]');
    await ben.waitForURL(/admin\/tool\.html\?space=sales-team&tool=bid-tracker$/);
    await ben.waitForSelector('#body:not([hidden])');
    check(/The tool is created/.test(await ben.textContent('#msg')) && (await ben.locator('#tool-win').count()) === 0, T + 'a new tool goes straight to its own admin page to be built, not to the settings window');
    await ben.reload();
    await ben.waitForSelector('#body:not([hidden])');
    check(await ben.locator('#msg').isHidden(), T + 'the greeting is said once');
    await ben.goBack();
    await ben.waitForSelector('#body:not([hidden])');
    await ben.click('#part-tools');
    await ben.click('#tools [data-tool="bid-tracker"]');
    await ben.waitForSelector('#tool-win h2');
    check(/tool\.html\?space=sales-team&tool=bid-tracker$/.test(await ben.getAttribute('#tool-win-build', 'href')), T + 'a tool that exists opens its window from the tile, with "Build and access" as its main button');
    await ben.waitForTimeout(400);
    check(await fits(ben), T + 'the window of a tool fits the screen');
    await shot(ben, '2-tool-window');
    await ben.click('#tool-win-close');
    await ben.click('#tool-add');
    await ben.fill('#tl-name', 'Price List');
    await ben.click('#form-tool button[type=submit]');
    await ben.waitForURL(/admin\/tool\.html\?space=sales-team&tool=price-list$/);
    await ben.waitForSelector('#body:not([hidden])');
    await ben.goBack();
    await ben.waitForSelector('#body:not([hidden])');
    await ben.click('#part-tools');
    await ben.click('#tool-add');
    await ben.fill('#tl-name', EVIL);
    await ben.click('#form-tool button[type=submit]');
    await ben.waitForURL(/admin\/tool\.html\?space=sales-team&tool=img-src-x-onerror-alert-1$/);
    await ben.waitForSelector('#body:not([hidden])');
    await ben.goBack();
    await ben.waitForSelector('#body:not([hidden])');
    await ben.click('#part-tools');
    await ben.click('#tools [data-tool="img-src-x-onerror-alert-1"]');
    await ben.waitForSelector('#tool-win h2');
    check((await ben.locator('#tools button[data-tool]').count()) === 3 && (await ben.locator('#tools input, #tools .hub-danger').count()) === 0, T + 'three tools are tiles; a tile holds nothing to change or delete');
    check((await ben.textContent('#tool-win')).includes('Open to everyone in the space (contribute)'), T + 'a new tool is open to everyone in the space at contribute (owner\'s default)');
    await ben.uncheck('#tool-win form.hub-edit input[type=checkbox]');
    await ben.click('#tool-win form button[type=submit]');
    await ben.waitForSelector('#tool-win-msg.hub-ok');
    check((await ben.textContent('#tool-win h2')).includes(EVIL) && (await ben.textContent('[data-tool="img-src-x-onerror-alert-1"]')).includes(EVIL) && (await ben.locator('#tools img, #tool-win img').count()) === 0, T + 'a hostile tool name is shown as plain text');
    await ben.click('#tool-win-close');
    await pick(ben, '#member-picker', 'cy', 'Add to space');
    await said(ben, 'Cy Member is added');
    await ben.click('#part-tools');
    await ben.click('#tools [data-tool="price-list"]');
    await pick(ben, '#tool-win .hub-picker', 'di man', 'Name as manager');
    await ben.waitForSelector('#tool-win-msg.hub-ok:has-text("Di Manager now manages")');
    check((await ben.textContent('#tool-win')).includes('Di Manager'), T + 'the manager is listed on his tool; the window stays open');
    await ben.click('#tool-win-close');
    await ben.click('#tools [data-tool="price-list"]');
    await ben.click('#tool-win [data-icon="chart"]');
    await ben.uncheck('#tool-win form.hub-edit input[type=checkbox]');
    await ben.click('#tool-win form button[type=submit]');
    await ben.waitForSelector('#tool-win-msg.hub-ok:has-text("price-list is changed")');
    await ben.click('#tool-win-close');
    await ben.click('#tools [data-tool="bid-tracker"]');
    await ben.fill('#tool-win form.hub-edit input[type=text] >> nth=0', 'Bid Tracker 2');
    await ben.click('#tool-win form button[type=submit]');
    await ben.waitForSelector('#tool-win-msg.hub-ok:has-text("bid-tracker is changed")');
    check(/Bid Tracker 2/.test(await ben.textContent('#tool-win h2')) && /Bid Tracker 2/.test(await ben.textContent('[data-tool="bid-tracker"]')), T + 'a tool can be renamed; its id stays');
    await ben.click('#tool-win-close');
    check((await ben.locator('[data-tool="price-list"] .hub-tile-icon .hub-ic-chart').count()) === 1 && (await ben.textContent('[data-tool="bid-tracker"] .hub-tile-icon')) === 'B', T + 'a tile shows the picture picked on its tile; without one, the first letter of the name');
    // --- there and back: the Back button steps back, it does not open the page a second time
    await ben.click('#tools [data-tool="bid-tracker"]');
    await ben.click('#tool-win-build');
    await ben.waitForSelector('#body:not([hidden])');
    await ben.click('#part-access');
    check((await ben.textContent('#back')) === 'Back to the space admin page', T + 'the tool admin page names the page above it');
    await ben.click('#back');
    await ben.waitForURL(/admin\/space\.html\?space=sales-team#tools$/);
    await ben.waitForSelector('#body:not([hidden])');
    check(await ben.locator('#part-tools[aria-selected="true"]').count() === 1, T + 'Back from a tool lands on the space admin page, on the tab it was left on');
    await ben.goForward();
    await ben.waitForURL(/admin\/tool\.html\?space=sales-team&tool=bid-tracker#access$/);
    check(true, T + 'the Back button stepped back in the history: the browser\'s Forward returns to the tool, on its tab');
    await ben.goBack();
    await ben.waitForURL(/admin\/space\.html/);
    await ben.waitForSelector('#body:not([hidden])');
    await ben.click('#history-open');
    await ben.waitForSelector('#audit td:not(.dame-muted)');
    check((await ben.locator('#audit tr').count()) >= 6, T + 'the space audit lists the admin\'s actions');
    await ben.keyboard.press('Escape');
    check(await fits(ben), T + 'space admin page fits the screen');
    await shot(ben, '2-space-admin');
    await ben.click('#tool-add');
    await ben.waitForTimeout(400);
    check(await fits(ben), T + 'the "Add a tool" window fits the screen');
    await shot(ben, '2-add-tool');
    await ben.click('#tl-cancel');

    // --- outside his space: refused
    check(/do not have this space/.test(await refusedPage(ben, 'admin/space.html?space=service')), T + 'admin opening another space\'s admin page is refused');
    check(/do not have this space/.test(await refusedPage(ben, 'space.html?space=service')), T + 'admin opening another space is refused');
    check(/Only an IT admin/.test(await refusedPage(ben, 'admin/it.html')), T + 'space admin cannot use the IT page');
    const outside = [
      await tryRpc(ben, 'dame_tool_create', { p_space: 'service', p_id: 'intruder', p_name: 'x', p_description: '', p_icon: '', p_colour: '', p_open_to_space: true, p_open_level: 'approve' }),
      await tryRpc(ben, 'dame_space_member_add', { p_space: 'service', p_user: '00000000-0000-4000-8000-000000000001' }),
      await tryRpc(ben, 'dame_space_admin_add', { p_space: 'service', p_user: '00000000-0000-4000-8000-000000000001' }),
      await tryRpc(ben, 'dame_space_delete', { p_space: 'service', p_confirm: 'service' }),
      await tryRpc(ben, 'dame_space_set_active', { p_space: 'sales-team', p_active: false }),
      await tryRpc(ben, 'dame_spaces_all', {})
    ].join(',');
    check(outside === Array(6).fill('not_allowed').join(','), T + 'admin calling functions outside his space is refused (' + outside + ')');
    check(/names no space/.test(await refusedPage(ben, 'admin/space.html?space=../hub')), T + 'an address with a bad id is not sent to the server');

    // --- the manager: his tool only
    await open(di, 'hub.html', '#spaces a');
    await di.click('#spaces a');
    await di.waitForSelector('#tools a');
    check((await di.locator('#tools a').count()) === 1 && /Price List/.test(await di.textContent('#tools')) && /You manage it/.test(await di.textContent('#tools')), T + 'manager sees only his tool in the space');
    await open(di, 'admin/tool.html?space=sales-team&tool=price-list');
    check((await di.textContent('#back')) === 'Back to the space' && /\/space\.html\?space=sales-team$/.test(await di.getAttribute('#back', 'href')), T + 'a manager who is no space admin is never sent to the space admin page; a tool not built yet leads back to its space');
    await open(di, 'tool.html?space=sales-team&tool=price-list', '#main:not([hidden])');
    await open(di, 'admin/tool.html?space=sales-team&tool=price-list');
    check((await di.textContent('#back')) === 'Back to the tool' && /\/tool\.html\?space=sales-team&tool=price-list$/.test(await di.getAttribute('#back', 'href')), T + 'opened from the tool, the tool admin page leads back to the tool');
    await open(di, 'space.html?space=sales-team', '#tools a');
    check(!(await di.locator('#admin-card').isVisible()), T + 'manager does not see the space admin card');
    await open(di, 'admin/tool.html?space=sales-team&tool=price-list');
    await di.selectOption('#new-level', 'edit');
    await pick(di, '#access-picker', 'cy', 'Give access');
    await said(di, 'Cy Member now has the level edit');
    await di.selectOption('#access select', 'approve');
    await said(di, 'Cy Member now has the level approve');
    check((await di.inputValue('#access select')) === 'approve', T + 'manager gives and raises access on his tool');
    check(await fits(di), T + 'tool admin page fits the screen');
    await shot(di, '3-tool-admin');
    check(/do not look after this tool/.test(await refusedPage(di, 'admin/tool.html?space=sales-team&tool=bid-tracker')), T + 'manager opening another tool\'s admin page is refused');
    check(/do not have this space/.test(await refusedPage(di, 'admin/space.html?space=sales-team')), T + 'manager opening the space admin page is refused');
    const beyond = [
      await tryRpc(di, 'dame_tool_access_set', { p_space: 'sales-team', p_tool: 'bid-tracker', p_user: '00000000-0000-4000-8000-000000000001', p_level: 'approve' }),
      await tryRpc(di, 'dame_tool_update', { p_space: 'sales-team', p_tool: 'price-list', p_name: 'x', p_description: '', p_icon: '', p_colour: '', p_open_to_space: true, p_open_level: 'approve' }),
      await tryRpc(di, 'dame_tool_delete', { p_space: 'sales-team', p_tool: 'price-list', p_confirm: 'price-list' }),
      await tryRpc(di, 'dame_tool_manager_add', { p_space: 'sales-team', p_tool: 'price-list', p_user: '00000000-0000-4000-8000-000000000001' })
    ].join(',');
    check(beyond === Array(4).fill('not_allowed').join(','), T + 'manager calling functions beyond his tool is refused (' + beyond + ')');

    // --- the member
    await open(cy, 'hub.html', '#spaces a');
    await cy.click('#spaces a');
    await cy.waitForSelector('#tools a');
    const tiles = await cy.textContent('#tools');
    check((await cy.locator('#tools a').count()) === 2 && /Bid Tracker 2.*You can add/.test(tiles) && /Price List.*You can approve/.test(tiles), T + 'member sees the open tool and the tool given by name, with his levels');
    check((await cy.locator('#tools a >> nth=0').getAttribute('href')).endsWith('tool.html?space=sales-team&tool=bid-tracker'), T + 'a tile\'s address is built from the two ids');
    check((await cy.locator('#tools a .hub-tile-icon .hub-ic-chart').count()) === 1, T + 'the member sees the picked picture on the tile');
    check(await fits(cy), T + 'space page fits the screen');
    await shot(cy, '4-space');
    check(/do not have this space/.test(await refusedPage(cy, 'admin/space.html?space=sales-team')), T + 'member opening the space admin page is refused');
    const member = [
      await tryRpc(cy, 'dame_tool_access_set', { p_space: 'sales-team', p_tool: 'price-list', p_user: '00000000-0000-4000-8000-000000000001', p_level: 'approve' }),
      await tryRpc(cy, 'dame_people_find', { p_query: 'ben' }),
      await tryRpc(cy, 'dame_space_admin_get', { p_space: 'sales-team' }),
      await tryRpc(cy, 'dame_audit_scope_list', { p_space: 'sales-team', p_tool: null, p_limit: 10, p_before: null })
    ].join(',');
    check(member === Array(4).fill('not_allowed').join(','), T + 'member calling admin functions is refused (' + member + ')');

    // --- switch off, delete
    await open(ben, 'admin/space.html?space=sales-team');
    await ben.click('#tools [data-tool="bid-tracker"]');
    await ben.click('#tool-win button:text-is("Switch off")');
    check(/On/.test(await ben.textContent('#tool-win h2 .hub-pill-ok')), T + 'one press on Switch off changes nothing');
    await ben.click('#tool-win button:text-is("Press again to confirm")');
    await ben.waitForSelector('#tool-win-msg.hub-ok:has-text("is switched off")');

    await open(cy, 'space.html?space=sales-team', '#tools a');
    check((await cy.locator('#tools a').count()) === 1, T + 'a tool switched off disappears for members');
    await ben.reload();
    await ben.waitForSelector('#tools [data-tool]');
    check((await ben.locator('.hub-delete').count()) === 0 && /Switched off/.test(await ben.textContent('[data-tool="bid-tracker"]')), T + 'managers and delete of a tool are not on the page until its tile is pressed');
    await ben.click('#tools [data-tool="price-list"]');
    check(await ben.locator('#tool-win .hub-delete button').isDisabled(), T + 'Delete is locked until the name is typed');
    await ben.fill('#tool-win .hub-delete input', 'Price');
    check(await ben.locator('#tool-win .hub-delete button').isDisabled(), T + 'a partly typed name keeps Delete locked');
    await ben.fill('#tool-win .hub-delete input', 'Price List');
    await ben.click('#tool-win .hub-delete button');
    await said(ben, 'Price List is deleted');
    check((await ben.locator('#tool-win').count()) === 0 && (await ben.locator('[data-tool="price-list"]').count()) === 0, T + 'the deleted tool is gone and its window closed');
    await ben.click('#tool-add');
    await ben.fill('#tl-name', 'Price List');
    await ben.click('#form-tool button[type=submit]');
    await ben.waitForURL(/admin\/tool\.html\?space=sales-team&tool=price-list-2$/);
    check(true, T + 'the id of a deleted tool is never used again: the same name gets the address price-list-2 by itself');
    await ben.goBack();
    await ben.waitForSelector('#body:not([hidden])');
    check(/do not look after this tool/.test(await refusedPage(di, 'admin/tool.html?space=sales-team&tool=price-list')), T + 'the old manager is outside at once');

    // --- a space always has an admin
    await open(eve, 'admin/space.html?space=service');
    await twice(eve, '#admins', 'Remove');
    await eve.waitForSelector('#msg.hub-warn');
    check(/at least one admin/.test(await eve.textContent('#msg')), T + 'the last admin cannot remove himself');

    // --- IT admin: switch off and delete a space
    await open(ita, 'admin/it.html');
    await ita.click('#spaces [data-space="sales-team"]');
    check(await fits(ita), T + 'the window of a space fits the screen');
    await ita.waitForTimeout(500);
    await shot(ita, '5-it-space-window');
    await twice(ita, '#space-win', 'Switch space off');
    await ita.waitForSelector('#space-win-msg.hub-ok:has-text("Sales Team is switched off")');
    check(/Switch space on/.test(await ita.textContent('#space-win')) && /Switched off/.test(await ita.textContent('#spaces [data-space="sales-team"]')), T + 'the window stays open and shows the new state; so does the tile');
    check(/do not have this space/.test(await refusedPage(cy, 'space.html?space=sales-team')), T + 'members cannot open a space that is switched off');
    await open(ben, 'space.html?space=sales-team', '#admin-card:not([hidden])');
    check(/switched off by IT/.test(await ben.textContent('#msg')), T + 'its admin still opens it and is told it is off');
    await ita.fill('#space-win .hub-delete input[type=text]', 'sales-team');
    await ita.click('#space-win .hub-delete button.hub-danger');
    await said(ita, 'Sales Team is deleted');
    check((await ita.locator('#space-win').count()) === 0 && (await ita.locator('[data-space="sales-team"]').count()) === 0 && (await ita.locator('[data-space="service"]').count()) === 1, T + 'the deleted space is gone, the other stays');
    await ita.click('#history-open');
    await ita.waitForSelector('#audit td:not(.dame-muted)');
    check(/deleted the space/.test(await ita.textContent('#audit tr >> nth=0')), T + 'the deletion is at the top of the audit');
    await ita.keyboard.press('Escape');
    await open(ben, 'hub.html', '#empty:not([hidden])');
    check((await ben.locator('#spaces a').count()) === 0, T + 'the old admin has no space left on his hub');
    await shot(ita, '5-it-after');

    check(problems.length === 0, T + 'no page error, blocked load or dialog' + (problems.length ? ' -> ' + problems.join(' | ') : ''));
  } catch (err) {
    check(false, label + ': the test stopped: ' + String(err).split('\n').slice(0, 3).join(' ') + (problems.length ? ' | ' + problems.join(' | ') : ''));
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
