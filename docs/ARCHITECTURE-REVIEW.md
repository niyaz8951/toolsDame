# Architecture review, 2026-11-30

Asked by the owner: a review of architecture, usability, maintainability and IT readiness before any further building, with the instruction to challenge assumptions rather than add features. Read against the repo as of commit `57d61ad`. Nothing on the site is changed by this document. Part 6 is the build list that waits for the owner's go.

Decided by the owner before this was written:
- Tables and columns change **only through "Improve my tool"**; the Data tab becomes view-only.
- Small changes (label, hide, required, order) are **settings on the site**, read by tools when they open; no new HTML.
- **Rename** a column is built; changing a column's type is not (add new, retire old).
- Review first, then build.

## 1. Where the request's assumptions do not match the site

| Assumption in the request | What the site does | Verdict |
|---|---|---|
| A tool is a stand-alone HTML that connects to a database after deployment | An uploaded page never connects to anything. It runs in a sealed frame with no network and no token. It asks the shell (`postMessage`), the shell calls `dame_rows_*` with the user's session, the database checks level and sharing | The backend, API, sign-in and roles the request asks for exist (contracts 1, 3, 5). No change |
| Database configuration sits inside the HTML | The page only **declares** the tables it needs (`dame-tables`). No address, key or SQL is in it, and a test proves the AI instructions hold none | No change |
| The user maps tables and fields to controls | There is no mapping step, and there should not be one: mapping is the complexity the request itself warns about. The page names its table; the site checks it exists | Keep it that way. Add a "used by the page" mark instead (part 4) |
| The AI generates migration scripts and rollback plans | Rejected. An AI never writes SQL for this site. The site works the change out itself by comparing the page's declared tables with the tables that exist, and applies it through the fixed `dame_table_*` functions | The "migration plan" is the site's own change plan (part 4) |
| Workflows and notifications as targets of a field | A tool cannot send mail or run in the background. Parked with Relay until after IT's approval | Out of scope, said plainly in "Improve my tool" |

## 2. Real flaws found

Ranked. "Outage" means ordinary users of a live tool are stopped.

| # | Flaw | Why it matters | Kind |
|---|---|---|---|
| F1 | **Removing a column or deleting a table acts on the live table at once**, while the live page still sends it. Every save is then refused until a new page is uploaded | Outage caused by an admin screen. The worst flaw found | Database lifecycle |
| F2 | **The Data tab offers "New table" and "+ Column" on every tool**, also one that saves nothing (the Converter) | Dead tables and columns that no page uses; confusion; exactly the governance gap the request names | Governance, usability |
| F3 | **A column the page stops using stays forever, unseen.** Nothing shows which columns the live page uses | Dead data nobody owns | Governance |
| F4 | **Every small change needs the AI**: a label, a hidden field, a required field, the order | The platform is rejected by users as too heavy to maintain | Maintainability |
| F5 | **Rolling back a version does not know about columns.** An old version may use a column that was removed since | Roll back, the promise of contract 6, can produce a broken tool | Releases |
| F6 | **Deletes are final**: row, column, table, tool, space. No bin, no export, no backup owned by the site | Not acceptable to a compliance reader for real data | Recovery |
| F7 | **No "required" at all.** A page may check it; the database does not | A mandatory field is only as good as the AI's page | Data quality |
| F8 | **Two people saving the same row: the last one wins silently** | Lost work in team tables | Data quality |
| F9 | **One person builds, checks and makes live.** No second pair of eyes | Change management; already ranked in `IT-REVIEW.md` | Governance |
| F10 | The "works like any app" check (2026-11-30) looks for calls in the code. It helps; it can be fooled | It must be described to IT as advice, never as a control | Honesty of the documents |
| F11 | Wording: "rows", "tables", "sharing", "preview copy" on the Data tab; a seven-line paragraph before anything can be done | Support tickets | Usability |

Not flaws, but IT will ask: the demo runs on Supabase's free tier (no backup worth relying on), GitHub Pages is public for the platform's own pages, MFA is not on. All three are listed in `DEMO-STACK.md` and close on IT's own servers.

## 3. The boundary: what needs a new page and what does not

