// What it is for: the admin pages show one part at a time (tabs) and fold rarely used things under
// a "More" button. A person presses the tab, or the fold, before he uses what is in it. follow()
// makes every test do the same: before an action on an element, it presses the tab and opens the
// fold the element sits in, exactly as a person would, and only then acts.
// Must not change: it presses the page's own buttons; it never un-hides anything by script.
async function reveal(page, selector) {
  if (typeof selector !== 'string') { return; }
  try {
    for (let i = 0; i < 4; i += 1) {
      const todo = await page.locator(selector).first().evaluate((node) => {
        // A window written in the page (History, Name and look, Ask IT for more) opens with its button;
        // one that is open and does not hold the element is closed first, as a person would.
        if (!node.isConnected) { return ''; }   // redrawn meanwhile: the action finds it again
        const win = node.closest('.hub-focus-back[data-open]');
        if (win && win.hidden) { return 'open:' + win.dataset.open; }
        const other = [...document.querySelectorAll('.hub-focus-back[data-open]')].find((w) => !w.hidden && !w.contains(node));
        if (other) { return 'shut:' + other.id; }
        const fold = node.closest('details:not([open])');
        if (fold && !node.closest('summary')) { fold.setAttribute('data-follow', '1'); return 'fold'; }
        const card = node.closest('.hub-part-off');
        return card ? 'part:' + card.dataset.part : '';
      });
      if (!todo) { return; }
      if (todo.startsWith('open:')) { await page.click('#' + todo.slice(5)); continue; }
      if (todo.startsWith('shut:')) { await page.keyboard.press('Escape'); await page.waitForSelector('#' + todo.slice(5), { state: 'hidden' }); continue; }
      if (todo === 'fold') {
        const s = page.locator('details[data-follow="1"] > summary').first();
        await page.evaluate(() => { const d = document.querySelector('details[data-follow="1"]'); const c = d && d.closest('.hub-part-off'); return c ? c.dataset.part : ''; })
          .then(async (part) => { if (part) { await page.locator('#part-' + part).click(); } });
        await s.click();
        await page.evaluate(() => { const d = document.querySelector('details[data-follow="1"]'); if (d) { d.removeAttribute('data-follow'); } });
      } else {
        await page.locator('#part-' + todo.slice(5)).click();
      }
    }
  } catch (e) { /* not in the page (yet): the action itself reports it */ }
}

const ACTS = ['click', 'dblclick', 'fill', 'type', 'press', 'check', 'uncheck', 'selectOption', 'setInputFiles', 'hover', 'focus'];

function followPage(page) {
  for (const name of ACTS) {
    const real = page[name].bind(page);
    page[name] = async (selector, ...rest) => { await reveal(page, selector); return real(selector, ...rest); };
  }
  const wait = page.waitForSelector.bind(page);
  page.waitForSelector = async (selector, options) => {
    if (!options || !options.state || options.state === 'visible') { await reveal(page, selector); }
    return wait(selector, options);
  };
  page.part = (selector) => reveal(page, selector);
  return page;
}

export function follow(browser) {
  const newContext = browser.newContext.bind(browser);
  browser.newContext = async (...args) => {
    const ctx = await newContext(...args);
    const newPage = ctx.newPage.bind(ctx);
    ctx.newPage = async () => followPage(await newPage());
    return ctx;
  };
  return browser;
}

// Brings a page as a person does since 2026-11-30, when the paste box left the Build page: as a file,
// into the drop zone that is on screen. On a refused page that is the zone under the AI instructions;
// after a page that passed, the person goes back one step and brings the next one.
export async function bringCode(page, code, name = 'index.html') {
  if (await page.locator('#fix-box').isVisible()) {
    await page.setInputFiles('#fix-files', { name, mimeType: 'text/html', buffer: Buffer.from(code) });
    return;
  }
  if (await page.locator('#step-4').isVisible() && await page.locator('#wz-back').isVisible()) { await page.click('#wz-back'); }
  await page.setInputFiles('#up-files', { name, mimeType: 'text/html', buffer: Buffer.from(code) });
}
