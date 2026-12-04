# Decisions

## Owner, for the demo (2026-11-26)
- Demonstration on GitHub Pages + Supabase; IT takes it from there.
- Repo `toolsDame`, from scratch.
- Hub > Space (department) > Tool. Space admin is super user of his space.
- Tile admins create tools, upload HTML and create tables from the site; no repo, no SQL.
- Every page: info icon, notes, ideas, AI prompt by site setting.

## Owner, 2026-11-26 (answers to O1-O4)
| # | Decided | How it is built |
|---|---|---|
| O2 | "Anything is fine for now." | One session per person, 12 hours, enforced in `core` (`core.sessions`, checked by every `core.require_*`). Holds on any Supabase plan. |
| O3 | "Proceed with what works, optimise later." | The exact project address is written in each page's security policy and in `config.js`; `tests/phase0.mjs` fails if they differ. Changing the project means editing those lines; a helper script can come later. |
| O4 | "Keep the default; IT will bring its own." | Supabase's default: a new account must open the link in a confirmation email before it can sign in, then waits for an IT admin. Limit: the built-in sender allows only a few emails an hour. |

## Owner, 2026-11-26 (O1, closed)
- The account's other repos (the earlier DAME hub and others) are separate projects and stay as they are, Pages included.
- Accepted risk for the demo: GitHub serves every Pages site of one account from one address, so a script on any of those sites could read a signed-in DAME session kept in the browser. Condition: sample data only (already the rule in DEMO-STACK).
- IT's platform has its own address, so the risk does not carry over.

## Built in phase 1 (say if any should change)
- A tool is named by its space and its id together: `core.require_tool(space, tool, level)`, `core.has_tool(user, space, tool, level)`. Tool ids are unique inside a space, not across the site.
- ~~An IT admin is not a member of any space by being IT admin.~~ Replaced by the owner on 2026-11-27, see below.
- Nobody changes his own account or role; switching an account off also removes its IT admin role and ends its session at once.
- Refusing a waiting account switches it off (it can be switched on later). Accounts are never deleted.
- The first IT admin is made once by the owner in the SQL editor: `select core.make_first_admin('email');`. It refuses when an IT admin exists.
- Page scripts live in `pages/` (one per page), beside the planned layout.

## Built in phase 2 (say if any should change)
- **An IT admin may name himself admin of a space.** BEDROCK says nobody raises himself; an IT admin can already name anyone, and with one person on the site the demo could not start otherwise. It is written to the audit. Stricter choice for IT: forbid it, so two people are always needed.
- A space id and a tool id together may have 59 characters at most, because the tool's database name (`t_<space>__<tool>`) may have 63.
- "People in this space" (members) is its own list. A member sees the space and gets the tools marked "open to the space", nothing else. A person given one tool by name sees the space too, with that tool only.
- A space switched off by IT stays open to its admins (to repair it) and closed to everyone else. A tool switched off stays open to its managers and the space admins.
- "The last admin cannot be removed" counts only approved accounts: an admin whose account is switched off does not count.
- Deleting needs the id typed in full, on the page and again in the database. Phase 2 deletes the core rows; files and tables are added to the same delete in phases 3 and 4.
- People are looked up by name or email (at least 2 letters, 20 results, approved accounts only) by IT admins, space admins and tool managers. Members cannot look people up.
- Not built yet from the Roles table: a space admin tightening site settings for his space. It belongs with the AI prompt in phase 5.

## Built in phase 3 (say if any should change)
- An upload is three steps: announce the pages (name, size, fingerprint), send the files, close the version. A closed version can never change: the database refuses it and the file store has no rule that allows a change or a delete.
- A new version becomes the preview by itself. Make live and Roll back need two presses. Roll back is "Make live" of an older version; all versions are kept.
- Only pages (`.html`) are stored. The browser packs style sheets, scripts, pictures and fonts into each page before upload.
- The tool gets `{ id, name, level }` from `Dame.ready()` and nothing else about the user.
- A tool moves between its own pages by plain links (`<a href="other.html">`); the kit and the shell do the rest.
- Files are read and packed in a hidden helper page (`pack.html`), so the admin page itself never touches what is inside an upload.
- `Dame.table` and `Dame.files` exist and answer "arrives in phase 4" until then.
- `examples/hello-tool/` is a first tool to upload.

## Owner, 2026-11-26 (phase 3b: one website from many teams)
- A small shelf of approved libraries, provided by the platform. Yes.
- Different teams and very basic users build tools with AI. The site must say exactly what is needed when a tile is made, hand out a starter kit for the AI, and do the hard work itself.
- Security is never weakened for convenience.
- A second person approving before "Make live": later.

