# Status

The full history of every delivery is in `docs/CHANGELOG.md`; the reasons are in `docs/DECISIONS.md`. This page says only where things stand now.

## Where we are (2026-11-30)
- **The live database is one file behind.** `db/check.sql` on the live project said `yes` for the version before the keepers delivery (fingerprint `f1386e32203667e0f467aaf828156571`, 298 parts), so upgrade files 1 to 7 are removed. Waiting: `db/upgrade-8-keepers.sql` (a share for picked people, keepers in the other space, a tool's manager may share), then `tests/sql/shares_test.sql` ("208 passed, 0 failed") and `db/check.sql` must say `yes`. `db/` holds the final files `01` to `10` and that one upgrade.
- **Everything in the site book's "Built" list is in the repo and tested locally**: twenty SQL test files, ten browser tests (desktop and 390 px), the hostile-tool test, the journey of a normal user (`docs/JOURNEY.md`).
- **Relay** is parked under the git tag `relay-2026-11-27`, to come back after IT approves the basics.
- **Feature freeze.** No new feature until the steps below are done.

## The plan, in order
1. **Live site in step with the repo** (owner). Database: paste `db/upgrade-8-keepers.sql`. Still to do: Supabase > Authentication, minimum password length 12; Supabase > Advisors > Security, no errors; MFA on GitHub and Supabase; secret scanning and push protection on for the repo. Then walk one tool on the live site: build, use, change a field, roll back, share with a second space.
2. **Repo clean-up** (done 2026-11-30): upgrade files 1 to 7 removed, database files numbered 01 to 10, Relay branch kept as a tag, this page reduced to the present.
3. **The F-91W simplification** (on the owner's go, one item at a time; screens only, no database change): the Data part shows only names on screen, must be filled in and hidden; "Add a tool" asks for the name only; fewer tabs (IT admin 4, space admin 3, tool admin 3, one audit); the quota as one bar inside Health; versions only once there are two, with "Undo last change"; the site book off the IT hub; a member with one space lands on its tools. Test: no database word on an admin screen, under 20 clickable things per screen.
4. **The site book down to size**: the five-minute presentation and "What a reviewer asks", reread against the screens of step 3.
5. **Proof with people** (owner): the journey on the live site, then five colleagues for an hour each, without help; every question they ask is a screen to fix.
6. **Hand-over to IT**: `docs/IT-GUIDE.md` (still missing), the repo, `db/`, the tests, the book, `docs/RUNBOOK.md`.

## Later, after IT's approval
A second person approving before Make live; pinned notes and ideas on every page; Word and PDF on the shelf (checked by IT first); the SQL console for space admins; Relay.

## With every delivery
Run `node tools/stamp.mjs` (stamp and database address). A change to the database: change the file of its subject in `db/`, put the new fingerprint in `db/check.sql`, and bring `db/upgrade-N-subject.sql` (only the change) for the live project; `node tests/sql/run-local.mjs` must pass. The next delivery after it ran on the live project removes it.

Besides this file and the changelog: update the chapter of the site book the change touches (`book/*.md`) and add a line to `book/10-notes.md`.

**Rule for database use (owner, 2026-11-27):** the database is for what people enter and what must be checked per person. What the site is made of (pages, kit, help, the book) stays a file, because IT moves the whole site to its own servers and domains. Do not put site content into tables.

## Changes tools must know
- **Save check:** `Dame.table(...).update` can fail with the code `changed` when someone else changed the record since the tool last read it; nothing is written. Reading the record again lets the person save.
- **Rename:** a renamed field comes in each row under its new name and, while the old name is kept, under the old one too.
- **Retire:** a retired field no longer comes with a row; a retired table refuses every call with a sentence. The site refuses to retire what the live version uses.
