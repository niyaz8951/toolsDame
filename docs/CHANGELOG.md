# Changelog

Newest first. One entry per delivery: what changed, what the owner must do.

## 2026-12-04 - Download the code of any version
Owner, 2026-12-04: managers should be able to take a tool's code, change it on their own computer and make it live through the existing process; "lets just allow download ... that should be enough". Reasons: DECISIONS, "download the code".
- **Download the code** on the tool's admin page, beside Open the tool: the live version (or the preview, before anything is live) as `<tool>-v<n>.zip`. **Download** on every row of All versions, for any older version.
- The zip holds the version's stored pages at the top, each proved against the fingerprint fixed at upload: what is in the zip is exactly what was checked and runs. A page changed behind the site is not downloaded; the person is told to tell IT.
- After the download the page says how to bring it back: change the page, then "I have an HTML page" with the zip or the page. Same check, preview and Make live as any upload; people keep the tool as it is until Make live.
- The note of an upload is now asked as **What changed** (it was "Note for this version") and shown in All versions, so the list reads as a history.
- Who: whoever looks after the tool (its managers, the space admins, IT), the same people the file store already lets read every version. Members and the keepers of another space do not reach the tool admin page.
- **No database change**: no new function, no new right, no SQL to paste. The zip is made in the browser with its own packing (no library).
- Tests: `phase3.mjs`, desktop and 390 px: the button, the live version downloaded with both pages, each page byte for byte the stored one, any older version from the list, the site reads its own zip back, a zip changed at home passes the check and becomes the preview while readers keep the live tool, What changed in the list, a reader cannot read an older page, a tampered page is not downloaded. `phase0`, `f91w`, `journey`, `guard`, `phase4`, `shares` pass as before.
- Files: `admin/tool.html`, `pages/admin-tool.js`, `help/admin-tool.md`, `tests/browser/phase3.mjs`, `tests/README.md`, docs (DECISIONS, STATUS, CHANGELOG), the site book (`16-releases.md`, `10-notes.md`).
- **SQL to paste**: none. `db/upgrade-9-guard.sql` is still waiting from the last delivery.

## 2026-12-01 - The guard: the site checks every page itself, and watches live tools
Owner, 2026-12-01: "yes make it in one phase ... built best ideas now and let IT master it, but we must ensure things and guidelines are in place". Reasons: DECISIONS, "the guard".
- **The database checks every page** before a version is closed (`dame_version_scan`): from the page's text, after proving it is the stored file (SHA-256 and size). Refused: never closed, never live. Held: the preview, waits for IT. `dame_version_seal` refuses a page that was not checked; `dame_version_make_live` refuses a version that did not pass today's rules (`core.version_may_go_live`). 18 rules, one list (`core.guard_rules`).
- **IT lets a held version through** (`dame_version_clear`), with a sentence; not a refused one, not his own upload.
- **The watch in the data service** (`core.guard_watch` in `dame_rows_update` and `dame_rows_remove`): too fast refused; many deletions or overwrites of other people's records pause the tool (`core.guard_pause`). Paused: `dame_tool_open` and every live data call refuse with the reason (code `paused`). `dame_tool_pause`, `dame_tool_unpause` for IT. Limits under IT > Settings (`dame_guard_settings_get`, `_set`).
- **Deleted records kept 30 days** (`core.removed_rows`), put back by a manager (`dame_removed_list`, `dame_removed_restore`).
- **The watch on the screen** (`pages/tool.js`): the line is cut after 100 slowed, 20 unknown or 60 refused requests in a minute; the person reads why; one audit line (`dame_tool_signal`, which pauses nothing).
- **Pages**: the Build part shows the guard's note only when there is something to say (waits for IT with what was found; paused and why; checked with older rules with "Check it now"; who deleted how many with "Put them back"); IT gets "Let version N go live", "Start the tool again", "Pause this tool". The versions list says Waits for IT / Refused by the check / Let through by IT / Not checked yet. Make live, Roll back and Undo check an unchecked version first by themselves. The builder says at once when IT will look first. Health: paused, waiting for IT, broken rules, stopped on screens, refused uploads; IT's "Check them now". IT Settings: the guard's two limits. History: the guard's lines in words.
- **The AI is told** (`kit/ai-prompt.md`, rules 4 and 11): no beacon, WebRTC, `parent`/`top`; write all code out plainly.
- **Database**: new `db/10_guard.sql`; `db/10_rights.sql` is now `db/11_rights.sql` (unchanged); `02_tables.sql` (four tables, three columns on `core.tools`, two settings); `06_releases.sql`, `07_data.sql`, `08_health.sql` (the functions above). New fingerprint in `db/check.sql`. **`db/upgrade-9-guard.sql`** for the live project, made by script from the final files.
- **Tests**: new `tests/sql/guard_test.sql` (163 cases: every rule, who may check, refused never live, held and cleared, own upload, older rules, too fast, pause by deletions and by overwrites, putting back, IT only starts again, reports, delete with cleanup); `tests/guard-rules.mjs` (the two lists equal, 77 snippets and pages answered the same); `tests/sql/upgrade-check.mjs` (the upgrade on the keepers version gives a fresh install, word for word, data kept); `tests/browser/guard.mjs` (the whole guard in a browser at desktop and 390 px). Changed: `releases_test`, `rename_test`, `retire_test` check their pages; `phase3.mjs`: a manager going around the page's checks is now stopped by the database; the hostile tool is put live "as if every check missed it" by the test itself, and its flood now gets the line cut. All earlier tests pass.
- Files: `db/02_tables.sql`, `db/06_releases.sql`, `db/07_data.sql`, `db/08_health.sql`, `db/10_guard.sql` (new), `db/11_rights.sql` (renamed), `db/install.sql`, `db/check.sql`, `db/upgrade-9-guard.sql` (new), `db/README.md`, `db/01_base.sql` (comment), `kit/v1/pack.js`, `kit/v1/shell.js`, `kit/v1/shell.css`, `kit/ai-prompt.md`, `pages/tool.js`, `pages/admin-tool.js`, `pages/admin-it.js`, `pages/health.js`, `admin/tool.html`, `admin/it.html`, `help/admin-tool.md`, `help/admin-it.md`, `help/tool.md`, docs (SECURITY, DECISIONS, STATUS, DEMO-STACK, RUNBOOK, CHANGELOG), the site book (`30-guard.md` new, `index.json`, 06, 10, 15, 16, 22, 24), tests.
- **SQL to paste**: `db/upgrade-9-guard.sql` (whole file, once), then `db/check.sql` must say yes. Then IT admin > Health: press **Check them now** once. **Name a second IT admin** if there is only one: nobody lets his own held upload through.

## 2026-12-01 - The site book brought up to date; the database, every question
Owner, 2026-12-01: "update the site book with current repo and way of working, ensure it is detailed and covers database questions properly".
- **New chapters** in "What a reviewer asks": `book/28-database-questions.md` (The database: every question) and `book/29-way-of-working.md` (How the site is built and changed). The book has 30 chapters.
- **Corrected across the book**: function, test and attack counts; upgrade file names; Health and the saved-records export as built; R3 and R6 in data handling and decisions; the three settings IT makes itself on its servers. Chapters 00, 05, 06, 07, 09, 10, 11, 14, 20, 21, 22, 23, 24, 26, 27.
- `docs/STATUS.md`: the three settings on the hand-over list.
- Tests: `phase0.mjs` lists the new chapter files; `company.mjs` counts 30 chapters.
- SQL to paste: none.

## 2026-12-01 - One database; one tool cannot slow the rest
Owner, 2026-12-01: "go" (one database if nothing is lost by it; check the limits that keep one tool from slowing everyone; test that a tool cannot read other tools or scan the database).
- **Shell**: at most 6 database calls of one open tool under way at a time, the rest wait in line; the line is emptied when the tool's page is replaced (`pages/tool.js`). Measured by the hostile-tool test: 6 at most; 204 with the line taken out.
- **Already in place, checked**: the shell takes space, tool and preview from its own page, never from the tool; 300 requests in 10 seconds; 1,000 records a call; exports in pages of 1,000, one after the other.
- **Hostile tool**, 37 attempts (new: `otherTool`, another space and tool named five ways; `scanTables`, sixteen table names; the flood now uses a valid table name so it reaches the database). Every call that reached the database is checked to be for the tool itself, live.
- **Data test**: a tool that copies its user's private records into a shared table gets only his own; each copy carries his name; another person still sees only his own private records.
- **Docs**: DECISIONS (one database; the limits), DEMO-STACK, SECURITY, IT-REVIEW, RUNBOOK (check the 8-second limit), book chapters 11, 14, 15, 23, 24, 26, notes.
- SQL to paste: none.

## 2026-12-01 - Fewer parts, the room as one bar: the F-91W review complete (items 4 and 2)
Owner, 2026-12-01: "fully implement all changes, check what needs to be updated and test the site as a user once".
- **IT admin, four parts**: Health; People (waiting people first, with their count on the tab; New user; everyone with an account); Spaces (each tile shows records used, "Asks for more room" and "Full"; its window holds the admins, the request and the room, the limits folded under "Change its limits"; the tab counts requests); Settings (AI button, domains, "Room every space gets" with Change the default). Before: eight parts.
- **Space admin, three parts**: Tools; People (members, then admins); Health, with the room as one bar on top: records used of allowed, red from four fifths, IT's last answer, **Ask IT for more** as a window; a waiting request shows under the bar with Take back. "Where the rows are" is gone (Health lists records per tool). **Name and look** is a window from a button above the parts. Before: seven parts.
- **Tool admin, three parts**: Build (the usage guide folded at its end), Data, Access (people, managers, spaces). Before: six parts.
- **History**: one button above the parts on every admin page, one window (`ui.history` in `kit/v1/shell.js`), read only when opened. Before: an Audit part on each page, read after every change.
- **Words**: records, lists of records, fields; no rows, tables or columns on the admin screens.
- **The site book off the hub**: a "Site book" button on IT admin; the book's Back leads there.
- **A member with one space lands on its tools** after the sign-in (`pages/hub.js`, once, from `pages/index.js`); not for IT or an admin of the space. `ui.replacePage` keeps the Back trail right.
- **Inline handlers**: `kit/v1/pack.js` renames `on...=` attributes while it reads a page and names them back in the packed page, so newer Chrome reports no policy line during the check. Tools are unchanged.
- Files: `admin/it.html`, `admin/space.html`, `admin/tool.html`, `hub.html`, `book.html`, `pages/admin-it.js`, `pages/admin-space.js`, `pages/admin-tool.js`, `pages/health.js`, `pages/hub.js`, `pages/index.js`, `kit/v1/shell.js`, `kit/v1/shell.css`, `kit/v1/pack.js`, `help/admin-it.md`, `help/admin-space.md`, `help/admin-tool.md`, `help/hub.md`, book chapters 08, 09, 10, 17, 18, 22, 27. Tests: new `tests/browser/f91w.mjs`; `parts.mjs` opens a window written in the page as a person does; `phase0`, `phase1`, `phase2`, `phase3`, `accounts`, `quotas`, `company` follow the new parts.
- **Walked as a user** (`docs/JOURNEY.md`, new section): the Build path no longer says "database tables" or "columns" (the window is **What this tool keeps**, with lists and fields); the field window says "Place 2 of 5"; a tool not built yet shows no usage guide fold; Health no longer shows the records twice; a space's or tool's description gets its full stop before the counts; an empty table head no longer prints ":" on a phone.
- **A window's lock on the page**: the rule that keeps the page still behind a window now holds only while a window is open (a hidden window written in the page held it too).
- SQL to paste: none.