## Built in phase 3b (say if any should change)
- **One file per tool.** A tool is one `index.html`. The person pastes the AI's answer into a box; the site makes the file. Several files or a zip remain possible for people who build that way.
- **The starter kit** is one text made by the site for each tool: the rules, the building blocks, the kit's functions, the chosen libraries, a starting page with the tool's name, and the person's description. It holds no address, key, token or person. It is copied or downloaded and given to the approved AI.
- **The site fixes what it can and explains the rest.** It adds the two kit lines itself, removes a page's own security policy and icons, and ignores the words an AI writes around the code. What it cannot fix it lists in plain words, and it writes the fix request for the AI.
- **The checks hold the look:** a tool's own `<header>`, `<nav>`, `<footer>`, a password field, own fonts, outside files, frames, workers and unknown libraries stop the upload. Own colours and pop-up boxes are noted, not stopped.
- **No background workers.** Not allowing them keeps the wall as it was. Long work is done in steps with `await Dame.pause()` and a progress bar. The reference tool was rewritten that way.
- **The shelf** (`kit/v1/lib/`): first library ExcelJS 4.4.0 (MIT), the publisher's file byte for byte, fingerprint recorded and tested. It reads and writes `.xlsx`, not the old `.xls`. SheetJS was not used: its current version is not published where this build can fetch it, and the version that is has known flaws.
- **Building blocks**: `dame.css` grew from 9 to about 40 classes (additions only). `blocks.html` shows each with its code. A test fails if a block is missing from the starter kit or from that page.
- **Kit additions**: `Dame.drop`, `Dame.download`, `Dame.progress`, `Dame.pause`.
- The description typed in step 1 is kept in the person's browser only (so a reload does not lose it). Keeping it in the database comes with the help text in phase 5.
- A tile that is not built yet shows "being prepared" to people and "Build this tool" to its manager, not an error.
- **Tile icons** (`kit/v1/icons/tiles/`): 90 pictures from Lucide (lucide-static 1.81.0, ISC licence, text in that folder), files of the site, no outside source. The database keeps the icon as one short text, as before: `i-fan` is the picture "fan", any other text is shown as letters. Only names in the list in `shell.js` become a picture. No SQL.
- **Going back**: a "Back to ..." button names the page the person came from (IT admin, space admin, the tool) and steps back in the browser history instead of opening the page again. For that each browser tab keeps the addresses of the site's pages it visited (`dame.trail` in the tab's session storage: addresses only, gone when the tab closes). The tool admin page never points a manager to the space admin page unless he came from it.
- `examples/parts-extractor/` is the old hub's Parts List Extractor rewritten for this site: same extraction rules, one file, building blocks, shelf library, no worker.

## Built in phase 4 (say if any should change)
- **Nobody runs SQL for a tool's table.** `004_tables.sql`, pasted once by the owner, installs the table maker. From then on a tool's manager makes tables on the tool's Data page, or presses "Create the tables" when a page declares what it needs. The database writes and runs the SQL itself, from checked names and a fixed list of types.
- **A page declares its tables inside itself**, in `<script type="application/json" id="dame-tables">` (same content as `dame.json`, which still works for tools made of several files). One file per tool stays true.
- **Levels on the three presets.** Team: read sees all; contribute adds and changes his own; edit changes anyone's; approve deletes. Private: each person only his own rows, also hidden from managers; adding, changing and deleting his own needs contribute. Reference: everyone reads; every change is for the tool's managers and the space admins only.
- **The preview has its own rows.** Every table exists twice (live and preview copy). In the preview a manager may do everything; nothing there touches real rows.
- **What a table can and cannot do yet.** Columns can be added and removed (removing: see 2026-11-27, the Data page as a sheet). A column cannot be renamed or retyped, and a table cannot change its preset: make a new table. A table is deleted only after its name is typed; its rows go with it.
- **Limits:** tables a tool and columns a table by the space's quota since file 011 (before: fixed at 30 and 60), text 1,000 characters, long text 20,000, a list returns at most 1,000 rows, filters match exact values only. Empty values sort last.
- **File columns are refused for now** ("not built yet"), also from a declared list. `Dame.files` still answers "not built".
- **Rows are not written to the audit one by one.** Each row carries who added it, who changed it last and when. Making, extending and deleting tables is in the audit.
- **A tool learns the names of the people who have it** (`Dame.people()`: id and name, no email), to show who added a row and to choose a person.
- **A list and form without AI:** `kit/starter/tracker.html` builds itself from a table's definition. The builder offers it ready-made, and for a tool's own tables once it has some.
- **The test space** (IT admin page, one press): the space "Test space" with two empty tools, Converter and Tracker, to be built by hand with the ready-made pages.
- From the walk as a basic user, fixed here: one page is accepted whatever its file is called; a page that uses the browser's storage is stopped at the check; the starter kit is not copied without a description; ready-made pages are on the site, not only in the repo.

## Built in the hardening round (say if any should change)
- Who may ask for access is a site setting (`signup_domains`), empty by default so the demo keeps working; IT is warned on the page while it is empty.
- A sign-in is audited once per session, when the site first sees it.
- Downloads from a tool are saved by the shell, never by the frame. Allowed kinds: xlsx, xlsm, csv, txt, json, pdf, png, jpg, jpeg, docx, pptx, xml, md. No html, no programs, no scripts, no archives.
- Limits per open tool: 300 requests in 10 seconds, 20 saved files a minute, 100 MB a file.
- A tool's script error is shown in words to its managers only; other users are told to tell the manager.
- Charts: not now. Later as a small building block in the kit (bars and lines from a table), so no second library has to be trusted.
- Review before live, quotas, export: later, as ranked in `IT-REVIEW.md`.

## Owner, 2026-11-26 (the builder)
- The builder shows one step at a time; a step shows only when the one before is done. It starts with a clear "Build a new page" choice.
- Where a tool saves data, the page says "database" in plain words.
- Anything clicked with the mouse looks like a button.
- Pages must open fast: a page asks the database everything it needs at once.

