# Runbook (demo)

How to run, check and deliver. Grows with each phase; the hand-over notes for IT come in phase 6.

## Open the site on your computer
Needs Node.js 18 or newer. Nothing to install.
```
node tools/serve.mjs
```
Open `http://127.0.0.1:8080/toolsDame/`. Stop with Ctrl+C.

## Run the checks
```
node tests/phase0.mjs
```
"All checks passed" and nothing marked FAIL.

## All checks before a delivery
```
npm install --no-save @electric-sql/pglite playwright-core     (once; test tools only)
node tests/phase0.mjs
node tests/sql/run-local.mjs
node tests/guard-rules.mjs        (the guard's two rule lists are the same)
node tests/browser/phase1.mjs
node tests/browser/phase2.mjs
node tests/browser/phase3.mjs     (includes the hostile-tool test)
node tests/browser/phase4.mjs
node tests/browser/accounts.mjs
node tests/browser/quotas.mjs
node tests/browser/shares.mjs
node tests/browser/guard.mjs      (the guard: held, paused, put back, stopped on the screen)
node tests/browser/journey.mjs
node tests/browser/f91w.mjs
node tests/browser/company.mjs    (the rehearsal)
```
With an upgrade file waiting: `node tests/sql/upgrade-check.mjs` too.

## Switch on GitHub Pages (once)
1. Repo > Settings > Pages.
2. Source: Deploy from a branch. Branch: `main`, folder `/ (root)`. Save.
3. Wait a minute or two, then open the address Pages shows.
4. The start page must show the DAME bar and "Database address is set".

## The time limit for one call
Supabase stops a signed-in call after 8 seconds; the site relies on it (book, The database: One tool cannot slow the rest). To see it is set, in the SQL editor:
```
select rolname, rolconfig from pg_roles where rolname in ('authenticated', 'anon');
```
`authenticated` must show `statement_timeout=8s` (or less). If it shows nothing, ask before setting it: it is a project setting, not part of `db/`.

## The Supabase project
- Only the project URL and the publishable key are written down, in `kit/v1/config.js`.
- The secret key, service role key and database password stay with the owner. Never in a file, a chat or a screenshot. If one leaks: rotate it at once in Supabase and note it in `STATUS.md`.

## Supabase settings (once)
- Authentication > URL Configuration > Site URL: the Pages address of this site.
- Data API settings > Exposed schemas: only `public`.
- Optional, stronger: Authentication > password settings > minimum length 12 (the page already asks for 12).

## The database
Everything is in `db/`, once: read `db/README.md`.
- A new, empty database: `psql "<connection>" -f db/install.sql`, or paste `db/01` to `db/11` into the SQL editor in number order. It refuses to run where schema `core` exists. The last result must be an empty table (`core.security_check()`), and `db/check.sql` must say `yes`.
- Is a database the final version: paste `db/check.sql`. One row, `yes` or `no`.
- Tests: any file of `tests/sql/`, pasted into the SQL editor: first row "N passed, 0 failed". Each test undoes everything it does. Then Advisors > Security: no errors.
- A change: the file of its subject in `db/` is changed, `db/check.sql` gets the new fingerprint, and the live project gets `db/upgrade.sql` (only the change), removed again by the next delivery.

## The guard (db/10_guard.sql)
What it does: SECURITY, "The guard". Everything below is done on the site's pages; no SQL.
- **A version waits for IT** (Health: "version N waits for you"). Open the tool's admin page, Build. Read what the site found (the lines under the note) and, with Open the preview, the page itself. If the code only does what the tool says: write in one sentence what you looked at and press **Let version N go live**; its manager then presses Make live. If not: leave it, and tell the manager to give the AI the points shown. You cannot let your own upload through: another IT admin does.
- **A tool is paused** (Health, in red). Open its admin page: the note says why, and who deleted how many records. If the records should come back, the manager (or you) presses **Put them back**. If a page before was fine, the manager presses Undo last change. Then write in one sentence what you looked at and press **Start the tool again**. To pause a tool by hand: **Pause this tool** on its admin page, with the reason people will read.
- **A tool was stopped on a screen** (Health). Its History says who and why. It pauses nothing. If it repeats, open the tool as its user would, and ask its manager.
- **A page was refused by the check this week** (Health, IT only). The builder stops such a page before upload, so somebody sent it around the builder. History says who.
- **After an upgrade, or new rules**: Health shows live pages "not checked against today's rules". Press **Check them now** once. A page that breaks a new rule stays live; you decide whether to pause it.
- **The two limits**: IT admin > Settings > The guard. 300 changes a minute and 100 deletions in 10 minutes suit people; a tool that imports or clears large lists on purpose may need more.
- **Changing a rule** (for IT's developers): change it in `core.guard_rules()` (`db/10_guard.sql`) and in `GUARD` (`kit/v1/pack.js`), word for word; raise `core.guard_rules_version()` and `GUARD_VERSION`; add a case to `tests/sql/guard_test.sql`; run `node tests/guard-rules.mjs` and `node tests/sql/run-local.mjs`. Every live page is then "checked with older rules" until IT presses Check them now.

## First IT admin (once)
Request access and sign in on the site, then in the SQL editor: `select core.make_first_admin('your email');`. Later IT admins are named on the IT admin page.

## People
- A leaver: IT admin > People > Switch off (press twice). He is out at his next click.
- Locked-out last IT admin: no page can fix it by design. The owner runs in the SQL editor: `update core.profiles set status = 'active', is_it = true where email = '...';` and notes it in `STATUS.md`.
- Forgotten password: Supabase dashboard > Authentication > Users > send password recovery (no page for it in the demo yet).

## Every delivery
The checklist at the end of `SECURITY.md`, then update `STATUS.md` and `CHANGELOG.md`.