| Change | Where it is made | New HTML? | New upload? |
|---|---|---|---|
| Label of a field, help line, hide a field, required or optional, order of fields, the choices of a list | **Fields** on the tool's admin page (site settings) | No | No |
| Who has which level, who sees the tool, sharing with a space | Access, as today | No | No |
| The usage guide | Guide, as today | No | No |
| A new field (new information to store) | **Improve my tool** | Only if the page does not draw its form from the site (see 4.2) | Only then |
| Rename a column | **Improve my tool** > rename; values are kept | No for pages that draw from the site; otherwise yes | As left |
| Retire a field | **Improve my tool**; takes effect at Make live (4.4) | Same rule | Same rule |
| A new screen, calculation, report, a second table, another way of working | **Improve my tool** | Yes | Yes |

The rule in one line: **what a field is called and whether it shows is a setting; what the tool does is a page.**

## 4. Proposed architecture

Nothing below breaks a bedrock contract. Kit v1 only gets additions; tools built until now keep working unchanged.

### 4.1 One source of truth for fields: the site
`core.tool_tables` already lists every column and its kind. Add per column: label, help line, hidden, required, position. Changed only by a tool's manager, through one new function, audited.

### 4.2 Tools draw their fields from the site
New in the kit: `await Dame.fields('bids')` gives the columns as the site holds them (name, kind, label, help, hidden, required, choices, position). The AI instructions require every data tool to build its form, its list and its export from `Dame.fields`, as `kit/starter/tracker.html` already does from its own list. Then:
- a label, hide, required or order change shows the next time the tool opens;
- **a new plain field appears in the form and the list by itself, with no new page**;
- a page that hard-codes its fields still works; the admin page marks it "this page does not follow field settings" and offers the AI instructions that convert it. The check notes it; it does not refuse.

### 4.3 The database enforces what it can
- **Required** is enforced by the data service on add and update, for the level that saves. It is never `NOT NULL` in the table, so old rows stay valid.
- A column that is hidden is still stored and still readable by managers.
- A save carries the `updated_at` it read; if the row changed since, the save is refused with "someone changed this record, open it again" (F8).

### 4.4 Schema changes travel with a version, never ahead of it
- **Adding** is safe at any time (nothing uses the column yet). It still happens only inside the build flow, after the change plan is shown.
- **Retiring** a column or table is recorded as *wanted* and takes effect when a version that no longer needs it is made live. Until then the live page keeps working (F1).
- **Retired is not deleted.** The column is hidden from tools and its values are kept for 30 days (a site setting). In that time a roll back brings it back. After it, IT or the space admin purges it by typing its name; the audit keeps kind and count (F5, F6).
- **Rename** changes the name in the table and in `core.tool_tables` in one step; values stay. Pages that draw from the site follow; a page that names the old column gets the old name answered for one version (an alias), and the admin is told to update the page.
- Every version records the tables and columns it was checked against. **Roll back** compares: if the old version needs a retired column still within its 30 days, it is brought back; if it was purged, the roll back is refused in words.

### 4.5 "Improve my tool" replaces the Data tab's forms
One button on a built tool. One question per screen, in business words:
1. What do you want to change? (new information to store / change how something works or looks / stop keeping something / rename something)
2. For new information: what is it, in one line? Is it text, a number, a date, yes or no, one of a list, a person?
3. Must it be filled in, or may it stay empty?
4. Should it show in the form, in the list, in the search, in the download?
5. Old records have no value for it. Leave them empty, or fill them all with one value?
6. Anything it must **not** hold (names of customers, prices)? A reminder that the site is the record, with who sees it.

Then the site decides, not the person:
- only fields changed, and the page draws from the site: **the change plan is shown and applied; no AI, no upload**;
- anything else: the AI instructions are written (the live page, the tables as they are, the answers, every rule) and the flow continues as on the Build page; when the new page comes back, the **change plan** shows what will be added, renamed and retired, and nothing happens before "Apply".

Questions the site cannot honour (send a mail, start a workflow) are answered on the spot: "a tool cannot do that yet".

