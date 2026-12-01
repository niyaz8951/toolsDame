/*
 * tests/browser/f91w.mjs - the F-91W review, measured (owner, 2026-11-30: "only what most users use
 * daily; no database concepts for users; configuration the exception"). In a real browser at desktop
 * width and at 390 px:
 *   - the admin pages have few parts: IT admin 4, space admin 3, tool admin 3; History is one window;
 *   - each part of an admin page, and the hub and a space, shows fewer than 20 things to press;
 *   - no database word (row, column, table, schema, SQL) is on an admin screen as it opens;
 *   - the room of a space is one bar inside its Health, with "Ask IT for more";
 *   - the site book is off the hub and reached from the IT admin page;
 *   - a member with one space lands on its tools after the sign-in; the hub is one press away.
 * Must not change: the pages are used as they are in the repo, moved only by what a person presses,
 * except where a comment says a step is set up behind the scenes.
 *
 * Needs once:  npm install --no-save @electric-sql/pglite playwright-core
 * Run:         node tests/browser/f91w.mjs       (exit code 0 = all passed)
 */
import { readFile, mkdir } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { follow } from './parts.mjs';
import { start } from '../../tools/serve.mjs';
import { startMock, KEY } from './mock-supabase.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SITE_PORT = 8201;
const MOCK_PORT = 8202;
const SITE = 'http://127.0.0.1:' + SITE_PORT + '/toolsDame/';
const MOCK = 'http://127.0.0.1:' + MOCK_PORT;
const CONFIG = await readFile(join(ROOT, 'kit/v1/config.js'), 'utf8');
const REAL = (CONFIG.match(/supabaseUrl:\s*'([^']*)'/) || [])[1];
const REAL_KEY = (CONFIG.match(/publishableKey:\s*'([^']*)'/) || [])[1];
const PW = 'correct horse battery 42';
const DB_WORDS = /\b(rows?|columns?|tables?|schemas?|SQL|RLS)\b/i;
const MOST = 20;
const SHOTS = process.env.SHOTS || '';   // a folder: one picture per part, for a person to look at

let failed = 0;
function check(ok, what) {
  if (!ok) { failed += 1; }
  console.log((ok ? 'ok    ' : 'FAIL  ') + what);
}

// What a person sees in the page, outside the top bar: the parts' tabs and the open part.
function screen(page) {
  return page.evaluate(() => {
    const seen = (n) => n.offsetParent !== null && getComputedStyle(n).visibility !== 'hidden';
    const main = document.getElementById('main');
    const nav = document.querySelector('.hub-sections');
    const roots = [main, nav].filter(Boolean);
    const press = new Set();
    roots.forEach((r) => r.querySelectorAll('a[href], button, input, select, textarea, summary').forEach((n) => { if (seen(n)) { press.add(n); } }));
    const text = roots.map((r) => r.innerText).join('\n');
    return { press: press.size, text, tabs: nav ? [...nav.querySelectorAll('.hub-section')].filter(seen).map((c) => c.textContent.replace(/\d+$/, '').trim()) : [] };
  });
}

