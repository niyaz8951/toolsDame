# Status

## Built
**Phase 0 (2026-11-26): done.** Skeleton, kit, local server, docs.

**Phase 1 (2026-11-26): done, confirmed by the owner on the real project.** Sign-in, request access, approval, hub, IT admin.

**Phase 2 (2026-11-26): done, confirmed by the owner on the real project.** Spaces and tools.

**Phase 3 and 3b (2026-11-26): SQL run by the owner; pages work on the real project. A real upload to the file store is not yet confirmed.** The sealed frame, versions, the guided builder, building blocks, the shelf.

**Phase 4 (2026-11-26): built and tested locally. Not yet run on the real Supabase project.** Tables from the site, the one data service, the test space.

**Hardening and the department rehearsal (2026-11-26): built and tested locally. Not yet run on the real project.**
- Who may ask for access (email domains), sign-ins in the audit.
- Downloads through the site with an allow-list; a request limit per tool; script errors shown to the tool's manager.
- The builder: "I already have a page", plain HTML styled like the site, "Open the preview" and "Make live" right after the upload.
- `tests/browser/company.mjs`: seven departments, 14 tools, 1,176 cross-department tries, all refused. Write-up: `docs/IT-REVIEW.md`.
- The builder is a guide: two choices ("Use a ready-made page" was removed on 2026-11-27), then one step at a time; a database question in plain words; every link a button; pages load about twice as fast.
- The look of the DAME hub: palette, mark, movement, a day and night button that tools follow.
- The information button on every page, a usage guide per tool, IT adds a person by email.
- A review window for the database tables of an uploaded page (add columns before they are made); colour and icon of a space.
- New user with username and temporary password; the site book (`book.html`).
- The finish: one-line bar with an account button, admin pages as tabs (one part at a time, kept in the address), a tool's managers and delete folded, finger-sized targets, notch-safe pages, plain dates. No SQL.
- IT admin, Spaces: "Add a space" on top, one tile per space, and a window per space where it is changed or deleted. No SQL.
- Space admin, Tools: the same way ("Add a tool", a tile per tool, a window per tool). Icons picked from 90 pictures. Back buttons lead to the page the person came from. No SQL.
- **Accounts (2026-11-27): built and tested locally.** My account (details, password, access, sign-ins); IT's person window (correct, reset password, switch off, role); a temporary password counts 7 days and must be shown again to finish.
- **IT admin reaches every space and tool (2026-11-27): built and tested locally. Needs `db/upgrade.sql` on the live project.** IT acts as admin of every space; opening a tool it is not named in is audited; private rows stay with their owner.
- **Quotas (2026-11-27): built and tested locally.** Per space: 10,000 rows, 10 tools, 10 tables a tool, 60 columns a table by default. IT admin, Quotas: "Change the default", a tile per space, limits and requests in the space's window. Space admin, Quota: what is used, a warning from 80%, "Ask IT for more".
- The fix request for a refused page is one complete text (points, rules, database rules, the page); a design of its own and data outside the tables stop the upload. No SQL.
- **The site book (2026-11-27):** shown to IT admins only (hub card and book page); stays in `book/`. In pictures: a 5-minute chapter of eleven slides, seven kinds of picture drawn from text (`:::kind` blocks), topic nodes, laser, spotlight and pen while presenting. Reread against the repo: 27 chapters in four parts, with a new part "What a reviewer asks" (threats, sharing of rights, data handling, running it). No SQL.
- **One database, final version (2026-11-27): `db/`.** Nine files by subject plus `install.sql` (one transaction) and `check.sql` (is a database this version? yes or no). Every function once, every table in its final form, the ten Supabase stand-ins marked `SUPABASE:`. Proved identical to the twelve step files that built the demo before they were removed (they are in the repository's history). The pages lost the "not switched on yet" branches that only served a half-built database. Read `db/README.md`.
- **The Data page as a sheet (2026-11-27): built and tested locally. Needs `db/upgrade.sql` on the live project.** Each table drawn like a spreadsheet with made-up example rows (saved rows are never shown), "+ Column" at the end, an x on each column to remove it after typing its name (new `dame_table_drop_column`), the five site columns on request, a new table drawn as it is typed, and a request for the AI after each change.
- **My shortcuts (2026-11-27): built and tested locally. Needs `db/upgrade.sql` on the live project.** Tools pinned from their space, at most 12, shown first on the hub. Pages carry a delivery stamp so browsers fetch new files without Ctrl+F5 (`node tools/stamp.mjs` before each delivery).
- **Relay: built on 2026-11-27, parked on 2026-11-29.** Work passed from team to team, My work and the chain on the hub. Taken out to keep the site basic until IT approves it. Kept whole on the git branch `relay-parked`. `db/upgrade.sql` removes it from the live database.
- **A share for picked people, with keepers (2026-11-30): built and tested locally. Needs `db/upgrade-8-keepers.sql` on the live project.** On the tool's page, Access > Spaces (and on the tool's tile of the space admin page): share with a space for everyone there, or only for people picked by their side. The admins of the other space pick; the tool's side can name more keepers there. A keeper presses "Who has it" under the shared tile, gives the tool to people of his own space up to the level of the share, and cannot change the tool. A tool's manager may now share and end a share.
- **A tool shared with a second space (2026-11-29): built and tested locally. Needs `db/upgrade.sql` on the live project.** One tool, one database, a tile in both spaces. The admin of the tool's space (or IT) shares it from the tool's window at "read" or "contribute"; the other space's admin can take the tile out; ending a share deletes nothing.
- **The Build page for basic users (2026-11-30): built and tested locally. No SQL.** "Start from nothing" (four questions, answers in one look, Download the AI instructions) or "I have an HTML page"; a page that does not fit gets one red line and three steps, the new page dropped right there; a tool that keeps records must list, open and change them (the check refuses one that does not); the usage guide comes inside the page and goes to Guide at the upload. Word and PDF: shown as not on the site yet; libraries wait for IT's check in the sealed frame.
- **Clean-up (2026-11-27): tested locally; nothing on screen changes, no SQL.** Windows, tiles, text fields, fact lines and ids from names come from the shared parts of `kit/v1/shell.js`; the Data part of the tool admin page is `pages/admin-tool-sheet.js`; the database address is written only in `kit/v1/config.js` and `node tools/stamp.mjs` puts it into the pages' policies.
- Tests, all passing locally: twenty SQL test files by subject (1,725 cases) on the database built from `db/`, nine browser tests, the hostile-tool test (33 attempts).