### 4.6 The Data tab
- A tool with no table: the tab says "This tool keeps nothing" and nothing else. No form (F2).
- A tool with tables: each table as the sheet of today, read-only, with a mark per column: **used by the live page / not used / retired until (date)** (F3). Under it **Fields** (label, help, hidden, required, order) and the button **Improve my tool**.
- Direct create, add and drop functions stay in the database for the build flow; the forms that call them freely are removed.

### 4.7 The schema-change questions, answered

| Question | Answer under this design |
|---|---|
| How does the site learn of a new column? | It cannot appear behind the site's back: columns are made only by the site's own functions and recorded in `core.tool_tables` in the same step |
| Does the UI adapt? | Yes for tools that draw from `Dame.fields`. Others are marked and need a new page |
| Is remapping required? | There is no mapping |
| Regenerate or re-upload the HTML? | Not for field changes on a tool that draws from the site. Yes for a change in what the tool does |
| Are existing settings kept? | Yes; they belong to the column, not to the page, and survive every upload |
| Historical data? | Untouched. Old rows have an empty value for a new column, unless the owner chose one value for all |
| A new mandatory column? | Required applies to saves from then on. Old rows open and show the field as missing; they must be completed when next changed |
| A column removed? | Retired at Make live, kept 30 days, then purged by typed name |
| A column renamed? | One step, values kept, the old name answered for one version |
| A type changed? | Not offered. Add a new column, copy by hand or leave, retire the old one |

## 5. Readiness for IT, by subject

| Subject | Today | After part 6 | Left for IT's platform |
|---|---|---|---|
| Security | Sealed frame, no table exposed, RLS forced, 1,455 SQL cases, hostile-tool test | Unchanged; new functions get allowed and refused tests | MFA, company sign-in, own hosting |
| Permissions | One model, four levels, enforced in the database | Field settings: managers only | - |
| Auditability | Append-only, every change | Field and schema changes with before and after | Retention period |
| Change management | Preview, Make live, roll back | Change plan before any schema change; schema-aware roll back | A second approver (F9): recommended before real data |
| Data governance | Quotas; sharing presets | No unused columns; retire instead of delete; "used by" mark | Data classification per space |
| Backup and recovery | None of the site's own | 30-day retire for columns and tables | Database backups, point-in-time restore; export (F6) stays the top open item |
| Maintainability | One kit, one data service, no build step | Field changes without a rebuild | - |
| Scalability | Lists capped at 1,000 rows, exact-match filters, one Postgres | Unchanged | Paging and indexes per table before large tables; noted, not built |
| Version control | Immutable versions | Versions carry their schema | - |
| Honesty | Client-side checks are described as help | F10 written into `SECURITY.md` | - |

## 6. Build list, in order (each waits for the owner's go)

| Step | What | SQL to paste |
|---|---|---|
| R1 (done 2026-11-30) | Data tab: nothing to create; "keeps nothing" for tools without tables; read-only sheet with the "used by the live page" mark; plain wording (F2, F3, F11) | No |
| R2 (done 2026-11-30) | Field settings on the site, `Dame.fields`, required enforced by the data service, the tracker and the AI instructions drawing from it (F4, F7) | Yes |
| R3 (done 2026-11-30, see the note under the table) | Retire instead of delete, schema changes at Make live, versions that carry their schema, schema-aware roll back (F1, F5, part of F6) | Yes |
| R4 (done 2026-11-30) | Rename a column | Yes |
| R5 (done 2026-11-30) | "Improve my tool": the questions, the decision "settings only or new page", the change plan | No (uses R2 to R4) |
| R6 (done 2026-11-30) | The save check for two people on one row (F8) | Yes |
| R7 (done 2026-11-30: `docs/JOURNEY.md`) | The end-to-end journey test as a normal user, at desktop and 390 px: add, configure, use; add, retire, rename a field; upload, replace, roll back; missing column, retired table, level too low. Findings written up per scenario | No |

**R3 as built differs from 4.4 in two points, both towards keeping data.** (1) There is no "wanted" state: a field or table is retired by an explicit press, and the database refuses the press while the live version uses it. (2) Nothing is purged after 30 days by itself: the site has no background job. What is retired is kept until a manager deletes it for good by typed name; the page shows since when it is retired.

Not in this list, on purpose: a second approver, export, type changes, Word and PDF, workflows and notifications. Each is named above with its reason.
