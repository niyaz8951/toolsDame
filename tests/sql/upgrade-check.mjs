/*
 * tests/sql/upgrade-check.mjs - proves db/upgrade-9-guard.sql: on a database of
 * the version before (the keepers version, db/ at git commit KEEPERS), with a
 * live tool and saved records in it, the upgrade runs once, refuses a second
 * run and any other version, keeps the data, and leaves a database that is the
 * same as a fresh install of db/ today: every function word for word, every
 * table, constraint, index and right, the settings, check.sql "yes", an empty
 * security check.
 * Serves: "Delivery": the upgrade file for the live project. Must not change:
 * it touches no real database. Removed together with the upgrade file.
 *
 * Needs once:  npm install --no-save @electric-sql/pglite   and git (the old files come from git)
 * Run:         node tests/sql/upgrade-check.mjs      (exit code 0 = all passed)
 */
import { readFile } from 'node:fs/promises';
import { execFileSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { PGlite } from '@electric-sql/pglite';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const KEEPERS = '0539368';   // the last commit of the keepers version, as the live project has it (check.sql yes, 2026-11-30)
let failed = 0;
function check(ok, what) { if (!ok) { failed += 1; } console.log((ok ? 'ok    ' : 'FAIL  ') + what); }

const shim = await readFile(join(ROOT, 'tests/sql/local-shim.sql'), 'utf8');
const old = (f) => execFileSync('git', ['-C', ROOT, 'show', KEEPERS + ':db/' + f], { encoding: 'utf8', maxBuffer: 1 << 26 });
async function build(read) {
  const db = new PGlite();
  await db.exec(shim);
  const runner = await read('install.sql');
  const parts = [...runner.matchAll(/^\\ir\s+(\S+)/gm)].map((m) => m[1]);
  await db.exec('begin;\n' + (await Promise.all(parts.map((f) => read(f)))).join('\n') + '\ncommit;');
  return db;
}

// What a database is made of, in words that can be compared.
async function shape(db) {
  const q = async (sql) => (await db.query(sql)).rows.map((r) => Object.values(r).join(' | ')).sort();
  return {
    functions: await q(`select n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')', pg_get_functiondef(p.oid), coalesce(p.proacl::text, '')
                          from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'core' or (n.nspname = 'public' and p.proname like 'dame\\_%')`),
    columns: await q(`select c.relname, a.attname, format_type(a.atttypid, a.atttypmod), a.attnotnull, coalesce(pg_get_expr(d.adbin, d.adrelid), '')
                        from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace
                        left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
                       where n.nspname = 'core' and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped`),
    constraints: await q(`select c.conrelid::regclass::text, c.conname, pg_get_constraintdef(c.oid) from pg_constraint c join pg_namespace n on n.oid = c.connamespace where n.nspname = 'core'`),
    indexes: await q(`select indexname, indexdef from pg_indexes where schemaname = 'core'`),
    tables: await q(`select c.relname, c.relrowsecurity, c.relforcerowsecurity, coalesce(c.relacl::text, '') from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'core' and c.relkind = 'r'`),
    triggers: await q(`select tgrelid::regclass::text, tgname, pg_get_triggerdef(oid) from pg_trigger where not tgisinternal and tgrelid::regclass::text like 'core.%'`),
    settings: await q(`select key, value from core.settings`),
    policies: await q(`select policyname, cmd, qual, with_check from pg_policies where schemaname = 'storage'`)
  };
}

const fresh = await build((f) => readFile(join(ROOT, 'db', f), 'utf8'));
const live = await build(async (f) => old(f));
const upgrade = await readFile(join(ROOT, 'db/upgrade-9-guard.sql'), 'utf8');

// The live project as it is: a space, a tool that is live, saved records.
await live.exec(`
  insert into core.profiles (id, email, name, status, is_it) values ('00000000-0000-4000-8000-00000000aa01', 'it@test.dame', 'It', 'active', true);
  insert into core.spaces (id, name, created_by) values ('sales', 'Sales', '00000000-0000-4000-8000-00000000aa01');
  insert into core.tools (space, id, name, created_by, open_to_space) values ('sales', 'quotes', 'Quotes', '00000000-0000-4000-8000-00000000aa01', true);
  insert into core.tool_versions (space, tool, version, files, total_bytes, created_by) values ('sales', 'quotes', 1, '[{"name":"index.html","size":5,"sha256":"${'a'.repeat(64)}"}]', 5, '00000000-0000-4000-8000-00000000aa01');
  update core.tool_versions set state = 'ready', sealed_at = now() where space = 'sales' and tool = 'quotes';
  update core.tools set live_version = 1 where space = 'sales' and id = 'quotes';
  select core.table_make('t_sales__quotes', 'lines', '[{"name":"title","type":"text"}]');
  insert into core.tool_tables (space, tool, name, sharing, columns, created_by) values ('sales', 'quotes', 'lines', 'team', '[{"name":"title","type":"text"}]', '00000000-0000-4000-8000-00000000aa01');
  insert into t_sales__quotes.lines (owner, updated_by, title) values ('00000000-0000-4000-8000-00000000aa01', '00000000-0000-4000-8000-00000000aa01', 'kept');
`);
const before = (await live.query(await readFile(join(ROOT, 'db/check.sql'), 'utf8'))).rows[0];
check(before.fingerprint === '02ef8fdd3164c6c35fb4ae8514515dec', 'the database of commit ' + KEEPERS + ' is the keepers version (' + before.fingerprint + ')');

// Another version is refused, and nothing changes.
const other = await build(async (f) => old(f));
await other.exec("insert into core.settings (key, value) values ('something_else', 'x')");
let refused = '';
try { await other.exec(upgrade); } catch (e) { refused = e.message; await other.exec('rollback').catch(() => {}); }
check(/not the keepers version/.test(refused) && (await other.query("select to_regclass('core.version_checks') is null as none")).rows[0].none, 'on another version the upgrade refuses and changes nothing');

await live.exec(upgrade);
const after = (await live.query(await readFile(join(ROOT, 'db/check.sql'), 'utf8'))).rows[0];
check(after.final_version === 'yes', 'after the upgrade db/check.sql says yes (' + after.fingerprint + ')');
check((await live.query('select * from core.security_check()')).rows.length === 0, 'the security check finds nothing');
let twice = '';
try { await live.exec(upgrade); } catch (e) { twice = e.message; await live.exec('rollback').catch(() => {}); }
check(/ran before/.test(twice), 'a second run is refused (' + twice.slice(0, 70) + ')');

const a = await shape(fresh);
const b = await shape(live);
for (const k of Object.keys(a)) {
  const missing = a[k].filter((x) => !b[k].includes(x));
  const extra = b[k].filter((x) => !a[k].includes(x));
  check(!missing.length && !extra.length, k + ': the same as a fresh install (' + a[k].length + ')' +
    (missing.length ? '\n        missing: ' + missing.slice(0, 3).map((x) => x.slice(0, 200)).join('\n                 ') : '') +
    (extra.length ? '\n        extra:   ' + extra.slice(0, 3).map((x) => x.slice(0, 200)).join('\n                 ') : ''));
}

// The data is kept, the live tool still opens, and it is "not checked yet".
check((await live.query('select title from t_sales__quotes.lines')).rows[0].title === 'kept', 'the saved records are kept');
check((await live.query("select core.version_check_state('sales', 'quotes', 1) as s")).rows[0].s === 'unchecked', 'the live version is "not checked yet" until IT presses Check them now');
const open = await live.exec(`begin; select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-00000000aa01","role":"authenticated","session_id":"00000000-0000-4000-8000-0000000000aa"}', true);
  set local role authenticated; select public.dame_me(); select (public.dame_tool_open('sales', 'quotes') ->> 'version') as v; commit;`.replace(/\n\s+/g, ' ')).catch((e) => ({ error: e.message }));
check(!open.error && open[4].rows[0].v === '1', 'the live tool still opens after the upgrade' + (open.error ? ' -> ' + open.error : ''));
check((await live.query("select count(*)::int as n from core.audit where action = 'site.upgraded' and detail ->> 'to' = 'guard'")).rows[0].n === 1, 'the audit says the database was upgraded');

console.log(failed ? '\n' + failed + ' problem(s)' : '\nThe upgrade gives the same database as a fresh install');
process.exit(failed ? 1 : 0);