**What is most likely to need a fix on the real project:** the first real upload to Supabase Storage (step 6 below). Locally the file store is a stand-in. If "Upload as a new version" fails, send the exact message on screen.

## The owner does now, in this order
**Before any new feature:** prove what is built on the real project: N1 to N4, then steps 1 to 10 (step 6 is the first real upload to the file store). New work waits until these pass.

Clean-up (2026-11-27): nothing to paste. On the site, open IT admin > Spaces and press a tile, open a tool's admin page > Data: each should look and work as before.

Back to the basics and shared tools (new, 2026-11-29):
- N0. **SQL editor, eight files in this order.** First `db/upgrade-1-shares.sql` (the former `db/upgrade.sql`; if you ran it already it stops with "This upgrade was already run" and changes nothing: go on). Then `db/upgrade-2-fields.sql`, then `db/upgrade-3-retire.sql`, then `db/upgrade-4-rename.sql`, then `db/upgrade-5-savecheck.sql`, then `db/upgrade-6-records.sql`, then `db/upgrade-7-health.sql`, then `db/upgrade-8-keepers.sql` (each: the security check must show no rows; after the eighth the last result must say `yes`; the second to eighth can be pasted again without harm). Then paste `tests/sql/fields_test.sql` ("54 passed, 0 failed") `tests/sql/retire_test.sql` ("62 passed, 0 failed") , `tests/sql/rename_test.sql` ("51 passed, 0 failed") , `tests/sql/save_check_test.sql` ("14 passed, 0 failed") , `tests/sql/data_view_test.sql` ("36 passed, 0 failed") and `tests/sql/health_test.sql` ("25 passed, 0 failed").
- N1. About the first file (`db/upgrade-1-shares.sql`): It removes Relay (its sample flows and items are deleted; nothing else) and adds shared tools. The security check must show no rows and the last result must say `yes`. If it stops with a message instead, send the message.
- N2. **SQL editor:** paste `tests/sql/shares_test.sql`, Run: first row "208 passed, 0 failed" (after `db/upgrade-8-keepers.sql`). The test undoes everything it does.
- N3. **On the site:** the hub shows My shortcuts and Spaces; My work, the chain and Relay are gone.
- N4. **Share a tool.** You need two spaces and a tool in the first. Space admin of the first > press the tool's tile > **Share with another space** > pick the second space > **Share**. With a trial account that is a member of the second space only: open the second space, the tile is there marked "Shared by ...", open it. Then in the first space press **Let them add rows**; the trial account adds a row; you see it from the first space. Last: **End share** twice; the tile is gone from the second space and the row is still there.
- N4b. **Share for picked people.** As a tool's manager: the tool's page > Access > Spaces > pick the second space, "Contribute", "Only people picked by their side" > **Share**. Under **Keepers and people** find a member of the second space and press **Name as keeper**. Signed in as that keeper: open the second space, press **Who has it** under the tile, press **Give** next to a colleague. The colleague sees the tile; a third member of that space does not. Back as manager: **Make it read only**; the colleague can no longer add a record.