async function run(width, height, label) {
  const mock = await startMock(MOCK_PORT);
  const site = await start(SITE_PORT, (rel, text) => text.split(REAL).join(MOCK).split(REAL_KEY).join(KEY));
  const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--no-sandbox'] });
  follow(browser);
  const problems = [];
  const T = label + ': ';
  const shot = async (page, name) => {
    if (SHOTS) { await mkdir(SHOTS, { recursive: true }); await page.screenshot({ path: join(SHOTS, label + '-' + name.replace(/[^a-z0-9]+/gi, '-').toLowerCase() + '.png'), fullPage: true }); }
  };

  async function person(email, name, isIt, landing = 'hub.html') {
    const id = await mock.addUser(email, name, PW, !!isIt);
    return { id, name, email, signIn: async (to = landing) => {
      const ctx = await browser.newContext({ viewport: { width, height } });
      const page = await ctx.newPage();
      page.on('console', (m) => { if (m.type() === 'error' && !/Failed to load resource.*(40[013])/.test(m.text())) { problems.push(m.text()); } });
      page.on('pageerror', (e) => problems.push(String(e)));
      await page.goto(SITE);
      await page.waitForSelector('#panel-signin:not([hidden])');
      await page.fill('#si-email', email);
      await page.fill('#si-password', PW);
      await page.click('#form-signin button[type=submit]');
      await page.waitForURL((u) => u.pathname.endsWith('/' + to.split('?')[0]));
      await page.waitForSelector('#main:not([hidden])');
      return page;
    } };
  }

  // Walks every part of an admin page: the number of parts, and per part what can be pressed and the words.
  async function parts(page, name, want) {
    await page.waitForSelector('#body:not([hidden])');
    const first = await screen(page);
    check(first.tabs.length === want.length && want.every((w, i) => first.tabs[i] === w), T + name + ' has ' + want.length + ' parts: ' + first.tabs.join(', '));
    for (const tab of first.tabs) {
      await page.click('.hub-section:has-text("' + tab + '")');
      await page.waitForTimeout(150);
      const s = await screen(page);
      await shot(page, name + '-' + tab);
      check(s.press < MOST, T + name + ' > ' + tab + ': ' + s.press + ' things to press (fewer than ' + MOST + ')');
      const word = (s.text.match(DB_WORDS) || [])[0];
      check(!word, T + name + ' > ' + tab + ': no database word on screen' + (word ? ' (found "' + word + '")' : ''));
    }
    check(await page.locator('#history-open').isVisible(), T + name + ': History is one button above the parts');
    await page.click('#history-open');
    await page.waitForSelector('#history:not([hidden]) #audit tr');
    check(await page.locator('#history .hub-history').isVisible(), T + name + ': History opens as a window');
    await page.waitForTimeout(300);
    await shot(page, name + '-history');
    await page.keyboard.press('Escape');
    await page.waitForSelector('#history', { state: 'hidden' });
    check((await page.evaluate(() => document.documentElement.scrollWidth)) <= width, T + name + ': nothing wider than the screen');
  }

  try {
    const ita = await person('ita@test.dame', 'Ita Admin', true);
    const dana = await person('dana@test.dame', 'Dana Dept');
    const uma = await person('uma@test.dame', 'Uma User', false, 'space.html');
    const ivo = await person('ivo@test.dame', 'Ivo Two');
    const it = await ita.signIn();

    // The hub of IT: no site book on it; the IT admin card says where it is.
    check(await it.locator('a[href*="book.html"]').count() === 0, T + 'the hub shows no site book, also to IT');
    check(/site book/.test(await it.textContent('#it-card')), T + 'the IT card says the site book is on the IT admin page');

    // Behind the scenes: two spaces, Dana admin of Applied, Uma member of Applied only, Ivo member of both.
    await it.evaluate(async (ids) => {
      const rpc = window.DameApi.rpc;
      await rpc('dame_space_create', { p_id: 'applied', p_name: 'Applied', p_description: 'The Applied team', p_admin: ids.dana });
      await rpc('dame_space_create', { p_id: 'factory', p_name: 'Factory', p_description: 'The Factory', p_admin: ids.ita });
      await rpc('dame_space_member_add', { p_space: 'applied', p_user: ids.uma });
      await rpc('dame_space_member_add', { p_space: 'applied', p_user: ids.ivo });
      await rpc('dame_space_member_add', { p_space: 'factory', p_user: ids.ivo });
      await rpc('dame_tool_create', { p_space: 'applied', p_id: 'bid-log', p_name: 'Bid log', p_description: '', p_icon: '', p_colour: '#0b63ce', p_open_to_space: true, p_open_level: 'contribute' });
    }, { dana: dana.id, uma: uma.id, ivo: ivo.id, ita: ita.id });

    // IT admin: four parts; the site book from the head of the page; a space's room on its tile.
    await it.goto(SITE + 'admin/it.html');
    await parts(it, 'IT admin', ['Health', 'People', 'Spaces', 'Settings']);
    check(await it.locator('#book-open').isVisible(), T + 'IT admin: the site book is one button above the parts');
    await it.click('#spaces [data-space="applied"]');
    await it.waitForSelector('#space-win');
    await shot(it, 'IT admin-space window');
    check(/records used/.test(await it.textContent('#space-win')) && await it.locator('#sq-fold').count() === 1, T + 'IT admin: a space\'s tile holds its room, the limits folded under "Change its limits"');
    await it.click('#space-win-close');
    await it.click('#book-open');
    await it.waitForURL(/book\.html/);
    await it.waitForSelector('#book:not([hidden])');
    check(/IT admin/.test(await it.textContent('.hub-hero .hub-back')), T + 'the site book leads back to IT admin');

    // Space admin: three parts; the room is one bar in Health; Name and look is a window.
    const dp = await dana.signIn();
    await dp.goto(SITE + 'admin/space.html?space=applied');
    await parts(dp, 'Space admin', ['Tools', 'People', 'Health']);
    await dp.click('#part-health');
    await dp.waitForSelector('#q-body:not([hidden])');
    check(await dp.locator('#q-bar').isVisible() && /0 of 10,000 records used/.test(await dp.textContent('#q-line')) && await dp.locator('#q-ask-open').isVisible(),
      T + 'Space admin > Health: the room is one bar ("' + (await dp.textContent('#q-line')) + '") with "Ask IT for more"');
    await dp.click('#q-ask-open');
    check(await dp.locator('#ask-win').isVisible() && (await dp.inputValue('#qr-rows')) === '10000', T + 'Ask IT for more opens a window filled with what the space has');
    await dp.fill('#qr-rows', '20000');
    await dp.fill('#qr-reason', 'Two more projects this year');
    await dp.click('#ask-send');
    await dp.waitForSelector('#msg.hub-ok:has-text("sent to IT")');
    check(await dp.locator('#q-open').isVisible() && !(await dp.locator('#q-ask-open').isVisible()) && /20,000 records/.test(await dp.textContent('#q-open-text')),
      T + 'the request waits under the bar, and "Ask IT for more" is gone until IT answers');
    await shot(dp, 'Space admin-health with request');
    await dp.click('#look-open');
    check(await dp.locator('#look-win').isVisible() && (await dp.inputValue('#sp-name')) === 'Applied', T + 'Name and look is a window above the parts');
    await dp.fill('#sp-name', 'Applied team');
    await dp.click('#look-save');
    await dp.waitForSelector('#msg.hub-ok:has-text("new name and look")');
    check((await dp.textContent('#title')) === 'Applied team: admin' && await dp.locator('#look-win').isHidden(), T + 'Name and look saves and closes');

    // IT sees the request on the Spaces tab and answers it in the space's window.
    await it.goto(SITE + 'admin/it.html#spaces');
    await it.waitForSelector('#body:not([hidden])');
    await it.waitForSelector('#part-spaces .hub-badge');
    check((await it.textContent('#part-spaces')).trim().endsWith('1'), T + 'IT admin: the Spaces tab counts the space that asks for more room');
    check(/Asks for more room/.test(await it.textContent('#spaces [data-space="applied"]')), T + 'IT admin: the tile says it asks for more room, and comes first');
    await it.click('#spaces [data-space="applied"]');
    await it.waitForSelector('#rq-grant');
    await it.click('#rq-grant');
    await it.click('#rq-grant');
    await it.waitForSelector('#space-win-msg.hub-ok');
    check(/now has 20,000 records/.test(await it.textContent('#space-win-msg')), T + 'IT grants in the space\'s window');
    await it.click('#space-win-close');
    await dp.reload();
    await dp.click('#part-health');
    await dp.waitForSelector('#q-body:not([hidden])');
    check(/of 20,000 records/.test(await dp.textContent('#q-line')) && /IT granted/.test(await dp.textContent('#q-state')), T + 'the space admin reads the answer under the bar');

    // Tool admin: three parts, the usage guide folded under Build.
    await dp.goto(SITE + 'admin/tool.html?space=applied&tool=bid-log');
    await parts(dp, 'Tool admin', ['Build', 'Data', 'Access']);
    check(await dp.locator('#guide-fold').count() === 1 && !(await dp.locator('#guide-fold').isVisible()), T + 'Tool admin: a tool not built yet shows no usage guide (it comes inside the page)');

    // A member with one space lands on its tools; the hub is one press away and stays the hub.
    const up = await uma.signIn('space.html');
    check(new URL(up.url()).searchParams.get('space') === 'applied', T + 'a member with one space lands on its tools after the sign-in');
    await shot(up, 'member landed on space');
    const s = await screen(up);
    check(s.press < MOST, T + 'the space shows ' + s.press + ' things to press');
    await up.click('.hub-back');
    await up.waitForURL(/hub\.html/);
    await up.waitForSelector('#main:not([hidden])');
    await shot(up, 'member hub');
    check(await up.locator('#spaces .hub-tile').count() === 1, T + '"Back to the hub" opens the hub, which is not left again');
    // A member with two spaces, and a space admin, land on the hub.
    await ivo.signIn('hub.html');
    check(true, T + 'a member with two spaces lands on the hub');
    const dp2 = await dana.signIn('hub.html');
    check((await screen(dp2)).press < MOST, T + 'a space admin lands on the hub');

    check(problems.length === 0, T + 'no page error' + (problems.length ? ' -> ' + problems.slice(0, 3).join(' | ') : ''));
  } catch (err) {
    check(false, T + 'the walk went through -> ' + (err && err.message ? err.message.split('\n')[0] : err) + (problems.length ? ' | ' + problems.slice(0, 4).join(' | ') : ''));
    if (process.env.SHOTS) {
      for (const c of browser.contexts()) { for (const p of c.pages()) { await p.screenshot({ path: process.env.SHOTS + '/f91w-fail-' + label + '-' + c.pages().indexOf(p) + Math.random().toString(36).slice(2, 5) + '.png' }).catch(() => {}); } }
    }
  } finally {
    await browser.close();
    site.close();
    mock.server.close();
  }
}

await run(1280, 900, 'desktop');
await run(390, 844, 'phone');
console.log(failed ? '\n' + failed + ' check(s) failed' : '\nAll checks passed');
process.exit(failed ? 1 : 0);