## Owner, 2026-11-26 (the look)
- The site takes its look from the earlier DAME hub: the blue palette, the mark, the icons, the movement, the day and night button. This changes "nothing is taken from DAME HUB" for the look only. No code, data, table or structure of the hub is used; the hub repo was read, not touched.
- Text on buttons uses a slightly darker blue than the hub (#0078B8) so that white text stays readable; the mark, the hero and the icons keep the hub's bright blue.
- The theme choice is one word in the browser's storage of the site. A tool cannot read it; it is told "day" or "night" by the shell.

## Owner, 2026-11-26 (information button, adding people)
- Every page has an information button. A tool that is not live explains to its manager, in detail, how to build it; a live tool shows its usage guide.
- The IT admin adds people from the IT admin page. Built differently from the earlier hub on purpose: the hub wrote the account and a temporary password straight into the sign-in service's tables. Here the email is approved in advance and the person signs up himself. Reasons: no one ever knows another person's password; nothing depends on the inner tables of Supabase Auth; the same step works with company sign-in on the target.
- A usage guide is plain text, 4000 characters, shown as text.

## Owner, 2026-11-26 (new user as in the DAME hub)
- The owner asked for the hub's way: IT makes an account with a username and a temporary password, no email. Built in `009_new_user.sql`. This replaces the earlier choice "by email only" as the first way; adding by email stays.
- What it costs, said plainly: (1) the IT admin knows the temporary password until the first sign-in; (2) the function writes one row into each of Supabase's own tables `auth.users` and `auth.identities`, which Supabase does not promise to keep stable; (3) such an account has no email, so a forgotten password needs IT.
- What limits it: only IT admins can call it; the password is stored only as a one-way hash and is never in the audit; the database itself refuses the account everywhere until the password was replaced, and checks that by looking at the stored hash; the sign-in service refuses re-using the temporary password.
- Not part of the target: with company sign-in, IT's directory makes accounts.

## Owner, 2026-11-26 (the site book)
- The site explains itself: a site book on the site, to read or to present, so no separate presentation is needed. Notes, logic and decisions are written there as the work goes on.
- Kept up to date with every delivery (chapter touched + "Notes and changes").
- Only signed-in, approved people can open it. It holds no key, address or personal data.

## Owner, 2026-11-26 (the finish)
- The look and feel is judged as a careful phone user would: one-line bar, finger-sized targets, notch-safe, calm movement. These live in `kit/v1/shell.css` only; contract 4 (`dame.css`, `dame.js`) is not touched by look-and-feel work on hub pages.
- Admin pages show one part at a time (tabs), the open part kept in the address; a tool's managers and delete field are folded in the space admin (owner's go, same day). Showing only: contract 3 stands, the database enforces.

## Owner, 2026-11-27 (builder)
- **After "Create tool" the person lands on the tool's own admin page**, on Build. The settings window (name, look, managers, switch off, delete) is for a tool that exists and opens from its tile.
- **"Use a ready-made page" is removed.** IT builds the common tools; a department's admins build their own. The builder has two ways: build a new page, or bring a page. The example pages stay in the repo (`examples/`, `kit/starter/`) for IT and for the tests; this replaces the two lines above about offering them ready-made.
- The test space keeps its two empty tools; they are built like any other tool.

## Owner, 2026-11-27 (accounts)
- Every person has an account page; IT can reset a password with a temporary one. Health comes after this.
- **Who changes what.** The person: job title, department, office, work phone, and his password. IT only: name, username (never changed), staff number. Reason: name and staff number say who someone is to the admins who give access; a person renaming himself "IT admin" must not be possible.
- **Reset is IT's, by voice.** No "forgot password" email: accounts with a username have no email, the owner keeps the sign-in emails at their default, and company sign-in replaces all of it. IT must be sure who is asking (call back).
- **Nobody resets his own password** (he changes it on My account) and nobody resets a waiting or switched-off account.
- **An IT admin can reset another IT admin.** Accepted for the demo: it is in the audit with both names, and the person is told at his next sign-in who did it. The target has no such path (company sign-in).
- **A temporary password counts 7 days** and must be typed again to finish (the page keeps it in memory from the sign-in, never in storage). Reason: after a reset because "someone may know my password", that someone may still hold a sign-in for up to an hour; without this he could set a password himself and get in.
- **The person's own password rule** (12 characters, mixed) is checked by the page and by the sign-in service's own minimum length; the database never sees a password. The password he has now is checked by a real sign-in that is closed at once.
- **People on the IT page follow the same design language as spaces and tools:** one line, one button, changes only in the window.
- Not done: a person changing his own name; password history; forced change every N days (current guidance is against it without a sign of leakage); lock-out after wrong tries (the sign-in service limits tries by itself).
## Owner, 2026-11-27 (one look, one place for data; the full fix request)
- Owner: "it must reject any new designs in html"; "almost all users will come up with stand-alone htmls and some database logics which we need to streamline"; "a detailed prompt will help us keep everything aligned".
- **A design of its own stops the upload.** Own colours, pop-up boxes, a changed theme variable and more than 3000 characters of own styles are now stops (colours and pop-ups were notes). Own fonts, header, menu and footer already were. Plain HTML with no styles still passes and takes the site's look: that is no design of its own.
- **Data outside the site's tables stops the upload.** Browser storage (already), cookies and a call to a server (was a note). The starter kit always said such a page is refused; the check now does it.
- **The fix request is complete in itself** (`kit/ai-fix.md`): the points found, how to rebuild the look and the data, the whole starter kit, the page. It replaces the one-paragraph request, which assumed the AI had seen the kit.
- What this does not do: the check reads the page as text. Code that builds its look or its storage calls in a hidden way is not seen. That stays accepted: the check keeps the site aligned and saves time; the sealed frame and the database protect (see "The check is help, not the wall").
- 3000 characters is a first number (the largest example page has 328). Say if it should move.

## Owner, 2026-11-27 (quotas)
- Owner: "this to be implemented with min quota with IT admin page controlling the quota and space admins can request IT team to increase the quota, this is very important"; "make rows 10,000 as default and 60 columns as default and 10 tables per tool by default"; "quotas design language must be the same tile kind as we use in spaces".
- **Three limits per space:** rows in the whole space (10,000), tables in one tool (10), columns in one table (60). The owner first thought of tables and columns only; rows were kept because rows are the only thing that fills a database (an empty table is a few kilobytes), and he set the row default himself.
- **Read as:** the row limit holds for the space as a whole, not per tool. Per tool it would not bound a space, because a space may have any number of tools. Say if it should be per tool.
- **Fixed limits became quota.** 30 tables a tool is now 10 by default (IT can give up to 100); 60 columns a table stays the default (IT can give up to 200). A tool that already has more than its limit keeps its tables; it can make no new one.
- **IT sets, the space admin asks.** Two functions with two different checks. A full space still reads, changes and deletes.
- **The count is one number per space**, kept in the same statement that checks it and counted again whenever someone looks. It is not a count per add over every table: that would slow every save as tables grow.
- **Tools per space (file 012, the same day):** owner: "yes add tools limit too". Default 10, IT may give 1 to 200. Reason: tables are limited per tool, so a space had no ceiling. The quota functions take the tools number as a last, optional argument: pages from before 012 keep working.
- **Not in this delivery:** a quota by size in bytes, a quota on stored files, a message to IT when a request arrives (IT sees a number on the Quotas tab).