1. **SQL editor:** paste all of `db/check.sql`, Run.
   - `yes`: the live database is the final version. Go on with step 2.
   - `no`: send the row. The live project missed some of the earlier step files. Either I send one `db/upgrade.sql` for exactly what it misses, or, since the demo holds sample data only, start a fresh Supabase project and run `db/01` to `db/10` there (then `select core.make_first_admin('your email');`).
2. **SQL editor:** paste any test file of `tests/sql/` (for example `accounts_test.sql`), Run. First row: "... passed, 0 failed". The tests undo everything they do.
3. **On the site** (Ctrl+F5 first), three things to try: (a) the round button top right > **My account**: save a job title, then change your password; (b) IT admin > Add a person > **New user**, make a trial account; People > **Open** it > **Generate** > **Reset password** twice; (c) in a private window sign in as the trial account with that temporary password and choose a new one. If (b) or (c) fails, send the exact message: these write into Supabase's own sign-in tables. IT admin > **Quotas**: press a tile, set its rows to 100, **Save these limits**, then **Back to the site's default** twice.
4. **On the site** (Ctrl+F5 first): IT admin > Site settings > **Who may ask for access**: type the work email domain(s), Save. Empty means anyone may ask.
5. IT admin > Spaces > **Make a test space**, press its tile, then **Open its admin page**.
6. Press the **Converter** tile, then "Build and access", **I have an HTML page**, choose `examples/converter/index.html` from the repo, **Next: upload**, **Upload as a new version**, then **Make live** twice. Open it from the hub.
7. Press the **Tracker** tile, "Build and access", **Start from nothing** (or bring a page that declares its tables), **Create the tables**, **Next: upload**, **Upload as a new version**, **Open the preview**, add a row; back on the admin page **Make live** twice. Open it from the hub and add a real row.
8. Optional, a real department tool: make a space, a tool, and upload any file from `examples/departments/`.
9. **Supabase > Authentication:** set the minimum password length to 12.
10. **Supabase > Advisors > Security:** no errors. Send any warning text.

If a step fails, send the exact message on screen.

## With every delivery
Run `node tools/stamp.mjs` (stamp and database address). A change to the database: change the file of its subject in `db/`, put the new fingerprint in `db/check.sql`, and bring `db/upgrade.sql` (only the change) for the live project; `node tests/sql/run-local.mjs` must pass. The next delivery after it ran removes `db/upgrade.sql`. 

Besides this file and the changelog: update the chapter of the site book the change touches (`book/*.md`) and add a line to `book/10-notes.md`.

**Rule for database use (owner, 2026-11-27):** the database is for what people enter and what must be checked per person. What the site is made of (pages, kit, help, the book) stays a file, because IT moves the whole site to its own servers and domains. Do not put site content into tables.

## Still needed from the owner
- `docs/IT-GUIDE.md`.
- MFA on GitHub and Supabase; secret scanning and push protection on for the repo.
- A "go" for health, or for another item of "What is pending" below.

## Next
**R1 to R7 done (2026-11-30), tested locally.** R1: Data is for looking. R2: field settings on the site (name on screen, help line, order, must be filled in, hidden, the choices of a list), `Dame.fields` in the kit, required enforced by the database; needs `db/upgrade-2-fields.sql` on the live project (N0 above). R3: retire instead of delete (fields and tables), only what the live page does not use, only the retired deleted for good, versions record what their page uses, preview / Make live / roll back bring back what a version needs; needs `db/upgrade-3-retire.sql`. R4: rename a field in the database from Fields (values stay; the old name still answers until given up); needs `db/upgrade-4-rename.sql`. R5: "Improve this tool" on a built tool (three questions; a new field on a tool that draws its fields from the site is applied with no AI and no upload; a change in how the tool works goes to the AI with the page as it runs today); no SQL of its own. R6: a save on a record that someone else changed meanwhile is refused, for every tool; needs `db/upgrade-5-savecheck.sql`. R7: the journey of a normal user, walked in a browser and written up in `docs/JOURNEY.md` (nine points found, six fixed, three open). **The build list of the review is complete.** After it (2026-11-30): the saved records on the Data part for the people who look after a tool, with CSV export, audited; a private table stays closed unless made open to managers when it is built; needs `db/upgrade-6-records.sql`. Next is the owner's: paste the six upgrade files on the live project, walk the journey there, then take the site to IT.

**Architecture review (2026-11-30): `docs/ARCHITECTURE-REVIEW.md`.** Written before any further building. Its build list R1 to R7 (Data tab view-only, field settings on the site, retire instead of delete, rename, "Improve my tool", the two-people save check, the journey test) waits for the owner's go, step by step.

