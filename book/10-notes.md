# Notes and changes

The running log of the site. Newest first. Every change to the site adds a line here and updates the chapter it touches.

## 2026-12-04 (download the code)
- **Download the code** of any version of a tool, as a zip of its pages, for whoever looks after the tool. It is changed on the person's own computer and comes back through the normal upload: check, preview, Make live. No viewer or editor on the site, no database change. The upload's note is now "What changed". Chapter touched: Uploads and versions.

## 2026-12-01 (the guard)
- **The database checks every page itself** before it can go live, from the page's own text proven to be the stored file: 18 rules; a page that calls out, stores in the browser or reaches for the site is refused and never goes live; a page that hides what its code does waits for an IT admin to read it (never the one who uploaded it). Nothing goes live that did not pass today's rules; older versions are checked again first, by the page itself, and IT has "Check them now".
- **The database watches live tools**: too many changes a minute are refused; bulk deletions or overwrites of other people's records pause the tool for everyone until IT starts it again; deleted records are kept 30 days and put back with one press.
- **The screen watches too**: a tool that asks for what the site does not allow, again and again, is stopped on that screen, with one line in the audit. A report pauses nothing.
- New chapter "The guard"; chapters touched: Security, The sealed frame, Uploads and versions, Threats, Questions.

## 2026-12-01 (the book brought up to date; the database, every question)
- **New chapter "The database: every question"** (What a reviewer asks): what is in the database; one database or one per department, compared; how a master and space databases would talk if a space is ever split off; why one department cannot read another; why a page cannot scan the database; the one way a tool could copy private records; load; tables without SQL; who sees what; the audit; quotas; injection; who changes the database; backups; the move to IT's servers (nine Supabase places, three settings IT makes itself, proven on plain PostgreSQL); growth to 5,000 people; where each answer is tested.
- **New chapter "How the site is built and changed"**: who decides, the rules of work, what the repository holds, how a change to the pages and to the database is delivered, the checks, where things are written down.
- **Brought up to date across the book**: 91 functions (was 71, 72 and 76 in places), 1,874 database cases, 37 attacks of the hostile tool, 149 checks in the rehearsal, eleven browser tests; upgrade files named `upgrade-N-subject.sql`; nine Supabase places; Health and the saved-records export are built (some chapters still called them next or missing); the second save refused (R6) and retire instead of delete (R3) in "Where data lives" and "The decisions"; the three settings IT makes itself in "Open gaps and hand-over", "Running it" and "Demo and target".

## 2026-12-01 (one database; one tool cannot slow the rest)
- **One database stays**, also as the default on IT's platform: faster, more reliable and safer than a database per space; a space gets its own only for a written reason. Chapter touched: The database.
- **At most 6 database calls of one open tool are under way at a time**; the rest wait. Before, one tool could keep a few hundred open and fill the database's connections for everyone (measured: 204). Chapters touched: The sealed frame, Threats, Architecture, Data handling, Gaps.
- **The hostile tool tries more**: another space and tool named five ways, sixteen table names, a flood that really reaches the database (before, its table name was refused before the database). And a tool that copies its user's private records into a shared table gets only his own, each copy marked as his.