## Owner, 2026-11-27 (what the database is for; the site book is shown to IT admins only)
- Owner: "the whole site design is on the assumption that the IT team will anyway move the whole site to their servers and inside domains; keep the book in the repo, no need to move it to the database; accordingly ensure database usage."
- **The rule, for every later choice.** The database holds what people enter and what must be checked per person on every request: accounts, rights, the rows of tools, table definitions, versions, the audit, settings. Everything the site itself is made of stays a file of the site: pages, the kit, help texts, the starter kit for the AI, examples, the site book. On IT's servers, inside the company's domains, the web server decides who reaches a file; putting site content into tables would be work IT has to undo.
- **The site book stays in `book/`.** The hub shows its card to IT admins only; `book.html` opens the book for IT admins only and loads no chapter for anyone else.
- **Said plainly: in the demo this is show and hide, not a lock.** The demo is a public test site; a chapter is a file with an address, as every page and every document in `docs/` is. The book holds no key and no data. On the target IT closes `book/` (and, if it wishes, `docs/`) with one web-server rule; that step is in the hand-over list.
- **Withdrawn the same day:** a version that moved the book's text into the database (`011_book.sql`, two functions, a book file loaded on the page). It was built on a branch, never merged, and its SQL was never part of `main`. If it was pasted into the Supabase project by any chance, say so: a small file removes it.
- **The book was reread against the repo** and grew a part "What a reviewer asks": threats one by one, who can give what to whom, where data lives and what happens to it, running it. Limits found while writing it and recorded as gaps: a tool's manager decides the code that acts as each user (so "private" rows do not hold against him); a manager may give his tool to anyone on the site; removing a member leaves access given by name; a delete is final; nothing has a retention period; a push is live with no review; a tool's request limit sits in the shell, not in the database; an IT admin who resets a password could sign in as that person (audited, and the person is told).

## Owner, 2026-11-27 (the book must win an approval)
- Owner: the people who see it have limited time and attention; visuals help to discuss details and create interest, in the notes and in the presentation.
- **Rule for the book from now on:** a picture before a list. Every new mechanism gets a picture in its chapter, and the 5-minute chapter is kept true with every delivery.
- **Pictures are text.** A few lines between `:::kind` and `:::`, drawn by the site with `textContent`: no image files, no library, no HTML from data, the same in day and night. Seven kinds; a new kind is an addition to `DameShell.rich`.
- **Pointer tools draw only on the presenter's screen** and keep nothing.

## Owner, 2026-11-27 (the final database for IT)
- Owner: "without changing anything on the site, rewrite database codes or any other codes that needed, as we wrote many things on the go and may be duplicated; I need final version code/sql or logics on the repo so that it is easier for the IT to migrate"; then "ensure to test the final codes match the behaviour of the current site repo".
- **`db/` holds the database once.** Owner, the same day: "dont keep db twice, lets streamline for single files". The twelve step files (`db/core/001..012`) were proved identical to the final files, then removed; they stay in the repository's history (commit `eaada5f`). `db/install/` became `db/`.
- **`db/check.sql` says whether a database is the final version** (a fingerprint of functions, columns and settings keys); `run-local.mjs` keeps it true.
- **A change to a running database comes as one `db/upgrade.sql`**, only the change, tested on the version before, and removed by the next delivery once it ran. So the repository never shows the database twice.
- **The SQL tests are named by subject** (`accounts_test.sql`, not `010_accounts_test.sql`); their content is unchanged.
- **The pages lost the branches for a half-built database** ("not switched on yet: the owner pastes 0xx..."), and the tools number is always sent. Where a read can fail for other reasons (a person's card, a tool's guide) the page still says so in plain words.
- **Function bodies copied character for character**, only the comments around them rewritten, so the live database and the install run the very same code.
- **The rest of the pages and the kit were reviewed and left as they are.** Every `dame_*` function the site calls exists and every function exists for a reason (the row functions are called by name built in `pages/tool.js`; `dame_file_allowed` by the storage policies; `dame_site_info` is the one function open to a signed-out visitor). The repeats left in the pages are one- to three-line helpers inside each page; moving them into the shared kit would change every page for no gain in safety or clarity, so they stay.

## Open with IT (target; the demo uses the stand-in in `DEMO-STACK.md`)
| # | Decision | Proposed |
|---|---|---|
| D1 | Where it runs | Company cloud subscription or on-premises containers |
| D2 | Sign-in | Company SSO (OpenID Connect) with MFA |
| D3 | Web addresses | `hub.<domain>` + wildcard `*.apps.<domain>` |
| D4 | Databases | PostgreSQL: one server for core, one for spaces, a database per space |
| D5 | Code source | Upload from the site; company Git optional |
| D6 | Network reach | Internal + VPN, or internet behind Conditional Access |
| D7 | Data class allowed | Internal technical and work data |
| D8 | Server-side code in tools | Not in version 1 |
| D9 | Quotas per space | 5 GB data, 200 MB a version, 50 tools, 10 versions |
| D10 | Retention | Restore 35 days; audit 3 years |

