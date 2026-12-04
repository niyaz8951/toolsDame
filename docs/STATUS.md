# Status

The full history of every delivery is in `docs/CHANGELOG.md`; the reasons are in `docs/DECISIONS.md`. This page says only where things stand now.

## Where we are (2026-12-04)
- **Download the code** (2026-12-04, owner's go, one item past the freeze): on the tool's admin page, any version as a zip of its pages; changed on the person's computer and brought back through the normal upload. Screens only, no database change. DECISIONS "download the code".
- **One upgrade file is waiting: `db/upgrade-9-guard.sql`** (the guard). Until the owner runs it, the live database is the keepers version (`db/check.sql` says no on it, by design). `db/` holds the final files `01` to `11`, `install.sql`, `check.sql` and this one upgrade file.
- **The guard is built** (2026-12-01, owner's go for one phase): the database checks every page itself before it can go live, holds code that hides what it does for IT, watches what a live tool does to the data and pauses it, keeps deleted records 30 days, and the shell stops a misbehaving tool on one screen. SECURITY "The guard"; DECISIONS.
- **Everything in the site book's "Built" list is in the repo and tested locally**: twenty-two SQL test files, twelve browser tests (desktop and 390 px), the hostile-tool test, the guard's rule lists (`tests/guard-rules.mjs`), the upgrade (`tests/sql/upgrade-check.mjs`), the journey of a normal user (`docs/JOURNEY.md`), the F-91W measure (`tests/browser/f91w.mjs`).
- **The F-91W simplification is complete** (2026-12-01): all five items, screens only, no database change.
- **One database** stays, also as the default on IT's platform (owner, 2026-12-01; DECISIONS). One open tool keeps at most 6 database calls under way at a time.
- **Relay** stays parked on the branch `relay-parked` (owner, 2026-11-30), to come back after IT approves the basics.
- **Feature freeze** again after the guard (the owner lifted it for that one phase). No new feature until the steps below are done.

## The plan, in order
0. **The guard on the live site** (owner, now): paste `db/upgrade-9-guard.sql` into the SQL editor (whole file, once); the last result must be empty; then `db/check.sql` must say `yes`. On the IT admin page, Health: press **Check them now** once (the pages live today are checked too). Name a **second IT admin** if there is only one: nobody lets his own held upload through. Then upload one page with `eval` in a test tool and see it wait for IT.
1. **Live site in step with the repo** (owner). Done 2026-11-30: database final, minimum password length 12, Security Advisor clear. Still to do: MFA on GitHub and Supabase; secret scanning and push protection on for the repo. Then walk one tool on the live site: build, use, change a field, roll back, share with a second space.
2. **Repo clean-up** (done 2026-11-30): all upgrade files removed after they ran, database files numbered 01 to 10, this page reduced to the present.
3. **The F-91W simplification** (owner's go 2026-11-30; screens only, no database change). **Done 2026-12-01**, all five items: Add a tool asks for the name only; the Data tab shows only the names people see; the Build page shows only what is needed (Undo last change, no paste box); fewer parts (IT admin 4, space admin 3, tool admin 3) with History as one window; the room of a space as one bar inside Health. Also: the site book off the hub (a button on IT admin), a member with one space lands on its tools. Measured by `tests/browser/f91w.mjs`: fewer than 20 things to press per part, no database word on an admin screen.
4. **The site book** (2026-12-01): brought up to date with the repository; new chapters "The database: every question" and "How the site is built and changed". Still to do: **down to size**: the five-minute presentation and "What a reviewer asks", reread against the screens of step 3.
5. **Proof with people** (owner): the journey on the live site, then five colleagues for an hour each, without help; every question they ask is a screen to fix.
6. **Hand-over to IT**: `docs/IT-GUIDE.md` (still missing), the repo, `db/`, the tests, the book, `docs/RUNBOOK.md`. IT-GUIDE must carry the three settings Supabase gives today and IT makes itself on its servers: a time limit per call (`statement_timeout`, about 8 seconds), a limit of calls per person at its gateway, a connection pool in front of the database. And for the guard: the page policy sent as a header with a report address into IT's log (blocked attempts then reach IT); who in IT owns the guard's rule list and the two limits; the guard's audit lines forwarded to the SIEM. Book: "The database: every question", Moving to IT's servers.

## Later, after IT's approval
A second person approving before Make live; pinned notes and ideas on every page; Word and PDF on the shelf (checked by IT first); the SQL console for space admins; Relay.

## Left for IT's database at hand-over (wording only)
Three sentences of the database still name screens from before the F-91W review: `db/05_spaces_tools.sql` ("the Quota part of this page", shown by the page as "under Health"), `db/09_quotas.sql` twice ("IT admin > Quotas"; an IT admin no longer sees the button that leads there). Changed with the next database delivery, not on their own.

## With every delivery
Run `node tools/stamp.mjs` (stamp and database address). A change to the database: change the file of its subject in `db/`, put the new fingerprint in `db/check.sql`, and bring `db/upgrade-N-subject.sql` (only the change) for the live project; `node tests/sql/run-local.mjs` must pass. The next delivery after it ran on the live project removes it.

Besides this file and the changelog: update the chapter of the site book the change touches (`book/*.md`) and add a line to `book/10-notes.md`.

**Rule for database use (owner, 2026-11-27):** the database is for what people enter and what must be checked per person. What the site is made of (pages, kit, help, the book) stays a file, because IT moves the whole site to its own servers and domains. Do not put site content into tables.

## Changes tools must know
- **Save check:** `Dame.table(...).update` can fail with the code `changed` when someone else changed the record since the tool last read it; nothing is written. Reading the record again lets the person save.
- **Rename:** a renamed field comes in each row under its new name and, while the old name is kept, under the old one too.
- **Retire:** a retired field no longer comes with a row; a retired table refuses every call with a sentence. The site refuses to retire what the live version uses.