## 2026-11-30 - The Build page shows only what is needed (F-91W item 5)
Owner, 2026-11-30: "Go", with pasting removed.
- **Versions**: a new tool shows none. One version: one line ("Uploaded, not live yet" with **Make live**, or "Live: the page uploaded ..."). From the second version: **Undo last change** (press twice; the version before the live one is live again) and the list folded under **All versions (n)**. A newer upload waiting shows **Make live** next to Open the preview. The empty six-column table and the note on field settings are gone from a new tool.
- **A refused page**: the red line, **Download the AI instructions**, and the drop zone for the AI's new page. Gone: Copy them instead, Paste the code instead, "What the site found (n points)" (the points are inside the AI instructions), Read the instructions, and Back; **Start again** stays on top.
- **No paste box** on the Build page. A page is brought as a file. An AI's answer saved as a text file (.txt or .md), or an .html that starts with words or ``` marks, is read like pasted code: only the code is kept, and an answer in parts is put together (`kit/v1/pack.js`, an addition). The AI instructions now ask for `index.html` as a file to download, or in one code block when the AI cannot make files.
- The tool's error note for its managers says "press Undo last change" instead of "roll back ... (Build, Versions)".
- Files: `admin/tool.html`, `pages/admin-tool.js`, `pages/tool.js`, `kit/v1/pack.js`, `kit/ai-prompt.md`, `kit/ai-fix.md`, `kit/ai-improve.md`, `help/admin-tool.md`, `book/16-releases.md`, `book/18-builder.md`. Tests: `tests/browser/parts.mjs` (bringCode: a page brought as a file), `phase3.mjs` (versions in each state, the refused page's two offers, the AI instructions by Download, the starter page as a file), `phase4.mjs`, `journey.mjs` (C2, C3 Undo, D5), `company.mjs`.
- SQL to paste: none.

## 2026-11-30 - The Data tab speaks the words people see (F-91W item 1)
Owner, 2026-11-30: "yes" to item 1 of the F-91W list.
- **The sheet**: each column is headed by the name people see. Gone from the screen: field ids, kinds, the A-E letters, row numbers, "Used / Not used", "in the preview", the five site columns and their button, the long explanation. One table: no table name; several: each its plain name. A line says how many records are saved and who sees them.
- **Press a column's name**: a small window with Name on screen, Line of help, the choices of a list, Must be filled in, Hidden, Move left / right (with "Column 2 of 5"), Save. It replaces the Fields box (about 1,400 px of controls).
- **Delete**: a field the page people use says "cannot be deleted. Tick Hidden"; one the page no longer uses has "Delete for good" in the same window, after its name on screen is typed (retire, then delete, in one press). Fields and tables taken out earlier are listed apart ("Fields taken out", "Taken out") with Bring back and Delete for good, typed by name.
- **Not on screen any more**: "Rename in the database" and "Give up the old name". The name on screen is the rename. The database functions stay, for older pages and for IT; a field renamed before keeps answering to both names.
- Saved records and CSV export: as before, in the words people see.
- An older page that does not follow the settings: one warning above its table with "Copy the note for the AI".
- Files: `pages/admin-tool-sheet.js` (rewritten sheet and field window), `admin/tool.html`, `pages/admin-tool.js` (three sentences), `kit/v1/shell.css`, `help/admin-tool.md`, `book/17-data.md`, `book/18-builder.md`. Tests: `phase4.mjs` (the sheet without ids, the field window, delete by name, a field taken out and brought back, rename still answering), `journey.mjs` (B2 rename = name on screen, B3 hide). All other tests unchanged and passing.
- SQL to paste: none. Nothing changes for tools that exist.

## 2026-11-30 - Add a tool asks for the name only (F-91W item 3)
Owner, 2026-11-30: go for the F-91W list; a new tool is for the whole space by default ("A").
- **Add a tool**: one field, Name, and Create tool. Before: name, id, description, icon from 90 pictures, colour, open to the space, level (111 controls on screen; now 3).
- The id is made from the name; one that is taken or was used before gets -2, -3 ... by itself (the database still never reuses an id). The tile shows the first letter in one of eight colours picked from the name. The tool is open to everyone in the space at "contribute"; Access on the tool's page changes that, the tile's window changes the look and the description.
- Deleting a tool: type its **name** (before: its id). The page sends the id the database asks for. The tile's window no longer shows the id.
- Help (`help/admin-space.md`), `kit/tool-guide.md`, the book's notes updated. Tests: `phase2.mjs` (the name-only form, the default access, a deleted tool's name gets -2, a picture picked on the tile), `phase4.mjs`, `journey.mjs`.
- SQL to paste: none. Nothing changes for tools that exist.

## 2026-11-30 - The last upgrade file removed; Relay stays on its branch
- The owner ran `db/upgrade-8-keepers.sql` on the live project and `db/check.sql` said `yes`; the file is removed. `db/` holds only the final files `01` to `10`, `install.sql` and `check.sql`.
- Owner: "anything for relay keep it parked". The branch `relay-parked` stays as it is; the docs say branch again, not tag.
- Owner: minimum password length 12 and the Security Advisor are done on Supabase.
- The keepers part of the pages no longer names the removed file when the database is older than the site.
- SQL to paste: none.

## 2026-11-30 - Clean-up: latest code only
Owner, 2026-11-30: steps to proceed, with a repo clean-up. The live project's `db/check.sql` said `yes` for the version before the keepers delivery (fingerprint `f1386e32203667e0f467aaf828156571`).
- Removed `db/upgrade-1-shares.sql` to `db/upgrade-7-health.sql`: all ran on the live project. `db/upgrade-8-keepers.sql` stays until it has run there; its opening note and its refusal no longer name the removed files.
- Database files renumbered so no number is used twice: `08_quotas.sql` is `09_quotas.sql`, `09_rights.sql` is `10_rights.sql`. Contents unchanged, same fingerprint. `install.sql`, `db/README.md`, the tests and the book follow.
- Relay: planned as a tag; kept as the branch `relay-parked` (see the entry above).
- `docs/STATUS.md` reduced to where things stand and the plan (F-91W review: fewer screens, fewer words).
- Book: "Where we are" brought up to date; a line in the notes.
- Health: when the database is older than the site, it says to paste `db/check.sql` instead of naming an upgrade file.
- SQL to paste: `db/upgrade-8-keepers.sql` (from the keepers delivery), nothing new.