## 2026-11-27 - The Data page as a sheet; removing a column
- Owner: "regular users can't visualise the existing db table; make it like Excel or a table view where they can add or remove columns easily and understand how data is being saved, without exposing data".
- **Each table is drawn as a sheet**: column letters, row numbers, each column's name and kind in the head, two made-up example rows in grey (by kind: "Some text", 12, a date, Yes, the first choice, "You"). The grid is built from the column list only; the page never reads a saved row, so nothing is exposed, whoever looks. The five site columns are hidden and shown with one button. A new table is drawn while its columns are typed.
- **Adding** is the "+ Column" cell at the end of the head, kept in view on a wide table; the form opens only after it is pressed.
- **Removing** is the x next to a column's name, then typing the name, as for deleting a table. New function `dame_table_drop_column` (`db/07_data.sql`; `db/upgrade.sql` for the live project): tool managers only; never one of the five standard columns; a table keeps one column of its own; the name is used in SQL only after it is found in `core.tool_tables`; live and preview copy both; the audit keeps the kind and how many rows had a value. The book used to say removing waits for an export, because it destroys data; it is now handled like deleting a table (typed name, the loss said in plain words, audited). Export stays on the list.
- A live page that still sends the removed column is refused on save, with a message that names the table's columns; it is not silently ignored. So after an add or a remove the table shows "Copy the request for the AI", which tells the AI exactly what changed.
- Not done: renaming or retyping a column (needs the values copied; later).

## Owner, 2026-11-27 (IT admin acts as admin of every space)
- Owner: "IT manager doesn't have access to all spaces and tools by default ... similarly space admin to have access to all tools in that space by default".
- **An IT admin acts as admin of every space and has the top level ("approve") on every tool**, switched off or not, without naming himself. He sees every space on the hub, opens its admin page and every tool's admin page, makes and deletes tools, gives access, makes tables, uploads and makes live.
- **Why this does not weaken the site:** an IT admin could already name himself admin of any space in one step. The default removes the step, not a barrier. What the step gave, a trace, is kept: every change is audited under his name as before, and **opening a tool he is not named in writes `it.tool_opened`** (tool, version, preview or not).
- **What stays as it was:** private rows are seen by their owner only, also by IT. The named admins are a separate list: "the last admin cannot be removed" counts named admins only, and My account / IT's person window show named roles only (`core.named_tool_level`). An IT admin does not ask himself for more quota or take a request back: he sets limits and answers on IT admin > Quotas.
- **Space admins:** already had the top level on every tool of their space (since phase 2); unchanged, now tested in the same files.
- In the database it is one function, `core.can_admin_space(user, space)` = named admin or IT admin, used by every gate (`core.require_space`, `core.tool_level`, `core.is_tool_manager`, `core.require_tool_manager`, the hub and space lists, the file rule through `core.is_tool_manager`).
- Stricter choice for IT on the target: keep IT out of department data (the earlier rule) by removing `or core.is_it(p_uid)` from `core.can_admin_space` and the IT line from `core.tool_level`; nothing else changes. Keep the number of IT admins small either way.


## Owner, 2026-11-27 (Relay: work passed between teams)
- Owner: the company works as a value chain; work must pass from team to team, each team seeing what to do once the previous one handed over, and sending it back if something is missing. Name chosen by the owner: **Relay**. "This won't disturb the existing tools and would work independently."
- **A hub feature owned by IT, not a tool in a space.** A tool belongs to one space and its sharing presets cannot say "only the team holding it may change it". Relay sits beside the spaces, like the IT admin page; Hub > Space > Tool stays three levels, because **a stage is a space** and adds no level and no role.
- **Each level answers only the level that asked it** (the owner's rule for the MTS/MTO escalation): an item goes back only to the team that passed it on, and lands with the very person who did. Nobody jumps the chain. "Product team and/or Factory as required" is a stage marked "if needed", which the team before may skip.
- **The checklist before each hand-over** is the answer to "something is missing": "Pass on" stays grey until every line is ticked; "Something is missing" still exists and is counted per stage.
- **Who acts:** only the person who picked the item up; an admin of the team may take over; IT acts everywhere (it acts as admin of every space) and the history marks it "(IT)". Everyone named on a flow sees its items: the value chain is open to the people on it.
- **Independent:** one database file, `db/09_relay.sql`; it reads spaces and people and writes only its own tables. A space deleted later leaves the stage without a team (shown to IT) rather than being blocked by Relay.
- **Not now:** parallel stages, files on an item, mail. Noted in STATUS.

## Owner, 2026-11-27 (two tiers; the hub as home)
- **Two tiers on one core.** Department tools: any team builds, inside its space, sealed. Process tools: IT builds them as Relay flows, across spaces. Process tools are configured on the one Relay engine, not hand-built one by one. Written in `docs/ROADMAP.md`.
- **Basics first, done well** (owner: "only basics but great basics"). The core idea: one item, visible to its chain, held by one team. Integrations, versions, fields and AI wait; the roadmap lists them.
- **The hub is the person's home**: My work, the chain, shortcuts, spaces, in that order. Relay is no longer a card to open.
- **Shortcuts are per person and live in the database** (what a person enters); no audit line, since they change no right and no data of others. Only a tool he can open; the list filters again at every read.
- **Tools on the chain are set by IT in the flow**, from the tools of the stage's own space. Their names are shown to everyone on the flow; opening one still needs access to the tool. Chosen over hiding the names: the chain is meant to show how the work is done.
- **Reliable and simple** (owner: Daikin relies on both): one way to do each thing; the hub works even when Relay or shortcuts cannot be read; nothing new is loaded from outside.
- **"Demo" removed from the pages** so the site reads as a product. The documents keep saying what the demonstration runs on and what is open: IT must be able to trust them.

## Owner, 2026-11-27 (Relay: need to know; lean methods; open standard)
- **Need to know replaces "the chain is open to everyone on it".** Owner: open view causes confidentiality problems and competition between departments; each team commits to its neighbour (the Factory says 6 weeks, Application tells Sales 7). So: a team sees an item only once it holds it; a hand-over is between its two teams; notes stay in the team; where an item is, a team learns only as far as its neighbour; numbers are a team's own. Given up knowingly: Sales cannot see where a delay sits; only IT (later also a process owner) sees the whole chain.
- **What travels is what is written.** Nothing of an earlier hand-over is copied forward. From the second team on a message is required when passing on. Later, fields per stage will be marked "stays with us" or "handed over".
- **Tools on the chain are shown to their own team only** (this replaces the earlier choice of showing their names to everyone on the flow).
- **Relay follows lean methods the company knows**: pull with a limit per team (kanban), stop-the-line flag (andon), checklist as mistake-proofing (poka-yoke); next: circulated approval (ringi), ideas at the hand-over (kaizen), sharing what was solved (yokoten).
- **Open standard, not a foreign engine in the demo.** Flows will be exportable as BPMN so IT can run them on an open-source engine (Flowable or Operaton, both Apache 2.0) if it wishes. bpmn.io's drawing tool is not used: its licence requires its watermark on screen.
- **Delivery stamp on page assets** so nobody needs Ctrl+F5; run `node tools/stamp.mjs` before each delivery.

## Owner, 2026-11-29 (back to the basics; Relay parked; a tool in two spaces)
- Owner: "planning Relay at this early stage before site approval was overkill. Keep the site basic till IT approval; later we would be able to do much more." Spaces and tiles are enough for now, as any team can already make its own tool live.
- **Relay is taken out of the site, not thrown away.** Its page, database file, tests and book chapter are in the repository's history on the branch `relay-parked`. With it went My work and the chain on the hub, and tools on the chain. This replaces the 2026-11-27 decisions "Relay", "two tiers; the hub as home" (the hub's order) and "need to know".
- **Kept from those deliveries**, because none depends on Relay: My shortcuts, the delivery stamp, the clean-up.
- **The live database is brought back by one file**, `db/upgrade.sql`: it drops Relay's four tables and its functions. The Relay flows and items of the demo are deleted (sample data). Old `relay.*` lines stay in the audit, which is append-only.
- **New: one tile in two spaces with the same data** (owner: "ability to share one department's tile to another department"). Built as a share, not a copy and not a move:
  - The tool stays in its own space. Contract 2 holds: Hub > Space > Tool, one address and one schema derived from the two ids. The second tile is a way in, not a second tool.
  - Contract 3 holds: one access model. A share is one more source of a person's level, read in the same function as all the others (`core.named_tool_level`).
  - **Who shares** (owner: "IT admin and space admin to allow sharing; if I created something in my space I should be allowed to share it with other teams; the space admin is the department manager"): whoever may act as admin of the tool's own space, so its admins and IT. No approval by the other side and none by IT.
  - **The level** is picked per share by that admin: read or contribute. Never higher: changing others' rows and deleting stay with people the owning department names.
  - **Who gets it**: everyone in the other space, its admins and members.
  - **The other side's one right**: its admin can take the tile out of his space. Chosen so that no department is forced to carry a tile it does not want, without making sharing a two-step approval.
  - **A tool's manager cannot share** (he is not the space admin); he sees on the tool's admin page which spaces it is shown in.
  - Rows count in the quota of the tool's own space. At most 20 spaces a tool.
