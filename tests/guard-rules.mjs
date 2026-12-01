/*
 * tests/guard-rules.mjs - the guard's rule list is one list in two places: the
 * database (core.guard_rules in db/10_guard.sql, the check that counts) and the
 * browser (GUARD in kit/v1/pack.js, which only tells the person early). This
 * proves they are word for word the same, carry the same number, and give the
 * same answer for every page and snippet below, in PostgreSQL and in the browser's
 * own regular expressions.
 * Serves: SECURITY "The guard". Must not change: a rule added in one place and
 * not the other fails here. A later delivery adds snippets, never removes one.
 *
 * Needs once:  npm install --no-save @electric-sql/pglite
 * Run:         node tests/guard-rules.mjs      (exit code 0 = all passed)
 */
import { readFile } from 'node:fs/promises';
import { readdirSync, statSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { PGlite } from '@electric-sql/pglite';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
let failed = 0;
function check(ok, what) { if (!ok) { failed += 1; } console.log((ok ? 'ok    ' : 'FAIL  ') + what); }

// The browser's copy, read the way the browser reads it (its own "window"; a global
// window would make the test database think it runs in a browser).
const win = {};
new Function('window', await readFile(join(ROOT, 'kit/v1/pack.js'), 'utf8'))(win);
const pack = win.DamePack;

// The database's copy, on a throw-away PostgreSQL built from db/.
const db = new PGlite();
await db.exec(await readFile(join(ROOT, 'tests/sql/local-shim.sql'), 'utf8'));
const runner = await readFile(join(ROOT, 'db/install.sql'), 'utf8');
const parts = [...runner.matchAll(/^\\ir\s+(\S+)/gm)].map((m) => m[1]);
await db.exec('begin;\n' + (await Promise.all(parts.map((f) => readFile(join(ROOT, 'db', f), 'utf8')))).join('\n') + '\ncommit;');

const sql = (await db.query('select id, verdict, nocase, pattern, says from core.guard_rules()')).rows.map((r) => [r.id, r.verdict, r.nocase, r.pattern, r.says]);
const version = (await db.query('select core.guard_rules_version() as v')).rows[0].v;
check(sql.length === pack.rules.length, 'both lists have ' + sql.length + ' rules (browser: ' + pack.rules.length + ')');
sql.forEach((r, i) => {
  const b = pack.rules[i] || [];
  check(JSON.stringify(r) === JSON.stringify(b), 'rule ' + (i + 1) + ' (' + r[0] + ') is word for word the same' + (JSON.stringify(r) === JSON.stringify(b) ? '' : '\n        db:      ' + JSON.stringify(r) + '\n        browser: ' + JSON.stringify(b)));
});
check(version === pack.rulesVersion, 'both carry rule list number ' + version);

// Every rule must compile the same way in both engines, and give the same answer.
const snippets = [
  '<p>plain</p>', '<input type="password">', '<INPUT TYPE=PASSWORD>', '<input type="text" name="password">',
  '<script>fetch("/x")</script>', '<script>window.fetch(u)</script>', '<script>prefetch(u)</script>', '<script>obj.refetch (u)</script>',
  '<script>new XMLHttpRequest()</script>', '<script>new WebSocket(u)</script>', '<script>new EventSource(u)</script>',
  '<script>navigator.sendBeacon(u)</script>', '<script>new RTCPeerConnection()</script>', '<script>new Worker(u)</script>',
  '<script>navigator.serviceWorker.register(u)</script>', '<script>import("./x.js")</script>', '<script>a.import(x)</script>',
  '<script>localStorage.setItem(1)</script>', '<script>var localStorageKey = 1</script>', '<script>sessionStorage["a"]</script>',
  '<script>document.cookie</script>', '<iframe src=x>', '<embed src=x>', '<object data=x>', '<objective>', '<base href=x>',
  '<meta http-equiv="refresh" content="0">', '<meta charset="utf-8">',
  '<script src="/_dame/v1/dame.js"></script>', '<script src = "/_dame/v1/dame.js"></script>', '<script src=/_dame/v1/lib/exceljs.js></script>',
  '<script src="/_dame/v1/dame.js.evil"></script>', '<script src="https://cdn.example.com/a.js"></script>', '<script src="app.js"></script>',
  '<link rel="stylesheet" href="/_dame/v1/dame.css">', "<link href='/_dame/v1/dame.css' rel=stylesheet>", '<link rel="icon" href="/x.ico">',
  '<script>parent.postMessage(1)</script>', '<script>top.location = 1</script>', '<script>rect.top.toFixed(1)</script>',
  '<script>var w = window.parent;</script>', '<script>window.parentNode</script>', '<script>document.domain</script>',
  '<script>eval(s)</script>', '<script>page.evaluate(s)</script>', '<script>x.eval(s)</script>', '<script>new Function("a")</script>',
  '<script>var t = typeof Function</script>', '<script>setTimeout("go()", 1)</script>', '<script>setTimeout(function () {}, 1)</script>',
  '<script>String.fromCharCode(1,2,3,4,5,6,7,8,9)</script>', '<script>String.fromCharCode.apply(null, b)</script>',
  '<script>"' + '\\x41'.repeat(12) + '"</script>', '<script>"' + '\\x41'.repeat(11) + '"</script>', '<script>"' + '\\u0041'.repeat(12) + '"</script>',
  '<script>"' + 'QUJD'.repeat(300) + '"</script>', '<script>"' + 'QUJD'.repeat(240) + '"</script>', '<img src="data:image/png;base64,' + 'QUJD'.repeat(3000) + '">',
  '<script>document.createElement("script")</script>', "<script>document.createElement('Script')</script>", '<script>document.writeln("x")</script>',
  '<script>document.createElement("div")</script>', '<script>var s = "a‮b"</script>', '<script>var s = "a⁧b"</script>'
];
function viaBrowser(text) { const g = pack.guard(text); return g.verdict + ':' + g.findings.map((f) => f.rule).sort().join(','); }
async function viaDb(text) {
  const r = (await db.query('select core.page_scan($1) as r', [text])).rows[0].r;
  return r.verdict + ':' + r.findings.map((f) => f.rule).sort().join(',');
}
// The pages of the repo, as they are: examples, the starter kit, the hostile tool.
function pages(dir) {
  return readdirSync(dir).flatMap((n) => { const p = join(dir, n); return statSync(p).isDirectory() ? pages(p) : /\.html$/.test(n) ? [p] : []; });
}
const files = ['examples', 'kit/starter', 'tests/browser/fixtures'].flatMap((d) => pages(join(ROOT, d)));
let same = 0;
const all = snippets.map((t, i) => ['snippet ' + (i + 1), t]).concat(await Promise.all(files.map(async (f) => [f.slice(ROOT.length + 1), await readFile(f, 'utf8')])));
for (const [name, text] of all) {
  const a = viaBrowser(text);
  const b = await viaDb(text);
  if (a === b) { same += 1; } else { check(false, name + ': browser says ' + a + ', the database says ' + b); }
}
check(same === all.length, 'browser and database give the same answer for ' + same + ' of ' + all.length + ' snippets and pages');
check((await viaDb('<p>plain</p>')) === 'pass:', 'a plain page passes');
check((await viaDb((await readFile(join(ROOT, 'tests/browser/fixtures/hostile/index.html'), 'utf8')))).startsWith('refuse:'), 'the hostile tool is refused by the database');

console.log(failed ? '\n' + failed + ' problem(s)' : '\nThe guard\'s two lists are the same');
process.exit(failed ? 1 : 0);