## 2026-12-01 (fewer parts; the room as one bar; the F-91W review complete)
- **Fewer parts on the admin pages** (F-91W review, item 4). IT admin: Health, People (waiting people first, new user, accounts), Spaces (each tile holds its admins and its room), Settings (AI button, domains, the default room). Space admin: Tools, People (members and admins), Health. Tool admin: Build (with the usage guide folded at its end), Data, Access (people, managers, spaces). **History** (the audit) is one button above the parts on every admin page and opens the same window; it is read only when opened, so a page no longer fetches it after every change.
- **The room of a space is one bar inside Health** (item 2): records used of records allowed, red from four fifths, IT's last answer under it, and **Ask IT for more** as a window. "Where the rows are" is gone: Health's table of tools already says it. The screens say records, lists and fields, not rows, tables and columns. IT sets a space's room in its window under Spaces, the default under Settings.
- **The site book is off the hub**: a button on the IT admin page; the book leads back there.
- **A member with one space lands on its tools** after the sign-in (not an admin of it, not IT); "Back to the hub" opens the hub, which does not send him away again.
- Measured by `tests/browser/f91w.mjs` at desktop and 390 px: the number of parts, fewer than 20 things to press per part, no database word on an admin screen. Chapters touched: On every page, Tables, fields and records, Building, Questions, Operations, Where we are.
- Walked again as a user (`docs/JOURNEY.md`): the Build path speaks of lists and fields ("What this tool keeps"), not database tables and columns; "Place 2 of 5" in the field window; no usage guide fold before the first upload.
- Also: a page with inline handlers (onclick="...") made the browser report a policy line while the site only read the page (newer Chrome); the reader renames them for the reading and names them back in the packed page. Nothing changes for tools.

## 2026-11-30 (Build: only what is needed)
- **The Build page shows only what is needed** (F-91W review, item 5). No versions list for a new tool; one line for one version; from the second, **Undo last change** and the list folded under All versions. A refused page: the red line, Download the AI instructions and the drop zone. The paste box is gone (owner: "Go"); an AI's answer saved as a text file is read like pasted code, and the AI is asked for a file to download. Chapters touched: Releases, Building.

## 2026-11-30 (Data: the words people see)
- **The Data tab without database words** (F-91W review, item 1). Each column is headed by its name on screen; pressing it opens a small window: name, help line, must be filled in, hidden, its place, and delete for good only for a field the page no longer uses, after its name is typed. Ids, kinds, letters, preview counts, the site's own columns and renaming in the database are off the screen. Chapters touched: Tables, fields and records; Building.

## 2026-11-30 (Add a tool: the name only)
- **Add a tool asks for the name only** (F-91W review, item 3). Owner: everyone in the space gets a new tool by default ("A. The whole space"). The id is made from the name (a taken or used one gets -2, -3 ...), the tile shows the first letter in a colour picked from the name, and the tool is open to the space at "contribute". The window had 111 controls; now 3. Look and access are changed later, on the tile and under Access. The tile's window no longer shows the id.

## 2026-11-30 (clean-up)
- **Repo clean-up: latest code only.** The live database said `yes` to `db/check.sql` for the version before the keepers delivery, so upgrade files 1 to 7 were removed; `db/upgrade-8-keepers.sql` followed once it had run (the owner, 17:37). The database files are numbered `01` to `10` (health 08, quotas 09, rights 10); Relay stays parked on its branch (owner); `docs/STATUS.md` says only where things stand and the plan. Nothing on screen changed except one sentence on Health when the database is older than the site.