- Not built, on purpose: sharing with part of a space (use access by name), a share that ends by itself, moving a tool to another space.

## Owner, 2026-11-30 (the Build page for basic users; data that comes back; the guide inside the page)
- Owner: "users are non IT and basic users ... give them a clear path of choices and QA when they start with a blank page"; for a page they bring, "no need to give so many comments, just a comment in red banner that html is not compatible with the site; download AI instructions, get HTML modified and upload"; "the apple way, this page is the most important page of the whole site".
- **Two ways in, named as a person thinks:** "Start from nothing" and "I have an HTML page".
- **From nothing: four questions, one per screen.** What it does; does it keep what people enter (if yes, on the same screen: who sees the records, team by default); which files (Excel and CSV can be ticked; Word and PDF are shown as not on the site yet); then the answers in one look, each with Change, and **Download the AI instructions** (copying stays as a second button). The answers go into the instructions: the sharing chosen, the files, the starting page.
- **A refused page: one red line, three steps.** "This page is not compatible with this site yet." Then: download the AI instructions (the full fix request, unchanged in content), give them to the AI, drop the new page right there (checked at once, no Back). The points are kept, folded under "What the site found (n points)". The earlier "Ask the AI to rebuild this page" button is gone: one way forward.
- **Word and PDF are not added now.** The candidate libraries (jsPDF, docx, mammoth, pdf.js) carry `new Function`/`eval` paths or need a worker, both forbidden in the sealed frame. Each must be tried in the frame and checked by IT before it goes on the shelf, as ExcelJS was. Shown as a choice "not on this site yet" so nobody expects it.
- **Data that comes back** (owner: "if I connect anything to database it's not retrievable to user; there is no point in saving something when the user cannot revisit it; it must be like any other app"):
  - The instructions say a tool that keeps data works like any app: the saved records are listed on opening (newest first, count, search), each opens with all its values in the form, Save on an opened record changes it with `update`, a New button, delete with a second button, read-only for those who may not change.
  - A tool that keeps records starts from `kit/starter/tracker.html`, which already does this, instead of the empty page.
  - **The check refuses** a page that declares tables, adds rows and has no `.list`/`.get` (records never shown again) or no `.update` (records cannot be changed). It looks for the calls in all of the version's scripts, loosely on purpose; it helps the person and protects nothing (the database does).
- **The usage guide travels inside the page** (owner: "guide to be included in the html output of the AI"): `<script type="text/plain" id="dame-guide">` in the head, plain text. The checker reads it; at the upload it is saved as the tool's guide when none was written, otherwise "Use the page's guide" offers it. Behind the (i) a guide is now always followed by what the site knows for certain: what is saved and who sees it, what this reader may do.