## What is pending (checked against the repo on 2026-11-30, after the review's build list)

**The owner's, no code:**
- `db/check.sql` on the live project must say `yes` (all eight upgrade files in). Supabase > Advisors > Security: no errors. Minimum password length 12.
- MFA on GitHub and Supabase; secret scanning and push protection on for the repo.
- `docs/IT-GUIDE.md` (the target design IT will run) is still missing from the repo.
- Walk `docs/JOURNEY.md` on the live site with a test tool; then five real colleagues for an hour.

**Discussed and not built, in the order proposed:**
1. ~~Health~~ **done 2026-11-30**: the first part of the IT admin page (the whole site) and a part of every space's admin page; needs `db/upgrade-7-health.sql`.
2. **A second person approving before Make live.** Named in every review as the gap in change management.
3. **Phase 5**: pinned notes and ideas with votes on every page; the AI prompt shown to all members when IT sets it so. The information button is built.
4. **The Data part like Microsoft Lists**: name, order, required and hide in the head of each column instead of the Fields box; a filter per column.
5. **The open points of `docs/JOURNEY.md`**: two of three closed on 2026-11-30 with the health delivery (the line under Versions; the database's sentences). Open: Fields on a phone.
6. **Word and PDF** on the shelf: each library tried in the sealed frame and checked by IT first.
7. **The whole site's export and backup.** A table's records can be exported as CSV since 2026-11-30; a backup of everything is IT's on its own servers.
8. **Phase 6 remains**: the SQL console for space admins; a quota by size and for stored files; the stored files of a deleted tool; the shelf library checked against a vulnerability list at each release; the hand-over notes for IT.

**To be brought up to date:**
- **The site book** (`book/`). The chapters on building, data, releases, security and the notes were updated with each delivery of 2026-11-30. The five-minute presentation, the status chapter and the numbers in the pitch were not reread as a whole after twelve deliveries in one day. The owner asked for the book to be kept current with every change: it needs one reread against the repo.
- `docs/BEDROCK.md` does not yet list the additions to contract 4 and 5 made on 2026-11-30 (`Dame.fields`, field settings, retire, rename, "managers see", the save check). Additions only; nothing was broken.

**Tests that are thin:** "Improve this tool" for a tool with its own list of fields (the AI route after Apply) is built and not walked by a browser test. One check of `tests/browser/phase4.mjs` failed once on timing.

**Decided against, or parked:** changing a field's kind (add a new field, retire the old); changing records in the admin grid; an automatic purge of retired data; Relay (on the branch `relay-parked`, after IT's approval).

**Later, noted:** charts as a built-in block of the kit; file columns and `Dame.files`; old `.xls` files; row edits in the audit (rows carry who and when).

## Changes tools must know
**From R6 (2026-11-30):** `Dame.table(...).update` can fail with the code `changed` when someone else changed the record since the tool last read it; nothing is written. A tool that shows `error.message` needs no change; reading the list (or the record) again lets the person save.

**From R4 (2026-11-30):** a renamed field comes in each row under its new name and, as long as the old name is kept, under the old one too; saving, sorting and filtering accept both. A tool needs no change.

**From R3 (2026-11-30):** a retired field no longer comes with a row and cannot be saved, sorted or filtered on; a retired table refuses every call with a sentence. Neither happens to a live tool by accident: the site refuses to retire what the live version uses.

**From R2 (2026-11-30), additions only:** `await Dame.fields('table')` gives a table's fields as the site holds them. Saving can fail with "Fill in ..." when the manager made a field required; a tool that shows `error.message` needs no change. Tools built before keep working; they show their own names and order until rebuilt.

**From 2026-11-30:** a page that declares tables and adds rows must also read them back (`.list` or `.get`) and change them (`.update`); otherwise the upload is refused. A page may carry its usage guide in `<script type="text/plain" id="dame-guide">`. Live versions are not touched.

**From the quotas (2026-11-27):** `Dame.table(...).add` can fail with the code `quota_full` when the space has used its rows; the message says what to do, so a tool that shows `error.message` (as the starter kit asks) needs no change. A tool may have 10 tables by default (before: 30); existing tables stay.

**From 2026-11-27 the check refuses** (before: noted) own colours, pop-up boxes (`alert`, `confirm`, `prompt`), a call to a server, cookies, a changed `--dame-` variable other than `--dame-accent`, and more than 3000 characters of own styles. Live versions are not touched; the rule applies at the next upload.

Additions only: `Dame.table` now works, `Dame.people()`, the `dame-tables` block that declares a tool's tables. From this delivery: `Dame.download` saves only these kinds of file: xlsx, xlsm, csv, txt, json, pdf, png, jpg, jpeg, docx, pptx, xml, md.