## 2026-11-30 (sharing with picked people)
- **A share for picked people, with keepers.** Owner: the tool's admin should decide who in the other space hands the tool out there, "but can never change the tool itself". A share is now for everyone in the other space or for picked people only. With the second, that space's admins (and up to 10 keepers named by the tool's side) press "Who has it" and give the tool to their own people, up to the level of the share. A tool's manager may share. Chapters touched: Structure, Access, Who can give what to whom, Status. Database: `db/upgrade-8-keepers.sql`.

## 2026-11-29
- **Back to the basics: Relay is parked, a tool can be shared.** Owner: planning Relay before the site is approved was too much; keep the site basic until IT approves, more comes later. Spaces and tiles are enough for now, as any team can already make its own tool live. Taken out: the Relay page, My work and the chain on the hub, tools on the chain. Kept whole on the branch `relay-parked`. New instead: **one tile in two spaces with the same data**. The admin of the tool's space (or IT) shares it with another space at "read" or "contribute"; the other space's admin can only take the tile out. See "How the site is organised" and "Who can give what to whom".

## 2026-11-27
- **Relay: need to know, pull, the flag.** Owner: everyone seeing everything causes confidentiality problems and competition between departments; each team commits to its neighbour. Now a team sees only the items it holds or has held, and of each only its own hand-overs; other teams' numbers, notes, checklists and tools are not given; IT sees all, audited. A stage can have a limit of items at once (a full team takes no more), and the person holding an item can raise "I am blocked". Relay is to follow lean methods the company knows (kanban, andon, poka-yoke; next ringi, kaizen, yokoten) and export flows as BPMN for an open-source engine. Pages carry a delivery stamp, so no Ctrl+F5. `db/upgrade.sql` for the live project.
- **The hub as home.** Owner: a hub like a home page, simple and reliable, for thousands of daily users. The hub now opens on My work, then the chain (each team with what it holds), then My shortcuts (tools pinned from their space), then Spaces. A Relay stage can name the tools of its team that help do the step. The Demo tag is gone from the pages. `docs/ROADMAP.md` holds the idea in one sentence, the two tiers (department tools, process flows), the check against bought platforms, and what comes next. `db/upgrade.sql` for the live project.
- **Relay: work passed between teams.** Owner: the company works as a value chain, and the site should carry work from team to team. A flow is a chain of spaces with a checklist before each hand-over; each level answers only the level that asked it; something missing goes back to the very person who passed it on. A hub card shows what waits; the Flows tab draws each flow like the value chain picture, with where items wait and how often a stage sent one back. IT sets up flows, with four Daikin-style examples. Relay changes no space, tool or table. New chapter: Relay. `db/upgrade-relay.sql` for the live project.
- **IT admin reaches every space and tool by default.** Owner: an IT manager without access to all spaces looked like an error. Earlier the rule was the opposite on purpose (IT had to name itself admin, which left an audit line). Now IT acts as admin of every space and has the top level on every tool; opening a tool it is not named in writes `it.tool_opened`; private rows stay with their owner; named admins are still the ones counted. Space admins already had every tool of their space. `db/upgrade.sql` for the live project.
- **The Data page as a sheet.** Owner: regular users could not picture a table. Each table is now drawn like a spreadsheet: column letters, name and kind of each column, two made-up rows in grey; saved rows are never shown. "+ Column" adds a column; the x on a column removes it after its name is typed (new function, tool managers only, never a standard column; `db/upgrade.sql` for the live project). After a change the site writes the request for the AI.
- Presenting: a press on the slide goes forward, a press on its left third goes back, also with the laser or spotlight on. Five steps in a row stay on one line.
- **The book in pictures.** Owner: the people who decide have little time; the book read badly and presented badly. New first chapter "DAME in five minutes": the whole case on eleven slides, almost all pictures, with its own button. Seven kinds of picture (numbers, cards, chain, tree, walls, steps with who acts, compare) are drawn by the site from a few lines of text; they are in the key chapters too.
- **Presenting:** topic nodes on the left (hover shows the chapter, a press jumps to it), marks under the slide for the slides of the open chapter, a laser pointer, a spotlight and a pen, a progress line, and a red Close. Code and tables on a dark title slide are readable now.
- **The site book is shown to IT admins only**: the hub shows its card to them, and the book page opens for them only. It stays a set of files in the repository. Reason (owner): the whole site is built on the assumption that IT moves it to its own servers, inside the company's domains, where the web server decides who reaches a file. For one morning the text was moved into the database to lock it in the demo too; that was withdrawn, and the rule written down: the database is for what people enter and what must be checked per person; what the site is made of stays a file.
- **The book was reread against the repository** and now has four parts. New part "What a reviewer asks": threats one by one; who can give what to whom; where data lives and what happens to it; running it. Numbers corrected, and again after quotas (71 functions, 1,193 database cases, eleven SQL files).
- **Limits written down for the first time:** a manager decides his tool's code, so "private" does not hold against him; a manager may share his tool outside his department; removing a member leaves named access; a delete is final; nothing has a retention period; a push to the repository is live without review; the request limit sits in the shell.
- The fix request is now one complete text: the points, how to rebuild, every rule, the database rules, the page. Reason: people bring stand-alone pages made by an AI that never saw the site; the short request ("follow the starter kit") could not work there.
- A design of its own now stops the upload (colours, pop-up boxes, a changed theme, over 3000 characters of styles), and so does data kept outside the tables (browser storage, cookies, a call to a server). Before, some of these were only noted. Plain HTML without styles still passes and gets the site's look.
- The format name of SVG (a w3.org address inside the code) is no longer reported as an outside address.
- Tool page: "Tool admin" moved to the right end of the strip; the way back (Hub / space / tool) stays on the left.
- Space admin follows the same rule as IT admin: "Add a tool", tiles, and a window per tool. A new tool opens its window at once with "Build and access" in front.
- Icons are picked from 90 pictures kept in the site (Lucide, ISC); the database still keeps one short text (`i-fan`), so nothing changed there.
- Back buttons go to the page the person came from. A tool's manager is never pointed to the space admin page. The tab keeps a trail of page addresses for this, nothing else.
- IT admin, Spaces: the page was one long list with every field of every space open at once. Now: "Add a space" on top, a tile per space, and everything that changes or deletes a space inside the window its tile opens. Rule kept for later pages: a list shows, a window changes.

## 2026-11-26
- **Site book, part for IT**: thirteen chapters with how each thing is done, why, what was considered and left out, and its limits; a register of decisions; the questions IT will ask; every open gap.
- **Site book** added: this book, to read or to present.
- **New user** as in the earlier hub: username and temporary password, own password at the first sign-in.
- **Review window** for a page's database tables: see the columns read from the page, add more, then create. It opens after every check.
- An empty form field is saved as "no value" instead of being refused.
- **Colour and icon of a space** can be changed after it is made.
- **Information button** on every page; **usage guide** per tool; a tool that is not live explains how to build it.
- **Add by work email**: an address approved in advance is in at once.
- The **look** of the earlier hub: palette, mark, movement, day and night.
- The builder became a **guide**: three ways, one step at a time; the database question in plain words.
- Pages load about **twice as fast**.
- **Hardening** after playing seven departments: email domains, sign-ins in the audit, file saves through the site, a request limit.
- Phases 0 to 4 built: skeleton, sign-in, spaces and tools, sealed frame and versions, tables and data.

## Decisions worth remembering
- Uploaded code is never trusted. The frame and the database are the wall; the upload check is help.
- Tile admins never paste SQL and never touch the repository.
- IT admin acts as admin of every space (2026-11-27; before, it had to name itself); opening a tool it is not named in is audited.
- The look follows the earlier DAME hub; no code or data was taken from it.
- Accounts made by IT with a temporary password are a demo stand-in, by the owner's decision; company sign-in replaces them.
- Charts will be a building block of the kit, not a second library.

- The finish (2026-11-26): the whole site was walked through on a phone and a desktop, day and night. One-line bar with an account button, a strip of parts on long admin pages, finger-sized targets, notch-safe, plain dates. No SQL, no change for tools.

- Admin pages as tabs (2026-11-26): one part on screen at a time on IT admin, space admin and tool admin; a tool's managers and delete field folded under one button. Only the showing changed, no right and no SQL.

- Accounts (2026-11-27): My account for every person (details, password, access, sign-ins); on the IT page a person is one line and a window, where IT corrects the account and resets a password with a temporary one. A temporary password counts 7 days and is asked again before anything opens. SQL file 010.

- Builder (2026-11-27): "Create tool" now leads straight to the tool's own admin page, where it is built; the settings window opens from the tile of a tool that exists. "Use a ready-made page" is removed: two ways remain. No SQL.

- Quotas (2026-11-27): each space may use 10,000 rows, 10 tables a tool and 60 columns a table until IT says otherwise. IT admin has a Quotas tab in the look of Spaces: "Change the default" on top, one tile per space, changes and answers only in the space's window. A space admin sees what is used under Quota and asks IT for more. Owner: "this is very important"; rows are limited because rows are what fills a database. SQL: file 011.

- Tools per space (2026-11-27): a fourth quota, 10 tools a space by default, set and asked for in the same Quotas windows. Reason: tables are limited per tool, so without it a space had no ceiling. A space that already has more keeps its tools. SQL: file 012.

- The database for IT (2026-11-27): the whole database in one clean set of files, `db/` (nine files by subject, `install.sql`, and `check.sql`, which says whether a database is the final version). Every function once in its final version, the columns added later folded into their tables. Proved identical to the twelve step files that had built the demo, which were then removed (owner: "dont keep db twice, lets streamline for single files"); they stay in the repository's history. The SQL tests are named by subject. The pages lost the "not switched on yet" branches for a half-built database. All 1,253 SQL cases and every browser test pass. The ten places that use Supabase's sign-in or file store are marked `SUPABASE:`.

- Clean-up (2026-11-27): one set of shared parts in `kit/v1/shell.js` (the window, the tile, the text field, the fact line, the id from a name) that every page builds from; the Data part of the tool admin page in its own file; the database address written only in `config.js`. Owner: "keep modular and clean implementation". Nothing on screen changed; no SQL; every test passes as before.

- The Build page (2026-11-30): owner: "the users are non IT and basic users ... this page is the most important page of the whole site". Two ways in (Start from nothing, I have an HTML page); four short questions for a blank page; one red line instead of a list of points when a page does not fit; the AI instructions as one downloaded file; the AI's new page dropped right under the refusal. Owner: "if I connect anything to database it's not retrievable to user": a tool that keeps data must list, open and change its records, and the check refuses one that does not. Owner: "guide to be included in the html output of the AI": the guide travels inside the page.

- Data for looking (2026-11-30, review step R1): owner's screenshot showed "New table" on a tool that saves nothing. The forms are gone; a tool without tables says "This tool keeps nothing"; columns are marked Used / Not used by the live page; only the unused can be removed.

- Field settings on the site (2026-11-30, review step R2): the owner's review asked that a label, a hidden field or a required field must not need a new HTML. The site holds them; tools read them with `Dame.fields`; the database enforces required.

- Retire instead of delete (2026-11-30, review step R3): the review's worst flaw was that removing a column on an admin screen stopped a live tool. Now the database refuses to retire what the live version uses, retired data is kept and comes back, and a roll back restores what its version needs.

- Short AI instructions (2026-11-30): an AI refused the long request as "reproducing a large document". The texts were cut to less than half, lead with whose work the page is, and ask for a new file with the old page as reference. Tests keep them short.

- Rename a field (2026-11-30, review step R4): the real name changes, the values stay, and the old name keeps answering, so a rename never needs a new page at once.

- "Improve this tool" (2026-11-30, review step R5): the review asked that a change starts from the business need, not from a database screen, and that the site, not the person, works out what must change. Three answers; only one of them needs the AI.

- Two people on one record (2026-11-30, review step R6): the last save used to win silently. Now the second save is refused until its author has seen the first; enforced by the site's page and the database, not by each tool.

- The journey of a normal user (2026-11-30, review step R7): walked in a browser and written up in `docs/JOURNEY.md`. The dead ends found were all words, not functions: a field in use with no explanation, a kind that cannot change with no explanation, a headline that said "fits" above a warning.

- The saved records for admins (2026-11-30): the owner asked for admins to see and export what is saved ("that would be needed anyways") and for private tables to be a choice when the tool is made. Built as look and export, audited; a private table stays closed unless made open to managers before anyone saved.

- Health at a glance (2026-11-30): the owner wanted to see the site's health as in the earlier hub. One verdict, the numbers, and lines in words with a way to the place; for IT the whole site, for a space admin his space. Counts and states only.

## Ideas noted, not decided
- Tell the people of a space when a new tool goes live.
- Show the table list in the review window in even plainer words.
- A button in each tool to report a problem to its manager.