## 2026-11-30 - A share for picked people, with keepers in the other space
New (owner: "ability to share a tool across spaces ... the tool admin decides who would be tool admin in that space and then he can give access to users in his space"; settled as: he hands the tool out and sets levels, and can never change the tool).
- **Access > Spaces on the tool's page.** The spaces the tool is shared with, and "Share with a space": the space, the most its people may do (read or contribute), and who gets it: everyone there, or only people picked by their side. The same part stays on the tool's tile of the space admin page.
- **A tool's manager may share** his tool, change a share and end it. Before: only the space admin and IT.
- **Picked people only.** Nobody in the other space gets the tool by being a member. Its admins pick; the tool's side can name up to 10 more people of that space as keepers ("Keepers and people"). "See who was picked" shows the list and lets the tool's side take a person out.
- **"Who has it"**: a button under the shared tile in the other space, for its admins and keepers (also on that space's admin page, under "Tools of other spaces shown here"). Give the tool to a colleague at read or contribute, change the level, take it away. Only people of that space; never above the level of the share.
- **What a keeper cannot do:** open the tool's admin page, upload, change fields or settings, see or export all records, give access on the tool itself, name keepers, change the share. Lowering the share lowers every picked person at once.
- Clean ends: a person taken out of the space loses pick and keeper role; "Open to everyone there" clears keepers and picks; "End share" removes them. No record is deleted.
- Every step is in the audit of both spaces.
- Database: `core.tool_shares.mode`, new tables `core.share_keepers` and `core.share_people`; new `dame_share_keeper_set`, `dame_share_get`, `dame_share_person_set`, `core.in_space`, `core.is_share_keeper`, `core.require_share_keeper`; changed `dame_tool_share_set` (a fifth value), `dame_tool_share_end`, `dame_space_get`, `dame_space_admin_get`, `dame_tool_admin_get`, `dame_space_member_remove`, `core.share_rank`. 20 tables, 156 functions. New fingerprint.
- New page script `pages/shares.js` (the share part of both admin pages and the "Who has it" window).
- Tests: `tests/sql/shares_test.sql` now 208 cases (1,859 in twenty-one files, twice); `tests/browser/shares.mjs` walks the whole path at desktop and 390 px. The upgrade was run twice on a database built from the delivery before, with a share in it: the share stays "everyone", functions, rights and tables are the same as a new install, every test passes.
- **Owner:** paste `db/upgrade-8-keepers.sql` (after the seven before it; security check no rows, last result `yes`), then `tests/sql/shares_test.sql` ("208 passed, 0 failed"). Until then sharing for everyone works as before and choosing "picked" says that the file is missing.

## 2026-11-30 - Health at a glance, for IT and per space
New (owner, 2026-11-27 and 2026-11-30: "yes make it live").
- **IT admin page, first part "Health"**: one verdict ("All is well" / "n things need a look" / "Something stops people from working"), six numbers (people and how many signed in this week, spaces, tools live, records saved, the security check, changes this week with go-lives and exports), then "To look at" and "Good to know", each line in words with an Open button to the place, then every space in one table with its state.
- **Every space's admin page, part "Health"**: the same for one space, with its tools in a table: state, records, last saved, live since.
- What is named: a space that has used all its records (stops people), a security check that finds anything (stops people), people waiting for approval, a quota request, a space at 80%, a space without an admin, a tool not built after a week, an upload not made live after a week, an old upload that blocks retiring, retired fields kept, a live tool nobody uses, a single IT admin, expired temporary passwords.
- Counts and states only: no saved record and no email is read for it (tested). Looking writes nothing.
- Also: a line under Versions says that a roll back keeps field settings; two refusals of the database say "field" instead of "column" and no longer point to Data for making tables (open points of the journey).
- Database: new file `db/08_health.sql` with `dame_health_site`, `dame_health_space`, `core.health_space_json`. 150 functions. New fingerprint.
- For the live project: `db/upgrade-7-health.sql`, after the six before. Tried on a database built from the delivery before: security check empty, `check.sql` yes, twice. Until it is run, the Health part says so and the rest of the pages work.
- Tests: new `tests/sql/health_test.sql` (25 cases; 1,760 in twenty-one files, twice); phase 4: the IT page opens on Health, a full space and a waiting person are named, Open leads to the space's health, a member reads neither; all browser tests and phase0 pass.
- SQL to paste: the upgrade files not yet run, in number order, ending with `db/upgrade-7-health.sql`.

## 2026-11-30 - The saved records in a window of their own; structured fields read as words
Changed (owner: "it would be great if it opens in its own window utilizing max space; also items column give error").
- **"Show the saved records" opens a window that takes the whole screen**, with the search, the preview switch and Export as CSV on top, the column names kept in view while scrolling, and Close at the bottom. A record still opens on top of it.
- **A "structured data" field is read as words.** A checklist kept in one field, such as `{"c1":true,"c2":false}`, is shown as "1 of 2 yes: c1 Yes, c2 No" instead of code; in the record window each named value has its own line; **in the CSV file each named value is its own column** ("Items: c1", "Items: c2", ...). A structured value that is not a flat set of named values is still written as it is stored.
- Not reproduced: an error message on the Items column. Sorting on a structured field is not offered (the database cannot order it), so its name is not a button; if a message appears, its exact words are needed.
- Files: `pages/admin-tool-sheet.js`, `kit/v1/shell.css`, `help/admin-tool.md`, `tests/browser/phase4.mjs`, `docs/`.
- Tests: phase 4 (the window's size at both widths, a checklist field on screen, in the record and in the file); journey, phase0, phase4 and company pass.
- No SQL.

## 2026-11-30 - The saved records for admins, with CSV export
New (owner: "allow admins to access all database data that is saved and export as csv").
- **Saved records** under each table on the Data part, for the tool's managers and the admins of its space: press "Show the saved records". A list with the names on screen, who added each record, when it was last changed; press a column name to sort, type to find, press a record to open it with every value. To look at: nothing can be changed there.
- **Export as CSV**: every record of the table in one file, also from the preview and from a retired table.
- **Every look and every export is in the audit** under the person's name, with the table and the number of records. Nothing is fetched before "Show" is pressed.
- **Private tables stay private.** Where each person sees only his own records, the managers see a count and nothing else, and nothing is exported; also for IT.
- **A new answer when a tool is made**: "Each person his own, and the managers for reports". Such a table is private in the tool and open to the managers on the Data part; the tool and the information button say so to people. On an existing private table this can be switched on only while it is empty.
- The text behind every tool's information button now says that the people who look after the tool can look at and export what the team shares.
- Not built now: the Microsoft Lists column-head menu and a filter per column (noted in `docs/DECISIONS.md`).
- Database: new column `core.tool_tables.report`; new `dame_data_rows`, `dame_table_report_set`; `dame_table_create` takes the setting. 147 functions. New fingerprint.
- For the live project: `db/upgrade-6-records.sql`, after the five before. Tried on a database built from the delivery before: security check empty, `check.sql` yes, twice.
- Tests: new `tests/sql/data_view_test.sql` (36 cases; 1,725 in twenty files, twice); phase 4: the list, sorting, a record, the CSV file (with a formula made harmless), the audit, a closed private table, the switch; journey, phase0, phase3, phase4, quotas, shares and company pass.
- SQL to paste: the upgrade files not yet run, in number order, ending with `db/upgrade-6-records.sql`.

## 2026-11-30 - R7: the journey of a normal user
Done (review step R7; owner: "R7 go").
- **New `tests/browser/journey.mjs`**: a department admin who is not IT adds a tool, builds it from nothing, adds a field, renames one, hides one, brings a new page, brings a page made elsewhere, rolls back; a member uses it; a reader, a wrong field, a missing table and a broken tool are met. Desktop and 390 px. It notes what every screen said.
- **New `docs/JOURNEY.md`**: each scenario with what the screen said and what was found. Nine points; six fixed here, three open with a proposal.
- Fixed: "records" instead of "rows" in the starter tool, the level lists, the tables window and the information text; Data says why a Used field has no x and that Hidden works at once; Fields says a kind cannot be changed and how to get there; one new field is no longer announced as "tables" and "longtext"; a page that saves into a table it never lists is warned in the headline; a manager whose tool fails is told to roll back.
- Open: a roll back does not undo field settings (to be said under Versions); three sentences inside the database still say "column", "row" and "under Data"; Fields is long on a phone.
- Tests: journey, phase0, phase2, phase3, phase4, quotas, shares and company pass. One check of phase 4 failed once at desktop width and passed on the next run (a timing of the test, noted in `tests/README.md`).
- No SQL.

## 2026-11-30 - R6: two people on one record
New (review step R6; owner: "R6 go").
- **A save on a record that someone else changed meanwhile is refused.** The message names who changed it; nothing is written. After the person has seen the record as it is now (the tool reads it again), his save goes through.
- **It works for every tool, also those built before, with no change to their page.** The site's own page remembers the moment of each record it hands to a tool and sends it with every change; a tool cannot switch this off. The database compares (`dame_rows_update`, new argument `p_seen`).
- The starter tracker fetches the other person's version, keeps what was typed and lets the person press Save again, knowingly. The AI instructions ask new tools for the same.
- The moment of a change is now taken from the clock, not from the start of the transaction, so every change gives a record a new moment.
- Until `db/upgrade-5-savecheck.sql` is run on the live project, saves work as before (the page falls back).
- Not covered: deleting a record someone just changed (deleting needs the level "approve" and is final as before).
- Database: `dame_rows_update` has a seventh argument. New fingerprint in `db/check.sql`.
- Tests: new `tests/sql/save_check_test.sql` (14 cases; 1,679 in nineteen files, twice); phase 4: two people in two browsers on one record, and the tracker's message; phase0, phase3, phase4, quotas, shares and company pass.
- SQL to paste: the upgrade files not yet run, in number order, ending with `db/upgrade-5-savecheck.sql`.

## 2026-11-30 - R5: "Improve this tool"
New (review step R5; owner: "R5 go").
- **A built tool offers "Improve this tool" first** on its Build part; bringing a whole new page stays below it ("Or replace its page").
- **One question: what do you want to change?**
  - *Keep new information.* What it is called, what kind it is, a help line, must it be filled in. Then **"What the site will do"**: the plan in three lines, and nothing happens before Apply.
    - A tool that draws its fields from the site: **Apply adds the field and it shows in the tool at once. No AI, no upload, no new version.**
    - A tool with its own list of fields: Apply adds the field, then the site writes the instructions for the AI (the change, the rules, the page as it runs today), and the new page comes back through the usual check.
  - *Change a field that is there.* Goes straight to Data, where Fields, rename and retire are. No questions.
  - *Change how the tool works or looks.* Describe it; the instructions for the AI carry the description and the page as it runs today; the new page comes back through the usual check, which shows what will be added to the database before anything is made.
- A tool that keeps nothing is told that a new field has no place yet, and which answer to choose.
- On the Data part, a field that a tool shows because it draws its fields from the site is marked "Shown by the tool".
- New `kit/ai-improve.md`. The instructions hold no address, key or person (tested).
- Not built from the review's list of questions: "should it be searchable / in reports" (a tool that draws from the site shows a field everywhere by itself) and "fill old records with one value" (old records stay empty; said on the page).
- Files: `admin/tool.html`, `pages/admin-tool.js`, `pages/admin-tool-sheet.js`, `kit/ai-improve.md`, `help/admin-tool.md`, `book/`, `docs/`, `tests/browser/phase4.mjs`.
- Tests: phase 4 walks all three answers; phase0, phase3, phase4, quotas, shares and company pass.
- No SQL beyond the four upgrade files of R2 to R4.

## 2026-11-30 - R4: rename a field in the database
New (review step R4; owner: "R4 go").
- **Rename in the database**, on each field's line under Fields: type the new name ("Due Date" becomes `due_date`), press Rename. Every saved value stays.
- **The old name still answers.** A page written before the change keeps saving, reading, sorting and filtering by the old name; each row carries the value under both names. So renaming never stops a live tool and needs no new page at once. A tool that draws its fields from the site shows the new name the next time it opens.
- **Give up the old name** when no page needs it any more: refused by the database while the live version still uses the old name. After that, an older version that knows only the old name can no longer be made live (said in words).
- One old name per field: renamed twice, it answers to the name the live page knows. The old name cannot be taken by another field meanwhile. A retired field is not renamed.
- "Name on screen" (R2) stays the way to change only what people read; the page says which is which.
- Changing a field's type is still not offered (decided in the review).
- Database: new `dame_table_rename_column`, `dame_table_old_name_drop`, `core.column_real`, `core.row_out`; the data service, field settings, adding a column, retiring and the version check know old names. 145 functions. New fingerprint in `db/check.sql`.
- For the live project: `db/upgrade-4-rename.sql`, after the three before. Tried on a database built from the delivery before: security check empty, `check.sql` yes, twice.
- Tests: new `tests/sql/rename_test.sql` (51 cases; 1,665 in eighteen files, twice); phase 4 renames on the page and sees the live tool follow and an old-name page keep working; phase0, phase3, phase4, quotas, shares and company pass.
- SQL to paste: the upgrade files not yet run, in number order, ending with `db/upgrade-4-rename.sql`.

## 2026-11-30 - Shorter AI instructions
Owner: "can't we make the prompt a little better and crisp to avoid this?" (an AI refused the long request).
- Both texts rewritten: the ask and whose work it is in the first lines; the rules as short lines; the fix request framed as "write the tool again" with the old page as reference, not "reproduce this page".
- **Less than half as long.** A fix request for a data tool: about 17,000 characters (before: about 38,000). Instructions for a new data tool: about 11,000 (before: about 32,000).
- The AI no longer gets the long tracker page to start from; how a data tool works (list, open, change, delete, fields from the site) is said in ten lines instead. `kit/starter/tracker.html` stays as the page for a tool made without AI.
- The self-check list at the end of the fix request is gone; the site's own check does that job.
- Tests hold both texts under a length limit from now on.
- No SQL.

## 2026-11-30 - The AI instructions say whose work the page is; answers in parts
Owner: an approved AI refused the instructions ("would reproduce and rewrite a large copyrighted HTML document").
- Both instruction texts now state at the top that the page is the person's own work for his company, that the rules and the starting file are given by the site for this use, that a new file is written (not a copy), and that only a complete file helps.
- If one answer cannot hold the file, the AI is told to end with `CONTINUES` and go on at "continue"; the paste box puts the parts together.
- Help text: what to answer when the AI refuses, stops half way or gives a description.
- Not proven: whether this is enough for every AI. It cannot be tested from here against the company's AI.
- No SQL.

## 2026-11-30 - R3: retire instead of delete; versions know what they use
Changed (review step R3; owner: "R3 go").
- **Retire.** A field or a table that is no longer wanted is retired, not deleted: tools stop seeing it, what was saved is kept, "Bring back" restores it with its values. One press, no typed name, because nothing is lost.
- **The database refuses to retire what the live page uses** ("Retiring it now would stop people from saving"). The way is: make a version live that no longer uses it, then retire. This closes the worst flaw of the review (F1): an admin screen can no longer break a live tool.
- **Delete for good** exists only for what is retired, after typing its name.
- **Every upload records what its page uses** (tables and fields). Preview, Make live and roll back check it: what the version needs and was retired comes back by itself (audited, with the version); what was deleted for good stops the step with a sentence that says what to do. A roll back can no longer produce a broken tool.
- **A page that needs a retired field again** is told before the upload: "Brought back: the retired field ...".
- A version uploaded before today has no record. While such a version is live, nothing can be retired; the message says to upload the page once more (the same file will do).
- Not built as first drawn in the review: no automatic purge after 30 days (the site has no background job; retired data stays until deleted by hand) and no "wanted" state. See the note in `docs/ARCHITECTURE-REVIEW.md`.
- Database: new columns `core.tool_tables.retired_at`, `core.tool_versions.tables`; new `dame_table_retire_column`, `dame_table_restore_column`, `dame_table_retire`, `dame_table_restore`, `core.columns_live`, `core.retired_names`, `core.table_live`, `core.live_uses`, `core.version_fits`; `dame_version_begin` takes what the page uses; `dame_table_drop_column` and `dame_table_drop` need a retired target; the data service hides retired fields. 141 functions. New fingerprint in `db/check.sql`.
- For the live project: `db/upgrade-3-retire.sql`, after the two before. Tried on a database built from the delivery before: security check empty, `check.sql` yes, twice; the data, column, release, quota, field and retire tests pass on it.
- Tests: new `tests/sql/retire_test.sql` (62 cases; 1,604 in seventeen files, twice); phase 4 retires, brings back and deletes a field and a table on the page, sees the database refuse a used field, and sees the build flow bring a retired field back; phase0 to phase4, quotas, shares and company pass.
- SQL to paste: `db/upgrade-1-shares.sql` (if not yet run), `db/upgrade-2-fields.sql`, `db/upgrade-3-retire.sql`.

## 2026-11-30 - R2: field settings on the site
New (review step R2; owner: "R2 go").
- **Fields**, under each table on the Data part: for every field its name on screen, a line of help, its place in the order (Up, Down), "Must be filled in", "Hidden", and for a list its choices. One button saves. Nothing saved is touched and no page is uploaded.
- **Tools follow without a new page.** New in the kit: `await Dame.fields('table')`. The starter tracker, and every tool the AI instructions produce from now on, build their form, list, search and download from it. A tool built before shows a note under Fields with a ready request for the AI to convert it.
- **"Must be filled in" is enforced by the database** on add and on change, for everyone, also managers and in the preview. It is not a `NOT NULL`: records saved before stay readable and must be completed when next changed. A hidden field cannot be required; a hidden field is still stored.
- The settings live inside the column list that already exists (`core.tool_tables.columns`); no table changed.
- Database: new `core.row_required`, `dame_table_fields_set`, `dame_fields`; `dame_rows_add` and `dame_rows_update` call the check. 132 functions. `db/check.sql` has the new fingerprint.
- **For the live project:** `db/upgrade.sql` is renamed `db/upgrade-1-shares.sql` (unchanged in what it does); new `db/upgrade-2-fields.sql`. Paste them in that order. The second was tried on a database built from the delivery before: security check empty, `check.sql` says yes, twice.
- Tests: new `tests/sql/fields_test.sql` (54 cases; 1,519 in sixteen files, all passing twice); phase 4 sets fields on the page and sees the live tool follow; phase0, phase3, phase4, quotas, shares and company pass.
- Files: `db/07_data.sql`, `db/check.sql`, `db/upgrade-1-shares.sql`, `db/upgrade-2-fields.sql`, `db/README.md`, `kit/v1/dame.js`, `kit/v1/pack.js`, `kit/v1/shell.css`, `kit/ai-prompt.md`, `kit/ai-fix.md`, `kit/starter/tracker.html`, `pages/tool.js`, `pages/admin-tool.js`, `pages/admin-tool-sheet.js`, `help/admin-tool.md`, `book/`, `docs/`, `tests/`.
- SQL to paste: `db/upgrade-1-shares.sql` (if not yet run), then `db/upgrade-2-fields.sql`.

## 2026-11-30 - R1: Data is for looking
Changed (review step R1; owner: "R1 go").
- **Nothing is made under Data any more.** "New table" and "+ Column" are gone. Tables and columns come only from the page a tool is built with (the review window under Build).
- **A tool that keeps nothing** shows one line, "This tool keeps nothing", and nothing to set up.
- **Used / Not used.** Each table and each column says whether the live page uses it (before the first go-live: the page in the preview).
- **Removing is limited to what is not used.** The x on a column and "Delete table" show only for what the live page does not use. A table the live page saves into says why it cannot be deleted. This limit is on the page; the database rule comes with R3.
- Plain words: "records" instead of "rows", who sees them in words, one short line on top.
- Files: `admin/tool.html`, `pages/admin-tool-sheet.js`, `pages/admin-tool.js`, `kit/v1/shell.css`, `help/admin-tool.md`, `book/17-data.md`, `book/10-notes.md`, `tests/browser/phase4.mjs`, `docs/`.
- Tests: phase0, phase3, phase4, quotas, shares and company pass.
- No SQL.

## 2026-11-30 - Architecture review (a document; nothing on the site changes)
`docs/ARCHITECTURE-REVIEW.md`: where the request's assumptions do not match the site, eleven flaws ranked, the boundary between a setting and a new page, the proposed design for database changes, readiness by subject, and a build list R1 to R7 that waits for the owner's go. No SQL.

## 2026-11-30 - The Build page for basic users; saved records come back; the guide inside the page
Changed (owner: "this page is the most important page of the whole site"; "the apple way").
- **Two ways in:** "Start from nothing" and "I have an HTML page".
- **Start from nothing:** four questions, one per screen: what it does; keeps records? (and who sees them); files (Excel, CSV; Word and PDF shown as not on the site yet); the answers in one look with Change. Then **Download the AI instructions** (or copy). The AI's page is brought as a file; pasting is folded away.
- **A page that does not fit:** one red line, "This page is not compatible with this site yet.", and three numbered steps: download the AI instructions, give them to the AI, drop the new page right there (checked at once). The list of points is folded under "What the site found (n points)". "Ask the AI to rebuild this page" is gone.
- **Saved records come back** (owner: "no point in saving something when the user cannot revisit it"): the instructions require list, open with all values, change with update, delete; a tool that keeps records starts from the working tracker; the check refuses a page that saves records and never lists them, or cannot change them.
- **The guide inside the page** (owner: "guide to be included in the html output of the AI"): the AI writes it in `<script type="text/plain" id="dame-guide">`; the upload puts it under Guide (a guide written by hand is kept; "Use the page's guide" offers the page's). The (i) of a tool shows the guide and, under it, what is saved, who sees it and what the reader may do.
- Files: `admin/tool.html`, `pages/admin-tool.js`, `pages/tool.js`, `kit/v1/pack.js`, `kit/v1/shell.js`, `kit/v1/shell.css`, `kit/v1/lib/index.json` (a label per library), `kit/ai-prompt.md`, `kit/ai-fix.md`, `kit/starter/index.html`, `kit/starter/tracker.html`, `kit/tool-guide.md`, `help/admin-tool.md`, `book/04-building.md`, `book/18-builder.md`, `book/10-notes.md`, `docs/`, `tests/phase0.mjs`, `tests/browser/phase3.mjs`, `phase4.mjs`, `company.mjs`.
- Tests: phase0, phase1, phase2, phase3, phase4, accounts, quotas, shares and company pass (company: 149 checks). New checks: the questions, the recap, one red line and nothing else red, the downloaded instructions, the new page checked under the refusal, a save-only tool refused, the guide taken at upload.
- No SQL. Live tools are not touched; the new data rule applies at the next upload.

## 2026-11-29 - Back to the basics: Relay parked; a tool shared with a second space
Changed (owner: "planning Relay at this early stage before site approval was overkill; keep the site basic till IT approval").
- **Relay is out of the site.** Gone: `relay.html`, My work and the chain on the hub, tools on the chain, the Relay help page and book chapter, `db/09_relay.sql`. The hub shows My shortcuts and Spaces. Everything is kept on the git branch `relay-parked`.
- Kept: My shortcuts, the delivery stamp, the clean-up.
New (owner: "ability to share one department's tile to another department, so one tile can appear in two spaces with the same data").
- **Share a tool with another space.** Space admin > press the tool's tile > "Share with another space": pick the space and what everyone there may do (read, or also add rows) > Share. The tile shows in the other space marked "Shared by <space>". It is the same tool with the same rows: nothing is copied.
- Who shares: an admin of the tool's own space, or IT. "Let them add rows" / "Make it read only" changes the level; "End share" ends it. Nothing is deleted.
- The other space: its admin sees "Tools of other spaces shown here" and can take a tile out. Nobody there can change the tool.
- The tool's admin page says under Access which spaces it is also shown in.
- Database: new table `core.tool_shares`; new `core.share_rank`, `core.tool_shares_json`, `dame_tool_share_set`, `dame_tool_share_end`; `core.named_tool_level`, `core.tool_remove`, `dame_space_get`, `dame_space_delete`, `dame_space_admin_get`, `dame_tool_admin_get` know about shares. `db/10_rights.sql` is `db/09_rights.sql` again (unchanged). `db/check.sql` has the new fingerprint.
- `db/upgrade.sql` for the live project: removes Relay (its sample flows and items are deleted), adds shared tools, adds shortcuts if missing. Tried on databases rebuilt from the two Relay deliveries: both end as the final version.
- Tests: new `tests/sql/shares_test.sql` (109 cases) and `tests/browser/shares.mjs` (35 checks at each width); the Relay tests are gone. All 15 SQL files pass twice (1,455 cases); phase0 and the eight browser tests pass.
- Site book: "How the site is organised" (one tool in two spaces), "Who can give what to whom" (the share in the table, two new cases), access, security, status, notes; the Relay chapter is removed; numbers brought up to date (76 functions, 1,455 database cases). `docs/ROADMAP.md` rewritten: basics now, Relay after approval.

Files: `hub.html`, `pages/hub.js`, `pages/space.js`, `pages/admin-space.js`, `admin/space.html`, `pages/admin-tool.js`, `admin/tool.html`, `kit/v1/shell.js`, `kit/v1/shell.css`, `db/02_tables.sql`, `db/03_access.sql`, `db/05_spaces_tools.sql`, `db/09_rights.sql` (renamed), `db/install.sql`, `db/check.sql`, `db/upgrade.sql`, `db/README.md`, `help/`, `book/`, `docs/`, `tests/`; removed: `relay.html`, `pages/relay.js`, `pages/relay.css`, `help/relay.md`, `book/28-relay.md`, `db/09_relay.sql`, `tests/sql/relay_test.sql`, `tests/browser/relay.mjs`.
SQL to paste: `db/upgrade.sql` (the security check must show no rows; the last result must say yes).

## 2026-11-27 - Clean-up: one set of shared parts, one place for the address
Changed (owner: "keep modular and clean implementation"). Nothing a person sees or does changes; no right, no SQL.
- **Shared parts in `kit/v1/shell.js`:** `dialog` (the window over a page), `tile`, `textField`, `fact`, `slug`. The seven windows that were built by hand (a person, a space, a quota, "New user" on IT admin; a tool on space admin; the review window of a tool's tables; Relay's three windows) and the six kinds of tile (hub, space, IT spaces, IT quotas, space admin tools, Relay flows) now come from them. The pages lost about 230 lines of repeated code and `shell.js` gained the 110 they now share; every window closes the same way (Escape, Close, a press outside where nothing typed can be lost) and gives the focus back to the tile it came from.
- **`pages/admin-tool.js` split:** the Data part (each table drawn as a sheet, columns added and removed, the new-table form) is its own file, `pages/admin-tool-sheet.js`. The tool admin page went from 1,259 to about 940 lines.
- **The database address in one place:** `kit/v1/config.js`. `node tools/stamp.mjs` now also writes that address into each page's security policy and its connection hint (a policy cannot read a file). Moving the site to IT's database is one line and one command; `tests/phase0.mjs` fails if a page names another address.
- Small differences, on purpose: the review window of a tool's tables now also closes with Escape, as every other window (it already did through a page-wide key; a press outside still does not close it); "New user" gives the focus back to its button; an empty level pill on a tool tile is no longer drawn.
- `PROJECT-INSTRUCTIONS.md`, "Rules of work": build windows, tiles and fields from the shared parts; a part used by two pages moves into `shell.js`; a page script past about 900 lines is split; the address is written only in `config.js`. Paste this file into the claude.ai project instructions again: the copy there still names `db/core/` and the demo.
- Docs: `docs/STATUS.md` no longer asks for `db/upgrade-relay.sql` (it ran and was removed); `tests/phase0.mjs` also opens `relay.html` and checks the Relay and sheet files.
- Tests: all 15 SQL files pass twice (no SQL changed); phase0 passes; the eight browser tests give 1,055 checks passed, the same number as before the change (one slip, the sheet's "copy for the AI" button, was caught by `phase4.mjs` and fixed); screenshots of the IT, space admin and space pages at desktop and 390 px match the ones before.

Files: `kit/v1/shell.js`, `kit/v1/config.js` (comment), `kit/v1/README.md`, `pages/admin-it.js`, `pages/admin-space.js`, `pages/admin-tool.js`, `pages/admin-tool-sheet.js` (new), `pages/relay.js`, `pages/hub.js`, `pages/space.js`, `pages/account.js`, `admin/tool.html`, `tools/stamp.mjs`, `tests/phase0.mjs`, `PROJECT-INSTRUCTIONS.md`, `docs/STATUS.md`, the site book (`11`, `10-notes`).
SQL to paste: none.

## 2026-11-27 - Relay: need to know, pull, and the flag
Changed (owner: "making everyone look at everything can cause confidentiality issues and inter-department competition; users see only what they are passed; the factory might give a date commitment but application may add a week before giving the commitment to sales")
- **Each team sees only its own hand-overs.** An item is visible to a team once it holds it. The first hand-over (project, details, needed by) is for the first team and the team it passed to. From the second team on, passing needs a message, because the next team sees only the title and that message. The history shows a team what it did and what was handed to or from it; notes are for the writer's own team. Where the item is: only as far as your neighbour ("With Application"). Other teams' numbers, checklists, tools and limits are not shown. The database cuts all of it.
- **IT sees everything**, and each look at an item of other teams is written to the audit.
New (owner agreed to "pull limits and the blocked flag")
- **Pull (kanban):** a stage can have "Most items at once". When the team holds that many, nothing more can be passed to it; the team before sees "Full". The first stage cannot start more than its own limit.
- **"I am blocked" (andon):** the person holding an item raises a flag with a reason. His team, the admins of its space (in Relay and on the hub) and the team that passed it on see the flag; only his team reads the reason. "Clear the flag", or passing the item on, removes it.
- **No more Ctrl+F5:** every page's style and script lines carry the delivery's stamp (`node tools/stamp.mjs`), so browsers fetch new files after an update.
- Database (`db/09_relay.sql`): columns `seen`, `blocked_at`, `blocked_by` on items, `max_open` on stages; `dame_relay_block`, `dame_relay_unblock`; new helpers; home, board and item rewritten to cut by team. `db/upgrade.sql` works from either earlier state (with or without the shortcuts upgrade) and was proven from both: every function, column, constraint, row-security flag and right identical to a fresh install; `seen` filled from each item's history.
- Tests: `relay_test.sql` now 153 cases (what each team may and may not read, limits, flag); all 15 SQL files pass twice (1,574 cases); `tests/browser/relay.mjs` extended; every other browser test and phase0 pass.

Files: `db/09_relay.sql`, `db/check.sql`, `db/upgrade.sql`, `db/README.md`, `relay.html`, `pages/relay.js`, `pages/relay.css`, `pages/hub.js`, `hub.html`, `kit/v1/shell.js`, `tools/stamp.mjs` (new), every page (stamp), `help/relay.md`, `help/hub.md`, tests, docs, the site book (`28`, `10-notes`).
SQL to paste: `db/upgrade.sql` (last result must say yes).

## 2026-11-27 - The hub as home: My work, the chain, shortcuts
New (owner: "The hub opens on My work - great; the chain is the company map - great; tools hang on the chain - great"; "users can create shortcuts"; "remove demo and all from site"; "Daikin ... relies on reliability and simplicity")
- **The hub opens on My work**: up to six items of Relay that are with the person or wait for his teams; a press opens the item. The greeting says the count.
- **The chain**: each flow drawn as its teams, each with the number of items it holds now and how many are late; a press opens the flow.
- **My shortcuts**: tools a person pinned. In a space, each tool tile has **Pin to hub** / **On your hub**. At most 12; only a tool he can open; a shortcut disappears when access or the tool goes.
- **Tools on the chain**: in Relay > Set up, each stage can name up to 6 tools of its team's space. They show on the stage in Flows and as "Tools for this step" for the person holding an item. Someone without access sees the name, not a link.
- **No Demo tag** on any page; the README title too. The documents still say plainly what the demonstration runs on.
- `docs/ROADMAP.md`: the idea in one sentence, the two tiers, whether it is worth building against bought platforms, what is next, the integrations for IT's platform.
- Database: table `core.shortcuts`, `dame_shortcuts_list`, `dame_shortcut_set` (`db/02`, `db/05`); column `tools` on `core.relay_stages`, `core.relay_tools_json`, `core.relay_counts_json` (`db/09`); new fingerprint. `db/upgrade.sql` for the live project, proven on the version before: every function, column, constraint, row-security flag and right identical to a fresh install; existing stages kept; a second run refused. The two earlier upgrade files are removed (they ran).
- Tests: `tests/sql/shortcuts_test.sql` (19 cases), 9 new Relay cases; all 15 SQL files pass twice (1,525 cases); `tests/browser/relay.mjs` extended (hub, chain, tool on a stage, pin); every other browser test and phase0 pass.

Files: `hub.html`, `pages/hub.js`, `pages/space.js`, `pages/relay.js`, `pages/relay.css`, `kit/v1/shell.js`, `kit/v1/shell.css`, `help/hub.md`, `help/space.md`, `help/relay.md`, `db/02_tables.sql`, `db/05_spaces_tools.sql`, `db/09_relay.sql`, `db/check.sql`, `db/upgrade.sql`, `db/README.md`, tests, docs (`ROADMAP.md` new), the site book (`02`, `28`, `10-notes`).
SQL to paste: `db/upgrade.sql` (last result must say yes).

## 2026-11-27 - Relay: work passed between teams
New (owner: "a tool across all spaces controlled by DAME IT where they see what they have to do on a task once the previous team has handed over ... hand over to the next team and send it back if something is missing"; "Relay works and demo is needed, implement it with basic understanding of the work flow in a company like Daikin")
- **Relay** (`relay.html`), a hub feature owned by IT, beside the spaces, not a tile in one. A **flow** is stages in order, each done by one team (a space); each stage has a checklist to tick before passing on, a target in hours, and may be marked "if needed" (may be skipped).
- **People:** "My work" (with you, waiting for your teams, you started); **Pick it up**; tick; **Pass on**; **Answer back** (goes to the team that passed it on, to the very person who did); **Something is missing** (back the same way, with what is missing); **Close** (last stage, or the first team once the answer is back); **Put it back**; an admin of the team **takes over**; who started it, an admin of the first team or IT **cancels** with a reason; anyone on the flow writes a **note**.
- **Flows** tab: each flow drawn as its chain of teams, yellow to red like the value chain picture, with open, late, the usual time per stage and how often a stage sent something back; the items in a column per stage; the latest finished.
- **Set up** (IT): "Add a flow", a tile per flow, a window per flow, four examples of a company like Daikin (MTO query, MTS query, Order to delivery, Spare parts request) whose teams are picked by space name. While items are open, stages cannot be added, removed, moved or given to another team. A flow is switched off, never deleted.
- **Hub:** a Relay card for everyone on a flow and for IT: "2 waiting for your teams, 1 with you".
- **Nothing else changes:** Relay reads spaces and their people and writes only its four tables. No space, tool, table, row or right is touched.
- Database: new `db/09_relay.sql` (four tables, fifteen `dame_relay_*` functions); `09_rights.sql` renamed `10_rights.sql` (unchanged); new fingerprint in `db/check.sql`; `db/upgrade-relay.sql` for the live project (tested on the version before: same Relay code and rights as a fresh install, security check empty, `check.sql` yes, a second run refused).
- Tests: `tests/sql/relay_test.sql` (110 cases); all 14 SQL files pass twice (1,488 cases); new `tests/browser/relay.mjs` (58 checks at desktop and phone); every other browser test, the rehearsal and phase0 pass.

Files: `relay.html`, `pages/relay.js`, `pages/relay.css` (new), `help/relay.md` (new), `hub.html`, `pages/hub.js`, `kit/v1/shell.js` (audit words), `kit/v1/shell.css` (hub card), `db/09_relay.sql` (new), `db/10_rights.sql` (renamed), `db/install.sql`, `db/check.sql`, `db/upgrade-relay.sql` (new), `db/README.md`, tests, docs, the site book (`28-relay.md` new, `index.json`, `10-notes`, `14`, `22`).
SQL to paste: `db/upgrade-relay.sql` (last result must say yes), then `tests/sql/relay_test.sql`.

## 2026-11-27 - IT admin reaches every space and tool
Changed (owner: "IT manager doesn't have access to all spaces and tools by default ... similarly space admin to have access to all tools in that space by default")
- **An IT admin acts as admin of every space** and has the top level on every tool, without naming himself: every space on the hub (marked admin), its admin page, every tool and its admin page.
- **Opening a tool he is not named in writes `it.tool_opened`** to the audit (tool, version, preview or not). Everything he changes was already audited under his name.
- **Unchanged:** private rows stay with their owner, also for IT; "the last admin" counts named admins only; My account and IT's person window show named roles only. An IT admin is told to set limits himself instead of asking for more quota.
- **Space admins** already had the top level on every tool of their space; now covered by the same tests.
- Database: new `core.can_admin_space` (named admin or IT admin), used by every gate; `core.tool_level` split into `core.named_tool_level` and a wrapper; new fingerprint in `db/check.sql`. `db/upgrade.sql` brings the live project there **whether or not the previous upgrade (removing a column) ran**; tested from both starting points: every function and right identical to a fresh build, security check empty, `check.sql` yes, a second run refused.
- Tests: the old "IT is refused" cases turned into "IT is allowed, audited"; new cases for the audit line, private rows and the quota request (1,306 SQL cases, all pass twice); the rehearsal (149 checks), phase0 and all browser tests pass.

Files: `db/03_access.sql`, `db/04_people.sql`, `db/05_spaces_tools.sql`, `db/06_releases.sql`, `db/08_quotas.sql`, `db/check.sql`, `db/upgrade.sql`, `db/README.md`, `admin/it.html` (one sentence), `help/admin-it.md`, tests, docs (BEDROCK roles table, DECISIONS, IT-REVIEW, STATUS), the site book (`00`, `02`, `10-notes`, `13`, `14`, `17`, `20`, `21`, `22`, `24`, `25`).
SQL to paste: `db/upgrade.sql` (last result must say yes).

## 2026-11-27 - The Data page as a sheet; removing a column
New (owner: "regular users can't visualise the existing db table; make it like Excel or a table view where they can add or remove columns easily and understand how data is being saved, without exposing data")
- **Each table is drawn like a spreadsheet** on a tool's admin page, Data: column letters A, B, C, row numbers, each column's name with its kind under it ("Number", "One of: To do, In progress, Done"), and two made-up rows in grey. The grid is built from the column list; no saved row is read, so nothing is exposed.
- **"+ Column"** at the end of the head opens the form for a new column (it stays in view on a wide table and on a phone).
- **The x next to a column's name** removes it after the name is typed. The panel says in plain words that the rows stay and only that column's values go, and that a page still using the column cannot save until it is updated.
- **After an add or a remove** the table shows "Copy the request for the AI" with the exact change.
- **"Show the five columns the site fills"**: id, owner, created_at, updated_at, updated_by, greyed, on request.
- **The New table form draws the table as the columns are typed.**
- Fixed: the typed-name box for deleting took 30 characters; a table name may have 41.
- Database: new function `dame_table_drop_column` in `db/07_data.sql`; new fingerprint in `db/check.sql`; `db/upgrade.sql` brings the live project there (tested on a database of the version before: after it, `check.sql` says yes; a second run is refused).
- Tests: `tests/sql/columns_test.sql`, 38 cases (all 13 files: 1,296); 15 new browser checks in phase 4; all eight browser tests and phase0 pass; the rehearsal tries the new function from every other department, all refused (1,260 tries).

Files: `admin/tool.html`, `pages/admin-tool.js`, `kit/v1/shell.css`, `kit/v1/shell.js`, `db/07_data.sql`, `db/check.sql`, `db/upgrade.sql` (new), `tests/sql/columns_test.sql` (new), `tests/browser/phase4.mjs`, `help/admin-tool.md`, docs, the site book (`17-data`, `20-tests`, `10-notes`).
SQL to paste: `db/upgrade.sql`, then `tests/sql/columns_test.sql` (first row "38 passed, 0 failed"), then `db/check.sql` must say yes.

## 2026-11-27 - One database folder, no second copy
Changed (owner: "remove unwanted files and keep final version"; "dont keep db twice, lets streamline for single files")
- **`db/` is the database, once.** The nine final files, `install.sql` and the README moved up from `db/install/`. The twelve step files `db/core/001..012` and the comparison test `tests/sql/same-schema.mjs` are removed: they had proved the final files identical and are kept in the repository's history (commit `eaada5f`).
- **New `db/check.sql`:** pasted into any SQL editor, it says in one row whether that database is the final version (a fingerprint of every function's name and arguments, every core column and type, the settings keys). Checked: `yes` on a database built from the step files and on one built from `db/`; `no` on one built without the last step file. `run-local.mjs` fails if it ever says no.
- **SQL tests named by subject:** `core_test`, `spaces_tools_test`, `releases_test`, `data_test`, `access_requests_test`, `tool_help_test`, `add_people_test`, `space_look_test`, `new_user_test`, `accounts_test`, `quotas_test`, `tools_quota_test`. Content unchanged, headers say which `db/` file they cover.
- **`run-local.mjs` and the browser tests' stand-in build the database from `db/install.sql`**, as IT will.
- **The pages lost the branches for a half-built database:** IT admin, space admin, tool admin, My account and the start page no longer say "not switched on yet: the owner pastes db/core/0xx", and the tools number is always sent. A read that fails for another reason still says so in plain words.
- A change to a database in use comes from now on as one `db/upgrade.sql` (only the change), removed again once it ran.
- Tests: phase0, the SQL tests (1,253 cases, twice) and all seven browser tests pass.

Files: `db/` (moved from `db/install/`, `check.sql` new), `db/core/` (removed), `tests/sql/same-schema.mjs` (removed), `tests/sql/*_test.sql` (renamed), `tests/sql/run-local.mjs`, `tests/sql/local-shim.sql`, `tests/browser/mock-supabase.mjs`, `accounts.mjs`, `quotas.mjs`, `pages/account.js`, `pages/index.js`, `pages/admin-it.js`, `pages/admin-space.js`, `pages/admin-tool.js`, `pages/tool.js` (a comment), `admin/it.html`, `admin/space.html`, `docs/` (STATUS, RUNBOOK, DECISIONS, IT-REVIEW, SECURITY, DEMO-STACK), `tests/README.md`, `PROJECT-INSTRUCTIONS.md`, the site book (`09`, `10-notes`, `12`, `14`, `17`, `20`, `21`, `22`, `27`).
SQL to paste: none. Owner: paste `db/check.sql` into the live project's SQL editor and send the row.

## 2026-11-27 - The final database for IT: `db/install/`
New (owner: "rewrite database codes as we wrote many things on the go and may be duplicated; I need the final version on the repo so that it is easier for IT to migrate"; "ensure to test the final codes match the behaviour of the current site")
- **`db/install/`: the whole database in one clean set of files**, for a new, empty database. `01_base`, `02_tables`, `03_access`, `04_people`, `05_spaces_tools`, `06_releases`, `07_data`, `08_quotas`, `09_rights`, and `install.sql` that runs them in one transaction. 165 KB in place of 220 KB.
- What was tidied: the 24 functions that a later file replaced are written once, in the version the live database runs (`dame_request_access` had five versions); the columns added by later files are in their `create table`, in the same order and with the same constraint names; the rights block runs once; comments say what a function does now. Function bodies are copied character for character. One-time data fixes for rows that existed then (010, 011, 012) are left out: an empty database has none.
- The ten places that use Supabase's own sign-in or file store are marked `SUPABASE:` and listed in `db/install/README.md`, with what a plain PostgreSQL needs first and how to move the demo's data.
- **Proof:** `tests/sql/same-schema.mjs` (new) builds the database both ways and compares 140 columns, 181 constraints, 25 indexes, 3 triggers, 2 policies, 120 functions with their whole code and rights, row security, rights on schemas and tables, settings and the bucket: identical. `tests/sql/run-local.mjs --install` (new option) runs all twelve SQL test files on `db/install`: 1,253 passed, 0 failed, the same as on `db/core`. Checked again on a real PostgreSQL 16 server: `pg_dump --schema-only` of both is identical and the twelve test files pass on both. phase0 and all seven browser tests pass.
- The pages and the kit were reviewed: every function the site calls exists, no function is unused, no dead code. Left as they are (DECISIONS.md).
- `db/core/001..012` stays as the history of the live database, unchanged. From now on a database change is a new numbered file **and** the same change in `db/install/`; the comparison test fails until both agree.

Files: `db/install/` (new), `tests/sql/same-schema.mjs` (new), `tests/sql/run-local.mjs`, `db/core/README.md`, `tests/README.md`, `docs/` (STATUS, RUNBOOK, DECISIONS), `PROJECT-INSTRUCTIONS.md`, the site book (`14-database`, `27-operations`, `10-notes`).
SQL to paste: none. The live site and database are not touched.

## 2026-11-27 - Presenting: a press on the slide turns the page
Changed (owner: "clicking, even with laser or anything apart from pen, must also change the slide: the major part of the screen forward, a small part back")
- A press anywhere on the slide goes forward; a press on its left third goes back. It works with the laser and the spotlight on. With the pen on, a press draws. Buttons and marked text do not turn the page. The mouse pointer shows which way a press will go.
- Fixed: the presentation could sit a little to the left, cutting the topic nodes and the Back button. A chain of five steps now stays on one line on a wide screen.
- Tests: 2 new checks in the rehearsal (147 in all). No SQL.

Files: `pages/book.js`, `kit/v1/shell.css`, `help/book.md`, `tests/browser/company.mjs`, the site book (`08`, `10-notes`).
SQL to paste: none.
## 2026-11-27 - Quotas: tools in a space
New (owner: "yes add tools limit too")
- **A fourth limit per space: tools, 10 by default** (IT may give 1 to 200). Tables were limited per tool, so a space had no ceiling; now a space on the defaults holds at most 10 tools and 100 tables.
- "Add a tool" in a space that has its limit is refused by the database with a sentence that points to the Quota part.
- The Quotas windows (default, a space's limits, a request, the space admin's "Ask IT for more") show the fourth box. A space that already has more tools than its limit keeps them.
- Until `012` is run the pages show and send three numbers, as before. Checked: the pages of this delivery against a database with file 011 only.
- Tests: `tests/sql/012_tools_quota_test.sql` (60 cases) is new, `tests/browser/quotas.mjs` covers tools. All twelve SQL test files pass locally. Not yet run on the real Supabase project.

Files: `db/core/012_tools_quota.sql` (new), `tests/sql/012_tools_quota_test.sql` (new), `tests/browser/quotas.mjs`, `admin/it.html`, `admin/space.html`, `pages/admin-it.js`, `pages/admin-space.js`, `help/`, `docs/`, the site book (`17-data`, `22-questions`, `10-notes`).
SQL to paste: `db/core/012_tools_quota.sql`, then `tests/sql/012_tools_quota_test.sql`.
Owner: paste the SQL, reload the site (Ctrl+F5), open IT admin > Quotas and press a tile.

## 2026-11-27 - The site book in pictures; presenting with topic nodes, pointer tools, a red Close
Changed (owner: "bad presentation and bad read, no clear diagrams, no pointer options; people who see this have limited time and attention; visuals in notes and presentation; topic nodes to jump, name on hover; close button must be red")
- **"DAME in five minutes"**: a new first chapter, eleven slides, almost all pictures: the problem, the three levels, who decides what, idea to live tool, why uploaded code cannot do harm, the numbers, what IT keeps, demo and target, what is open, what we ask. Button **Present in 5 minutes** on the book page and on the hub card.
- **Pictures** in the book and in help texts, written as a few lines between `:::kind` and `:::` and drawn by `DameShell.rich` as text only: `stats`, `cards`, `chain`, `tree`, `walls`, `lanes`, `compare`. Put into the chapters What DAME is, How the site is organised, People, Building, Data, Security, Demo and target, The pieces (one click end to end), The sealed frame, Threats, Who can give what.
- **Presenting:** topic nodes on the left, one per chapter (hover shows the name and the number of slides, a press jumps there; a bar separates the parts); marks under the slide for the slides of the open chapter; arrow up and down for the chapter before and after; a progress line.
- **Pointer tools:** laser (L), spotlight (S), pen (P), wipe (C). Only on the presenter's screen; a drawing goes with the slide. Esc first puts the tool away, then closes.
- **Close is red.** Full screen on F.
- **Fixed:** code, tables and notes on a dark title slide were not readable (light on light).
- Tests: 14 new checks in the rehearsal (145 in all). No SQL.

Files: `book/00-pitch.md` (new), 12 chapters, `book/index.json`, `kit/v1/shell.js`, `kit/v1/shell.css`, `pages/book.js`, `book.html`, `hub.html`, `help/book.md`, tests, docs.
SQL to paste: none.
## 2026-11-27 - The site book: shown to IT admins only, reread against the repo, what a reviewer asks
Changed (owner: "update the site book as per the current repo and ensure it is only available to the IT admins; rethink all scenarios an IT manager would be interested in"; then: "keep it in the repo; the whole design assumes IT moves the site to their servers and domains; accordingly ensure database usage")
- **Hub:** the Site book card is shown to IT admins only, under the IT admin card.
- **Book page:** opens the book for IT admins only. Anyone else reads "This book is for IT admins" and the page loads no chapter.
- **Said plainly:** this is show and hide. The book stays a set of files in `book/`; on the public demo a chapter can be fetched by its address, like any page. It holds no key and no data. On IT's servers the web server closes `book/`. The rule behind it is now written in DECISIONS, SECURITY and STATUS: the database is for what people enter and what must be checked per person; what the site is made of stays a file.
- **The book, reread against the repo:** 27 chapters in four parts. 64 functions (was 58), ten SQL files, 1,024 database cases, the account functions and every audit action listed; a rendering slip in "The database" fixed. New part **"What a reviewer asks"**: Threats, one by one (stranger, signed-in person, department admin, a tool's own code, an IT admin, the two accounts behind the site); Who can give what to whom (the chain, joiner, mover, leaver, contractor, sharing across departments, where to see who has what); Where data lives and what happens to it (every store, the browser, personal data, ways out, what a delete does, backups, retention, limits); Running it (who changes the site, keys, watching, each kind of incident, third-party code). "Questions IT will ask" rewritten in nine groups; decisions and gaps extended. "Present the detail" now covers both detail parts.
- **Limits written down for the first time** (book, DECISIONS, IT-REVIEW): a tool's manager decides the code that acts as each user, so "private" rows do not hold against him; a manager may give his tool to anyone on the site; removing a member leaves access given by name; a delete is final; nothing has a retention period; a push is live with no review; a tool's request limit sits in the shell; an IT admin who resets a password could sign in as that person.
- Tests: the book part of `tests/browser/company.mjs` rewritten (145 checks in all); 4 new checks in phase 0. All ten SQL test files, seven browser tests and the hostile-tool test pass locally.

Files: `book/` (15 chapters changed, 4 new, `index.json`), `book.html`, `pages/book.js`, `hub.html`, `pages/hub.js`, `help/book.md`, `help/hub.md`, `tests/phase0.mjs`, `tests/browser/company.mjs`, docs.
SQL to paste: none.
## 2026-11-27 - Quotas: rows in a space, tables in a tool, columns in a table
New (owner: "IT admin page controlling the quota and space admins can request IT team to increase the quota, this is very important"; "rows 10,000, 60 columns, 10 tables per tool by default"; "same tile kind as we use in spaces")
- **Three limits per space**, enforced by the database: rows in the whole space (all tools, live and preview) 10,000; tables in one tool 10; columns in one table 60. Before: no limit on rows; 30 tables and 60 columns fixed.
- **IT admin > Quotas**, in the look of Spaces: "Change the default" on top, one tile per space (rows used, "Request waiting", "Full", "Own limits"), and a window per space where its limits are set, put back on the default, and its admin's request granted or declined. Spaces that wait come first; the tab shows how many wait.
- **Space admin > Quota:** rows used of allowed with a bar, a warning from 80%, where the rows are (per tool), "Ask IT for more" (three numbers and a reason), the waiting request with "Take the request back", IT's last answers.
- **A full space** still reads, changes and deletes. A new row is refused with a sentence that says whom to tell (code `quota_full`).
- **Nobody raises his own limit:** only IT sets, only a space's admin asks. Every step is in the audit.
- Rows are counted in one number per space, kept in the statement that checks the limit and counted again whenever the admin or IT looks, and when a table or tool is deleted.
- Not in this delivery: a quota in bytes, stored files, tools per space, a notice to IT beyond the number on the tab.
- Tests: `tests/sql/011_quotas_test.sql` (144 cases) and `tests/browser/quotas.mjs` (desktop and 390 px) are new. All eleven SQL test files, the eight browser tests and `tests/phase0.mjs` pass locally. Not yet run on the real Supabase project.

Files: `db/core/011_quotas.sql` (new), `tests/sql/011_quotas_test.sql` (new), `tests/browser/quotas.mjs` (new), `admin/it.html`, `admin/space.html`, `pages/admin-it.js`, `pages/admin-space.js`, `help/admin-it.md`, `help/admin-space.md`, `docs/`, `db/core/README.md`, `tests/README.md`, the site book (`17-data`, `22-questions`, `23-gaps`, `07`, `09`, `10-notes`).
SQL to paste: `db/core/011_quotas.sql`, then `tests/sql/011_quotas_test.sql`. The files before it (004 to 010) must be run first.
Owner: paste the SQL, reload the site (Ctrl+F5), open IT admin > Quotas.

## 2026-11-27 - Day and night: the switch to day runs the same movement backwards
Changed (owner: "for dark mode dark flows downward and in switching to light mode it flows upwards", "it must not change the existing animation")
- To night: nothing changed. The dark page opens as a circle from the button, same speed, same curve.
- To day: before, the day page opened with that same circle, so both directions looked alike. Now the dark page lies on top and the circle closes back into the button (quicker than the way down: 0.34 s against 0.48 s, moving from the first instant; owner: the first version at equal length "feels slow than dark"), so the dark flows down to night and back up to day.
- The plain fade (older browsers, devices that ask for less movement) is as before. Display only: no contract, no SQL, no change for tools; a running tool follows as before.
- Tests: `tests/phase0.mjs` passes. Both directions were run in a real browser and looked at half-way: the theme changes, the choice is kept, no page error. `tests/browser/phase4.mjs` (it holds the check that a running tool follows) stops earlier, at "the tool did not show #fields input", on the build machine with and without this change; the part that passes the theme to a tool was not touched. To be run on the owner's computer.

Files: `kit/v1/shell.js`, `kit/v1/shell.css`, `book/08-every-page.md`.
SQL to paste: none.
Owner: reload the live site once (Ctrl+F5) and press the sun and moon button both ways.

## 2026-11-27 - The full fix request; own designs and own data storage are refused
Changed (owner: "site must give a detailed prompt to keep site guidelines and database needs and design needs and it must reject any new designs in html")
- **The fix request is one complete text.** Before: one paragraph ("correct these points, follow the starter kit"). A page brought from outside was made by an AI that never saw the kit, so that could not work. Now `kit/ai-fix.md`: (1) every point the site found, stops and notes; (2) how to rebuild: keep what the tool does, throw the old design away and map each part to a building block, move everything kept or fetched into tables with the right columns, types and sharing; (3) the whole starter kit; (4) the page itself. The AI must answer with the page, the help text, a list of tables and what it left out.
- The request adds the database rules by itself when the page kept or fetched anything, and the shelf's Excel library when the page names Excel files (SheetJS is told to be replaced).
- **Step "What the site found":** one way forward: "Copy the full request for the AI", "Download it as a file", "Show it", three numbered steps, and a line to take real data out of the page first. A page over 120,000 characters is not pasted: the person is told to attach the file.
- **The check now stops** (before: noted): own colours, pop-up boxes, a call to a server. New stops: cookies, a changed theme variable, more than 3000 characters of own styles.
- The SVG format name (`http://www.w3.org/2000/svg`) is no longer reported as an outside address.
- The starter kit says the same limits. All example pages and ready-made pages pass unchanged.
- Tests: 15 new checks in phase 3, new checks in phase 0 (the template's gaps, its blocks exist, one number for the style limit). All browser tests pass.

Files: `kit/ai-fix.md` (new), `kit/ai-prompt.md`, `kit/v1/pack.js`, `kit/v1/lib/index.json`, `pages/admin-tool.js`, `admin/tool.html`, `help/admin-tool.md`, `kit/tool-guide.md`, the tests, `docs/`, the site book (`18-builder`, `10-notes`, `04`, `09`, `21`).
SQL to paste: none.
## 2026-11-27 - A new tool opens its build page; "Use a ready-made page" removed
Changed (owner: "after Create tool it must take me to the admin page; the settings window only for tools created before"; "remove the ready-made page: IT creates common tools, departments create their own")
- **Create tool** now leads straight to the tool's own admin page, on Build, with one line saying what to do next. The settings window opens only from the tile of a tool that exists.
- **The builder has two ways:** "Build a new page" and "I already have a page". The third card and its step are gone. The example pages stay in the repo for IT and for the tests.
- The greeting uses one entry in the tab's session storage (`dame.made`, the tool's id, read once and removed).
- No function, no right, no SQL changed.
- Tests: phase 2 follows the new path (new checks: lands on the build page, greeting once, the window from the tile); phase 4 builds its two tools through "I already have a page" and checks that no third way is offered.

Files: `pages/admin-space.js`, `pages/admin-tool.js`, `admin/tool.html`, help, docs, the site book, the browser tests.
SQL to paste: none.

## 2026-11-27 - Accounts: My account, password change, reset by IT
Added (owner: "user accounts with profiles, basic username, password and a few more things as in a company; IT resets a password with a temporary one; this makes it a fully working site before health")
- **My account** (`account.html`, from the round account button): my name, sign-in, staff number and role (read only), my work details to keep up to date (job title, department, office, work phone), changing my password, everything I can open with my level, and my last ten sign-ins.
- **Changing the password:** the password I have now, then the new one twice (12 characters or more, small letter, capital, digit). The person stays signed in. The database looks itself whether the stored password changed before it writes the date and the audit line.
- **IT admin, People:** one line per person with one button, Open. The window shows last sign-in, password state and access, and holds everything that changes an account: correct name, staff number and work details; **Reset password** (Generate, press twice); switch off or on; IT admin on or off. Nothing on the page itself changes an account any more.
- **Reset:** the person is signed out everywhere at once, signs in with the temporary password, and must choose a new one before anything opens. The start page says who reset it and when.
- **Tighter than before, for new accounts too:** a temporary password counts for 7 days, and finishing needs the temporary password itself (the page remembers it from the sign-in; after a reload it asks again). Someone who still holds an old sign-in of that person, or changes the password behind IT's back, cannot finish in his place.
- The account menu shows an account made by IT by its username, not by its inner address. The start page says what to do about a forgotten password.
- New functions: `dame_account_get`, `dame_account_set`, `dame_password_changed`, `dame_user_get`, `dame_user_details_set`, `dame_user_password_reset`. Changed, additions only in what they answer: `dame_me` (+ username), `dame_users_list`, `dame_request_access`, `dame_user_create`. `dame_password_done` now takes the temporary password.
- Until `010_accounts.sql` is run the site works as before: My account and the two new parts of the person window say that they are not switched on yet.
- Tests: `tests/sql/010_accounts_test.sql` (85 cases), `tests/browser/accounts.mjs` (51 checks at each width). All ten SQL test files, seven browser tests and the hostile-tool test pass locally.

Files: `db/core/010_accounts.sql`, `account.html`, `pages/account.js`, `help/account.md`, `pages/admin-it.js`, `admin/it.html`, `pages/index.js`, `index.html`, `kit/v1/api.js`, `kit/v1/shell.js`, `kit/v1/shell.css`, the tests, docs, the site book.
SQL to paste: `db/core/010_accounts.sql` (after 009), then `tests/sql/010_accounts_test.sql`.

## 2026-11-27 - Tool page: "Tool admin" at the right edge
Changed (owner: "more natural on the right side")
- On a tool's page the "Tool admin" button now sits at the right end of the strip under the bar; Hub / space / tool stay on the left. Look only.

Files: `kit/v1/shell.css`. SQL to paste: none.

## 2026-11-27 - Space admin as tiles, icons to pick, Back goes where you came from
Changed (owner: "inside the space it doesn't keep the same design language"; "keep open source icons users can select"; "from tool admin it must go back to the tool: a tool's admin may not have space admin rights")
- **Space admin, Tools:** "Add a tool" on top, one tile per tool in its colour, and a window per tool: "Build and access" as the main button, name and look, managers, switch off, delete. A new tool opens its window at once, so the next step is in front of the person. The level for everyone is asked only after "Open to everyone" is ticked.
- **Icons:** 90 pictures (Lucide, ISC licence, files of the site in `kit/v1/icons/tiles/`) to pick for a tool's tile and a space's tile; one or two typed letters still work. Shown on the hub, in the space, on the admin tiles and in the page titles. The test space's two tools get pictures.
- **Back buttons:** the button names the page you came from and returns to it on the tab you left; it steps back in the browser history, so the browser's own Back no longer bounces you forward. Space admin opened from IT admin: "Back to IT admin". Tool admin: "Back to the space admin page" only for a space admin who came from it; otherwise "Back to the tool" (or to the space while the tool is not built). A page the browser shows again from its memory is read again from the database.
- For the Back buttons each browser tab keeps the addresses of the pages it visited (`dame.trail`, session storage, addresses only, gone with the tab). The storage test now allows this entry and checks that it holds nothing but addresses.
- No function, no right, no SQL changed.
- Tests: new checks for the tiles and windows, picking an icon and seeing it as a member, Back from tool admin for a space admin and for a manager, Back to IT admin, both windows on a phone. All browser tests pass.

Files: `admin/space.html`, `admin/tool.html`, `pages/admin-space.js`, `pages/admin-tool.js`, `pages/admin-it.js`, `pages/hub.js`, `pages/space.js`, `pages/tool.js`, `pages/book.js`, `pages/index.js`, `kit/v1/shell.js`, `kit/v1/shell.css`, `kit/v1/icons/tiles/`, help and guide texts, `docs/DECISIONS.md`, the browser tests, the site book.
SQL to paste: none.

## 2026-11-27 - IT admin, Spaces: add on top, a tile per space, changes in its window
Changed (owner: "looks confusing; add space first, then tiles; editing and deleting only after I press the tile")
- **Spaces now shows two things:** the button "Add a space" (and "Make a test space" until one exists), and one tile per space with its name, tools and members.
- **"Add a space" opens a window** with name, id, description and first admin. A refusal (no admin chosen, id used before) is said inside the window.
- **Pressing a tile opens that space's window:** its admins, switch off or on, delete by typing the id, and "Open its admin page" when you are one of its admins. Nothing on the page itself can change or delete a space any more. The window stays open and shows the new state after each action; Done, Escape or a press outside closes it.
- Only how the page is shown changed: the same `dame_space_*` functions, the same press-twice and typed-id confirmations, the same audit. No right, no SQL.
- Tests: phase 2, phase 4 and the rehearsal follow the new way; new checks: no form until asked, a tile holds nothing to change, the window keeps up with the database, both windows fit a phone. All browser tests pass.

Files: `admin/it.html`, `pages/admin-it.js`, `kit/v1/shell.css`, `help/admin-it.md`, the browser tests, `book/02-structure.md`, `book/10-notes.md`.
SQL to paste: none.

## 2026-11-26 - Admin pages: one part at a time, and folded tool details
Changed (owner's go on the two ideas noted at the finish)
- **The admin pages are tabs.** IT admin, space admin and tool admin show one part on screen at a time; the strip under the bar is the row of tabs. On a phone each page is now about one screen instead of 3,500 to 5,000 px.
- The open part is kept in the address (`#spaces`, `#audit`): a reload, the back button or a shared link opens the same part. Left and right arrows move along the tabs.
- **The Approvals tab shows a red count** when people are waiting.
- **Space admin, Tools:** a tool's managers and its delete field are folded under one button, "Managers (n) and delete". A tool is three lines until you ask for more; an opened fold stays open while you work in it.
- Only how the page is shown changed: no function, no right, no SQL. A part that is not on screen is still in the page; the database decides what a person may do, as everywhere.
- Tests: `tests/browser/parts.mjs` makes every test press the tab and open the fold before it uses what is inside, as a person does. New checks: one part at a time, the address keeps it, a reload opens it, the fold is closed on a fresh page. All SQL, browser and hostile-tool tests pass.

Files: `kit/v1/shell.js`, `kit/v1/shell.css`, `pages/admin-space.js`, `pages/admin-it.js`, the browser tests.
SQL to paste: none.

## 2026-11-26 - The site book, part for IT
Added (owner: "extremely detailed, with the logic and the decisions")
- Thirteen chapters "In detail, for IT" (`book/11..23-*.md`): the pieces and one request end to end; identity and sessions; the access model with every check and every function; the database; the sealed frame; uploads and versions; tables and rows; the builder and the AI; the audit; how it is tested; the decisions one by one; the questions IT will ask; open gaps and hand-over. Each says how it is done, why, what was considered and not done, and its limits, with the real names from the source.
- The book is grouped in three parts (overview, detail for IT, log). Presentation: the overview, the detail for IT, or one chapter.
- The text format learned `code` and bold with code inside.
- Corrected in passing: a call to a server in a page is a note at the check, not a stop (the frame blocks it at run time).

SQL to paste: none.
## 2026-11-26 - Finish: the site used as a careful phone user would
Changed (owner asked for a review of the whole site and a streamlined result)
- **The bar is one line at any width.** The name and "Sign out" moved into one round account button (the person's initials); a press opens name, email and Sign out. On a phone the name was cut and "Sign out" wrapped onto two lines.
- **Long admin pages have a strip of their parts** under the bar (IT admin, space admin, tool admin). A press goes to the part; the strip lights the part on screen. On a phone these pages are 3,500 to 5,000 px long.
- **Fingers:** every button, field and chip is at least 44 px on a touch screen; nothing stays "hovered" after a tap; a pressed button gives a little.
- **Phones with a notch:** the bar and page keep clear of the notch and the home line; the phone's browser frame takes the colour of day or night.
- **Fields:** one quiet arrow on every list, a colour is a swatch (not a full-width bar), a soft ring on the field in use.
- **Windows:** the page behind an open panel no longer scrolls; the panel from below has a handle; Tab stays inside the information panel.
- **Dates read as people say them:** "Today, 8:15 PM", "Yesterday, 4:02 PM", then the date, the year only when it is not this year.
- **Same order on every page:** the back button above the title. On the front door and the book card of a phone, one button per line.
- Type: tighter headings that break evenly, numbers in tables line up.
- Tests: the bar is one line and the account button works (`phase1`), the strip goes to a part (`phase2`). All SQL, browser and hostile-tool tests pass.

Files: `kit/v1/shell.css`, `kit/v1/shell.js`, `kit/v1/icons/chevron.svg`, the hub pages (viewport line, `data-sections`, `data-nav`), `admin/it.html`.
SQL to paste: none. The tool kit (`dame.css`, `dame.js`) is untouched: nothing changes for a tool.

## 2026-11-26 - The site book
Added (owner's decision)
- `book.html`, `pages/book.js`, `book/index.json`, `book/01..10-*.md`: the whole site explained in ten chapters, to read (chapters on the left) or to present (one part per slide; Next/Back, arrow keys, full screen, Esc).
- The hub has a "Site book" card with the chapters as shortcuts.
- The small text format of the help panel learned steps in a row (`=> a | b`), notes (`> text`) and tables.
- Rule from now on: every delivery that changes the site updates the chapter it touches and adds a line to `book/10-notes.md`.

SQL to paste: none.

## 2026-11-26 - New user: username and temporary password, as in the DAME hub
Added (owner's decision, see DECISIONS)
- `db/core/009_new_user.sql`: `dame_user_create(username, name, temporary password)`, `dame_password_done()`. `core.require_user` refuses an account everywhere until its temporary password is replaced; `dame_request_access` tells the start page.
- IT admin page: "New user" window (username, display name, temporary password, Generate). "Add by work email" stays as the second way.
- Start page: sign in with "work email or username"; "Choose your own password" at the first sign-in.
- Tests: `tests/sql/009_new_user_test.sql`; the rehearsal plays the whole path. The stand-in for Supabase Auth learned accounts made by the database and changing a password.

SQL to paste: `009_new_user.sql`, its test (after 008).

## 2026-11-26 - The review window opens every time; empty form fields
Fixed (found by the owner with a pasted tracker page)
- The window with a page's tables and columns opened only when something had to be made. Now it opens after every check of a page that lists tables, also when they already exist, so the columns can be seen and more can be added.
- A form field left empty (sent as "") for a date, number, choice or person column was refused. The shell now passes it as "no value". The starter kit tells the AI the same.

SQL to paste: none new.

## 2026-11-26 - Review window for a page's database tables; colour of a space
Added
- After the check of a page that saves data, a window opens with the tables and columns the site read from the page (its `dame-tables` block). More columns can be added there (name, kind, choices) before anything is made; "Create in the database and go on" makes the tables, live and preview copy.
- Added columns are written into the page's own list when the page is one file, so a page that draws its form from that list (the ready-made tracker) shows them by itself. For a page written by the AI the site offers "Copy a request for the AI to use the new columns".
- A note when a page's code saves to a table that neither the page lists nor the tool has.
- `db/core/008_space_look.sql`: `dame_space_look_get`, `dame_space_look_set`. Space admin page: icon and colour of the space; the hub tile uses them. The tool's edit button now reads "Change name, icon or colour".

SQL to paste: `008_space_look.sql`, its test (after 007). Until then the two fields are not shown.

## 2026-11-26 - Information button, usage guide, adding people, buttons in one hand
Added
- The information button (i) in the bar of every page. Hub pages show `help/<page>.md`; a tool shows its usage guide; a tool that is not live yet shows, with a red dot until pressed, the detailed guide to building a tool (`help/admin-tool.md`: before live, how to build, what to upload, the rules, the database).
- `db/core/006_help.sql`: `dame_tool_help_get`, `dame_tool_help_set`. Tool admin page: "Usage guide" (write, start from the site's text, see it as users will). With no guide written, the site writes one from the tool's name, description, tables and the reader's level.
- `db/core/007_add_people.sql`: `dame_user_add`, `dame_user_add_remove`, `dame_users_added`; `dame_request_access` lets an added address in at once. IT admin page: "Add a person".
- Choosing a file is a drop area instead of the browser's grey button.
Changed
- Quiet buttons are tinted pills, back buttons carry an arrow, the trail is pills: one hand with the theme.
- Until 006 and 007 are run on the real project, those two parts say so on the page and everything else works.

Decided: IT adds a person by email, never with a password (see DECISIONS).

SQL to paste, in order: `006_help.sql`, its test, `007_add_people.sql`, its test (after 004 and 005).
Owner: Ctrl+F5.

## 2026-11-26 - The look of the DAME hub: palette, mark, movement, day and night
Changed (owner's decision, see DECISIONS)
- `kit/v1/dame.css`: the hub's blue palette for day and night, soft shadows, rounder corners, gradient primary button, focus rings, a small rise when cards arrive. No class or variable renamed or removed; new variables added (`--dame-accent-2`, `--dame-on-accent`, `--dame-soft`, `--dame-surface-2`, shadows, easing).
- `kit/v1/shell.css`: glass bar with the mark, hero band on the hub and on a space, tiles with an icon in their colour that lift on hover, the mark above the sign-in card.
- Day and night button in the bar (sun and moon). The choice is kept in the browser (`dame.theme`), applied before the page is drawn by `kit/v1/theme.js`, and opens as a circle from the button where the browser can. Without a choice the device decides.
- A running tool follows the button: the shell tells it over its private line; what the person typed stays. Tools need no change.
- `kit/v1/icons/` (mark, sun, moon, arrow) and the tab icon. Motion is switched off for people who ask their device for less motion.

SQL to paste: none. Owner: Ctrl+F5.

## 2026-11-26 - The builder as a guide, buttons, speed
Changed
- `admin/tool.html`: the builder starts with three choices (Build a new page / I already have a page / Use a ready-made page) and then shows one step at a time. The next step appears only when this one is done. "Start again" and "Back" on every step.
- A step of its own asks "Does the tool need to save data in the database?" and says plainly that the data goes into the site's database and that the site makes the tables.
- "I already have a page": after the check, one button hands the page to the AI to be rebuilt for the site.
- Everything a person clicks is a button: back links, the trail in the tool bar, the DAME mark.
- Speed: every page sends its questions to the database together instead of one after another, and opens the connection to the database while its scripts load. Measured with 300 ms per database call: hub 0.69 s > 0.36 s, space 0.69 > 0.35, IT admin 1.65 > 0.69, tool admin 1.63 > 0.68, opening a tool 1.09 > 0.74.
- `tests/phase0.mjs`: a page may name the database of `config.js` in one early-connection hint, nothing else from outside.

SQL to paste: none new. Owner: Ctrl+F5.

## 2026-11-26 - Hardening, the builder's rough edges, the department rehearsal
Added
- `db/core/005_hardening.sql`: setting `signup_domains` (who may ask for access), `dame_settings_get`, sign-ins written to the audit. Replaces `core.require_login`, `dame_request_access`, `dame_setting_set`.
- Shell: `Dame.download` is now carried out by the site (allow-list of 13 file kinds, 100 MB, 20 a minute); 300 requests per 10 seconds per open tool; a tool's script errors shown in a strip (manager: the error and "Copy for the AI"; user: "tell its manager").
- Builder: with a page pasted in step 3 the starter kit asks the AI to rebuild that page; files chosen without their folders are matched by name; a note when a page uses no building block; "Open the preview" and "Make live" appear right after the upload.
- `kit/v1/dame.css`: plain HTML (headings, fields, buttons, tables) inside a tool looks like the site by itself. Additions only.
- IT admin page: "Who may ask for access". A two-letter name now gets a valid id suggestion.
- `examples/departments/`: six stand-alone tools. `tests/browser/company.mjs`: the rehearsal. `docs/IT-REVIEW.md`.
Changed
- The tool's frame lost `allow-downloads` (`sandbox="allow-scripts allow-forms allow-modals"`).
- Hostile tool: 33 attempts (new: five file saves, a direct download, a flood).

Decided: charts wait; when built they will be a block of the kit, not a library. See DECISIONS.

SQL to paste, in order: `004_tables.sql`, its test, `005_hardening.sql`, its test.
Owner: the ten steps in `STATUS.md`.

## 2026-11-26 - Phase 4: tables from the site, the data service, the test space
Added
- `db/core/004_tables.sql`: `dame_table_create`, `dame_table_add_column`, `dame_table_drop`, `dame_tables_list`; `dame_rows_list / _get / _add / _update / _remove`; `dame_tool_people`. Deleting a tool now deletes its tables.
- The shell answers `Dame.table(...)` calls through the data service, always for its own tool. Kit: `Dame.people()`.
- `admin/tool.html`: the Data section (tables, new table form, add a column, delete), "Create the tables" in the builder, the "saves rows" option of the starter kit, ready-made pages.
- `kit/starter/tracker.html`: a list and form for any table, no AI. `examples/converter/index.html`: a stand-alone example.
- `admin/it.html`: "Make the test space".
- Tests: `tests/sql/004_tables_test.sql`, `tests/browser/phase4.mjs`.

Changed
- Upload check: one page is accepted whatever its file is called; browser storage is a stop, not a note; tables are read from the page's `dame-tables` block or from `dame.json`.
- The starter kit is not copied without a description.
- `kit/ai-prompt.md`: new gaps `{{DATARULE}}` and `{{DATA}}`.

SQL to paste, in order: `db/core/004_tables.sql`, then `tests/sql/004_tables_test.sql`.
Owner: the steps in `STATUS.md`.

## 2026-11-26 - Phase 3b: one website from many teams (guided builder, building blocks, shelf)
Added
- **Guided builder** on `admin/tool.html`: describe, copy the starter kit, paste the answer, see what the site found (with a ready fix request for the AI), upload. "Use the starter page as it is" gives a working tool in a minute.
- **Starter kit**: `kit/ai-prompt.md` (template) + `kit/starter/index.html`, filled per tool by the site.
- **Building blocks**: about 30 new classes in `kit/v1/dame.css`; `blocks.html` + `pages/blocks.js` show each with its code.
- **Kit**: `Dame.drop`, `Dame.download`, `Dame.progress`, `Dame.pause`.
- **Shelf**: `kit/v1/lib/` with ExcelJS 4.4.0; the shell puts a shelf library in place of its line.
- **Reference tool**: `examples/parts-extractor/index.html`.
- Trail "Hub / Space / Tool" on the tool page; a friendly "not built yet" screen.

Changed
- Upload check: adds the kit lines itself; accepts pasted code; new stops (own header, password field, own font, worker, unknown library) and notes (own colours, pop-up boxes).
- Kit bug fixed: a download made by a tool was blocked by the kit's own link handling.
- `kit/tool-guide.md`, `help/admin-tool.md` rewritten for the guided flow.
- Tests: `tests/browser/phase3.mjs` and `tests/phase0.mjs` extended; the hostile tool is now uploaded around the checks, as an attacker would.

SQL to paste: none. Reload the site (Ctrl+F5).
Owner: the steps in `STATUS.md`.

## 2026-11-26 - Phase 3: running a tool, uploads and versions
Added
- `db/core/003_versions.sql`: versions (announce, send, close; preview; make live; roll back), the private file store `tools` with its two rules, `dame_tool_open`.
- `tool.html` + `pages/tool.js`: the shell. `frame.html`: the host of the sealed frame.
- `kit/v1/dame.js`: kit v1 (`Dame.ready`, `Dame.toast`, links; tables and files answer from phase 4). `kit/v1/dame.css`: `dame-toast` added.
- `kit/v1/pack.js` + `pack.html`: files or a zip are read, packed into one file per page and checked, in a hidden helper page.
- `admin/tool.html`: Files and versions (upload, preview, Make live, Roll back).
- `examples/hello-tool/`: a first tool to upload.
- Tests: `tests/sql/003_versions_test.sql`, `tests/browser/phase3.mjs` with the hostile tool in `tests/browser/fixtures/hostile/`.

Changed
- `tool.html` and `admin/tool.html` may show this site's own frames (`frame-src 'self'`): the sealed frame's host and the file reader.
- `tests/phase0.mjs` checks that `frame.html` carries exactly the sealed-frame policy of `pages/tool.js`.
- `tests/sql/001_core_test.sql`: the file check `dame_file_allowed` answers "no" instead of refusing, so it is tested in 003.
- SECURITY: "The sealed frame, as built" with its known limits. DECISIONS: O1 closed (accepted for the demo), phase 3 choices.

SQL to paste, in order: `db/core/003_versions.sql`, then `tests/sql/003_versions_test.sql`.
Owner: the steps in `STATUS.md`.

## 2026-11-26 - Phase 2: spaces and tools
Added
- `db/core/002_spaces_tools.sql`: 21 functions for spaces, tools, admins, members, managers, access, people lookup, audit by space and tool. `dame_audit_list` replaced (same rights) so it names people and places for the new actions.
- `admin/it.html`: Spaces section (create with first admin, admins, switch off and on, delete by typing the id).
- `space.html` + `pages/space.js`: the caller's tools as tiles with his level.
- `admin/space.html` + `pages/admin-space.js`: tools (create, change, on/off, delete, managers), people, admins, name, audit.
- `admin/tool.html` + `pages/admin-tool.js`: access list and audit of one tool; Files and Data still to come.
- `kit/v1/shell.js`: person picker, people lists, typed delete, shared audit table, action runner.
- Tests: `tests/sql/002_spaces_tools_test.sql` (131 cases), `tests/browser/phase2.mjs`.

Changed
- Audit tables have a "Where" column (space / tool).
- `tests/sql/run-local.mjs` runs every core file and proves each refuses a second run.

SQL to paste, in order: `db/core/002_spaces_tools.sql`, then `tests/sql/002_spaces_tools_test.sql`. `tests/sql/001_core_test.sql` may be run again: it now also covers the new functions (238 cases).
Owner: the steps in `STATUS.md`.

## 2026-11-26 - Phase 1: sign-in, approval, hub, IT admin
Added
- `db/core/001_init.sql`: schema `core`, require-checks, security check, ten `dame_*` functions.
- `index.html` + `pages/index.js`: sign in, request access, waiting and switched-off screens.
- `hub.html` + `pages/hub.js`: the caller's spaces as tiles (none until phase 2), IT admin card.
- `admin/it.html` + `pages/admin-it.js`: approve, refuse, switch off and on, IT admin role, AI setting, audit.
- `kit/v1/api.js`: sign-in, session (kept in the browser, renewed, 12 hours), `DameApi.rpc`. `kit/v1/shell.js`: user and Sign out in the bar, page guard.
- Tests: `tests/sql/001_core_test.sql`, `tests/sql/run-local.mjs`, `tests/browser/phase1.mjs` with `mock-supabase.mjs`.

Changed
- Every page's security policy now names the one database address. `tests/phase0.mjs` checks it equals `config.js`.
- `kit/v1/dame.css`: one addition, `[hidden]` always hides (contract 4: additions only).
- `tools/serve.mjs`: optional rewrite hook, used by tests only.
- DECISIONS: O2-O4 decided, O1 restated, phase 1 choices listed. DEMO-STACK: two rows (session, email proof).

SQL to paste, in order: `db/core/001_init.sql`, then `tests/sql/001_core_test.sql`.
Owner: the ten steps in `STATUS.md`.

## 2026-11-26 - Phase 0: skeleton
Added
- Pages (placeholders): `index.html`, `hub.html`, `space.html`, `tool.html`, `frame.html`, `admin/it.html`, `admin/space.html`, `admin/tool.html`.
- `kit/v1/`: `dame.css`, `dame.js` (empty), `shell.js`, `shell.css`, `api.js`, `config.js`, `icon.svg`, `README.md`.
- `kit/dame.schema.json`; `help/` texts for the seven hub pages.
- `tools/serve.mjs`; `tests/phase0.mjs`.
- `docs/RUNBOOK.md`, this file. `.nojekyll` so GitHub Pages serves every file as it is.
- Seed docs as supplied: BEDROCK, DEMO-STACK, SECURITY, DECISIONS, STATUS, kit texts, README, PROJECT-INSTRUCTIONS.

Decided in this delivery
- `kit/v1/shell.css` is a new file beside the planned layout: hub-only classes (`hub-*`) stay out of `dame.css`, so they never become part of the promise to tools.
- The base path comes from the address of `api.js` at run time. No page, script or doc holds the account name; the test refuses it.
- Hub pages refuse to run inside a frame by script, because Pages cannot send the header for it (row added to DEMO-STACK).
- `api.js` refuses a secret or service key if one is ever put in `config.js` and says so on the start page.

SQL to paste: none.
Owner: switch on Pages; answer O1-O4 in `DECISIONS.md`; supply `docs/IT-GUIDE.md`.