## Owner, 2026-11-30 (the saved records for admins, and their export)
- Owner: "allow admins to access all database data that is saved and export as csv as that would be needed anyways"; the Data window "can look like MS Lists". This replaces the rule of 2026-11-27 that the Data page never shows a saved row.
- **Who** (owner's choice): the tool's managers and the admins of its space (and IT, which acts as admin of every space). They could already read every team and reference record through the tool; the Data part adds one list and the export, not a new right.
- **Look and export only** (owner's choice). Records are changed and deleted in the tool, where its form and checks apply.
- **Private tables** (owner: "can it be a setting when making the tool? some tools would be common and a report export would be good, say a planner"): yes, a setting of the table, chosen when the tool is made. Fourth answer to "Who sees the saved records?": *each person his own, and the managers for reports*. In the tool each person still sees only his own records; on the Data part the managers see and export all; the tool must say so to people, and the text behind the information button says so.
- **The promise is not broken afterwards.** A private table made without the setting stays closed to everyone but the owner of each record, also to IT. The setting can be switched on later only while the table holds no record; switched off at any time. Refused in the database, not only on the page.
- **A look is a deliberate act.** Nothing is fetched until "Show the saved records" is pressed. The first page of a look (`data.viewed`) and each export (`data.exported`) are written to the audit with the table and the number of records.
- **Export**: CSV with the names on screen, who added and last changed each record and when; a cell that a spreadsheet would run as a formula is written as text.
- Not built now, noted: the column-head menu of Microsoft Lists (name, order, required, hide in the head of each column, instead of the Fields box); a filter per column; changing records in the grid (decided against).

## Owner, 2026-11-30 (health at a glance)
- Owner (2026-11-27): a Health view per space and for IT, "to see site health at a glance", put before phase 5; 2026-11-30: "yes make it live".
- **Two views, one way of drawing.** IT admin page, first part: the whole site. Each space's admin page: that space. Same verdict line, same kinds of line, so nobody learns two screens.
- **One verdict on top**: "All is well", "n things need a look", or "Something stops people from working". Three levels only: people are stopped / act soon / good to know.
- **Every line says what is so and what to do, and has a way there.** No codes, no percentages without a sentence.
- **What counts as "stops people"**: a space that has used all its records; a security check that finds anything. "Act soon": people waiting for approval, a quota request waiting, a space at 80% of its records, a space without a named admin. "Good to know": a tool not built after 7 days, a version uploaded and not live after 7 days, a tool uploaded before the site recorded what a page uses, retired fields kept, a live tool nobody saved in for 30 days, a switched-off space or tool, expired temporary passwords, a single IT admin.
- **Numbers from the database, words from the page.** `dame_health_site` (IT only) and `dame_health_space` (admins of that space, and IT) give counts and states; no saved record, no email. They read only and write nothing, also not to the audit.
- **Not in health, on purpose:** uptime, response times and errors of the servers (the demo has no server of its own; on IT's platform its monitoring does that); how often a tool is opened (not recorded: it would be a log of what each person does); script errors of tools (shown to the tool's manager at the moment, not stored).
- With this delivery two refusals of the database were reworded ("field" for "column"; "a table comes from the tool's page" for "tables are made under Data"), and the line about roll backs and field settings was added under Versions (open points of `docs/JOURNEY.md`).

## Owner, 2026-11-30 (a share for picked people; keepers)
- Owner: wants "Spaces" under the people on a tool's Access page; the tool admin, the space admin and IT give the tool to other spaces; "the tool admin decides who would be tool admin in that space and then he can use it like his tool to give access to users in his space". Clarified by the owner: "he can give access to others and can set their permission level but can never change the tool itself".
- **The person in the other space is a keeper, not a manager.** A manager uploads pages, changes fields and exports all records; two departments with that on one tool breaks it and opens one department's private records to another. A keeper does one thing: hand the tool out in his own space.
- **Three limits on a keeper, all in the database:** only people of his own space; never above the level the tool's side set (read or contribute; edit and approve stay with the owning department); no call that touches the tool itself. The ceiling is checked when he picks and again on every request.
- **A share has one of two kinds:** everyone in the other space (as before, and every existing share stays so), or picked people only. Keepers and picks exist only for the second kind; opening a share to everyone clears them, so nothing hidden comes back later.
- **The other space's admins are keepers without being named** (owner: yes). The share keeps working when a named keeper leaves. Named keepers are optional, at most 10, named by the tool's side only.
- **A tool's manager may share** (reverses 2026-11-29 "a tool's manager cannot share"). He can already give the tool to any person by name; a share is audited in both spaces and counted in Health.
- **The tool's side can take a picked person out** and sees keepers and picks; it does not get the member list of the other space. A keeper gets the names and emails of the active members of his own space, to pick from.
- **One window, "Who has it"**, for the keeper under the tile, for the other space's admin on his admin page, and for the tool's side ("See who was picked"): nobody learns two screens.
- Not built, on purpose: the other space's admin naming keepers himself; a keeper for a share that is for everyone; levels above contribute through a share; a pick that ends by itself.

## Owner, 2026-12-01 (one database; one tool cannot slow the rest)
- Owner: asked whether all data in one database is right, or a master database for sign-in and one database per space; "i want the most optimised approach for speed, reliability and security; if these are not compromised by a single database, no adjustments".
- **One database, a schema per tool, a login per space when the SQL console comes.** Faster: the right check and the change are one call, with no hop to a second server. More reliable: a change and its audit line are saved together or not at all, and one backup and one restore always agree on who may see what. Safer: one place to watch, one security check. Separation already holds by schema, row rules and the functions.
- **A space gets its own database only for a written reason** (a law that keeps a country's data apart, a department's confidentiality rule). Tools would not notice. If it is ever done: the master keeps sign-in, people, rights and audit; only a gateway talks to both; no link from one database to another.
- Owner's concern with one database: "one heavy tool slows everyone". What was already there: no SQL from tools, 300 requests in 10 seconds per open tool, 1,000 records a call, the record quota, exports read in pages one after the other, on/off for a tool. **Added: at most 6 database calls of one open tool under way at a time** (`pages/tool.js`). Measured: without it the hostile tool kept 204 calls open at once; with it, 6.
- **Kept, not changed:** 1,000 records a call (lowering it would cut what live tools already get back; kit v1 only gets additions); 8 seconds a call (Supabase's own limit for signed-in calls; a database change for 3 seconds less was not worth it). How to see it is set: RUNBOOK.
- **Not done, noted:** each saved record written to the audit. Each record already carries who made it and who changed it last and when, set by the database; an audit line per save would double the writes. On IT's go only.
- **A repo as the source of a tool** (owner's question): possible later as a third way to bring a tool (public repo or zip, through the same upload, check and preview steps, never a token, never code of its own on a server). Not decided, not built.

## Owner, 2026-12-01 (the guard: the site checks every page itself, and watches live tools)
- Owner: "can site actively check for these security things before accepting html and making it live, or even if it goes live and site detects something unusual and site actively blocks the tool"; then "yes make it in one phase; built best ideas now and let IT master it, but we must ensure things and guidelines are in place". This lifts the feature freeze of STATUS for this one phase.
- **The guard is the alarm; the sealed frame stays the wall.** A check reads the code's text and can be fooled by code that is written to hide; the frame does not care what the code says. Nothing in the guard is a reason to loosen the frame, its policy or the shell's checks. The site book and SECURITY say so in these words, so that no reviewer reads the guard as the reason the site is safe.
- **The database checks every page itself, from the page's own text** (`dame_version_scan`, `db/10_guard.sql`). It first proves that the text is the stored file: same SHA-256, same size as recorded at upload. Since the shell runs a page only when its fingerprint matches too, what was checked is what runs. A check that runs only in the uploader's browser could be skipped by calling the API; this one cannot. No Edge Function and no secret were needed for it.
- **Three answers:** pass; **refuse** (a call to a server, a worker, browser storage, a frame, a password field, reaching the page around the tool, loading anything from outside), the version is never closed and never goes live; **hold** (ways of hiding what code does: `eval`, `new Function`, text timers, character-code lists, long escape codes, long encoded blocks, scripts made while running, invisible direction characters), the version becomes the preview and waits for IT.
- **IT lets a held version through, never a refused one, and never his own upload**: another IT admin does, with a sentence on what he looked at (the same "nobody grants his own request" rule as the quotas). The demo therefore wants a second IT admin.
- **No version goes live unless every page passed today's rules** (or was let through). A version checked with an older rule list, or uploaded before the guard, is checked again from its stored pages first; the page does it by itself before Make live, Roll back and Undo, and IT has "Check them now" under Health for every live page at once. A live page that breaks a rule added later stays live and is shown on Health; IT decides whether to pause it.
- **One rule list in two places, proven equal.** `core.guard_rules()` decides; the same list in `kit/v1/pack.js` only tells the person at once. `tests/guard-rules.mjs` fails when they differ in one character or answer differently on 77 snippets and pages. A rule changes in both places and raises `core.guard_rules_version()`.
- **The watch counts inside the data service**, where a tool cannot reach: more than 300 changes of one person in one tool in a minute are refused ("too fast"); more than 100 deletions, or overwrites of other people's records, in 10 minutes **pause the tool for everyone**. The change that crosses the line still goes through (refusing it would undo the pause too); every later one is refused. Adding is not counted: the quota counts it. IT sets both numbers under Settings.
- **Paused** means nobody opens the live tool or reaches its live data, its managers and IT included; the preview still works, a manager may roll back. **Only IT starts it again**, with a sentence. IT can also pause by hand, with a reason people read.
- **Deleted records are kept 30 days** (`core.removed_rows`) and a manager puts back what one person deleted, with one press. Nobody reads their values there. Overwritten values are not kept: undoing a change is IT's backup.
- **The watch on the screen** (`pages/tool.js`): in one minute, 100 requests slowed down for speed, 20 requests the site does not know, or 60 refusals of the database, and the line is cut on that screen; the person reads why; the audit gets one line (`dame_tool_signal`, at most 10 a person, tool and hour). **A report pauses nothing**: anybody with the tool can send one, so it can only ever be a note. Only what the database itself counts pauses.
- **Not built, on purpose:** reports of the page's own policy (a browser sends them only to a server that sends the policy as a header; GitHub Pages cannot; on IT's servers it is one header and one address, IT-GUIDE); a second person approving every Make live (later, STATUS); an AI reading the code (the site calls no AI); keeping every old value of a changed record.

## Owner, 2026-12-04 (download the code)
- Owner: asked whether admins could see a tool's code as on GitHub, change it and make it live, with version history and a zip download; then "lets just allow download ... they can do the editing in system and update once done as per the existing process". Lifts the feature freeze of STATUS for this one item.
- **Download only. No viewer and no editor on the site.** Changing the code happens on the person's computer; bringing it back is the existing upload with its check, preview and Make live. Nothing new can go live by a way around the guard.
- **No code viewer**, on purpose: it would show untrusted code on the admin page, where the person's session is; one careless line (markup instead of text, colouring) and a hostile page runs there. The zip is opened on the person's own computer instead.
- **The zip holds the stored pages, not a separate copy of what was uploaded.** A tool of one page (the normal case) is stored as that page with the kit lines in place; a tool of several files is one page per page, its styles, scripts and pictures written in. Either uploads again unchanged (tested). Keeping a second copy would have meant a database change (the store takes pages only), a second file per version, and one more upgrade on top of the one still waiting, for little gain.
- **Not audited.** Whoever may press the button may already read the same files from the store directly; a line written because the page chose to write it proves nothing, and the code holds no saved data. The audit keeps what the database itself sees: upload, make live, roll back.
- **Every version can be downloaded**, not only the live one, because the person may want to start from the version before the last change.

