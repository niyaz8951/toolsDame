# The database: every question, answered

Every question asked about the database so far, by the owner and as a reviewer would ask it, with the answer, where it is enforced and where it is tested. The mechanics are in "The database" and "Tables and rows"; this chapter is the one to read when the question is "but what about the database?".

:::stats
1 | PostgreSQL database for the whole site
91 | functions are all the outside can call
20 | tables of the site's own, in schema `core`
2 | schemas per tool: live, and an empty preview copy
1,874 | database test cases, allowed and refused
0 | tables reachable from outside
:::

## What is in it

:::tree
0 One PostgreSQL database | Everything the site keeps. Nothing about a person is kept in the browser
1 public | 91 functions named `dame_*`, and nothing else. The only door
1 core | The site itself: people, sessions, spaces, tools, rights, shares, versions, table definitions, quotas, settings, the audit
1 t_finance__budget | The live tables of one tool. Finance's budget tool, here
1 p_finance__budget | The same tables, empty, for trying a new version
1 t_factory__lead_time | Another tool, another schema. It never meets the one above
1 storage | The uploaded pages of every tool version (the file store's own list, guarded by the site's rules)
:::

- **What goes in:** only what people enter and what must be checked per person: accounts, rights, the rows of tools, table definitions, versions, the audit, settings.
- **What stays out:** everything the site is made of (pages, kit, help, this book). Those are files, because the whole site moves to IT's servers, where the web server guards files.
- **In the browser:** the session and nothing else. A lost laptop holds no data of the site.

## One database, or one per department?
Asked by the owner on 2026-12-01: a master database for sign-in and security, and a database for each space, made when the space is made. Decided: **one database**, here and as the default on IT's platform, because nothing is lost by it and three things are gained.

:::compare
One database (chosen) | A database per space
Speed | The right check and the change are one call in one place | Every call asks the master first, then goes to the space: a second hop each time
Reliability | A change and its audit line are saved together, or neither is | The change is in one database and its audit line in another: one can fail without the other
Restore | One backup; after a restore, people, rights and data are from the same moment | Several backups; a restore can bring back data whose rights are from another day
Security | One place to watch, one security check, one set of settings | One more set of passwords, patches and settings per space, each able to drift
Separation | A schema per tool, row rules forced, the functions as the only door | The same, plus a server boundary
Running cost | One server | One per space, or one server with many databases to back up and watch
:::

> Separation between departments does not come from separate databases. It comes from the functions being the only door, and from every function checking who asks, for which tool, at which level, on every call.

**When a space would get its own database:** only for a written reason. A law that keeps one country's data in that country, or a department's confidentiality rule that demands a separate server. Tools would not notice: they never know where their data lies, they only talk to `dame.js`.

## If one ever is split off: how the two levels talk
The owner's picture of two levels (a master for sign-in and rights, a database per space) is the right shape for that day. The rule that keeps it safe: **the databases never talk to each other**. One service in the middle talks to both.

:::lanes
The tool | Asks to save a record, as today. It knows nothing about databases
The gateway | Reads the person's session and asks the master: is he active, which space owns this tool, what is his level on it?
The master | Answers from people, rights and shares. It holds no tool data
The gateway | Connects to that space's database with that space's own login, which can reach nothing else, and saves with the person's id set
The space database | Applies the table's sharing rule and stamps who and when, as today
The master | Gets one audit line. The audit stays in one place for IT
:::

- **Rights are always decided in the master.** Switching a person off works at his next call, in every space.
- **No link from one database to another.** A breach of one space cannot reach the master or another department.
- **Ids connect the levels, never copies.** Ids are permanent and never reused, so nothing has to be kept in step.
- **A tool shared with another space** keeps its data in its home space; the master lets the other space's people in.
- **Reports across spaces** ask each space for a short count; nothing is copied into the master.
- **Quotas** stay in the master; each space reports its size.

On the demo this is already the shape in small: the master is schema `core`, a "space database" is that space's schemas, and the gateway is the `dame_*` functions.

## Can one department read another department's data?
No, unless a person of the first was given a tool of the second, by name or by a share.

:::walls
The functions | The only door. No table, view or sequence is reachable from outside
The first line of each | `core.require_tool(space, tool, level)`: signed in, newest session, under 12 hours, approved, not switched off, holds this tool at this level
The table list | A table name is looked up in the tool's own list (`core.tool_tables`). Another tool's table does not exist for it
The schema | Each tool's tables lie in its own schema
Row security | Enabled and forced on every table, with no policy: even a right granted by mistake would open no row
The sharing rule | Private, team or reference, applied on every read and write
:::

Tested: the company rehearsal sends a user and an admin of each of seven departments against the other six, call by call; all refused, with a control run where the right person succeeds. The SQL tests try every function as the wrong space, the wrong tool, too low a level and someone else's row.

## Could someone build a page that scans the whole database and downloads it?
No. A page can only ever see **what the person using it may already see, in that one tool**, and it has no way to send it anywhere.
- The page runs sealed: no network, no session, no storage. It cannot reach the database itself.
- It asks the site's shell. The shell adds the space and the tool **from its own address**, never from the page's message, and calls the database with the person's own session.
- The database checks the person, the tool, the table and the sharing rule on every call, and returns at most 1,000 records a call.

Tested by the hostile tool (37 attempts): it names another space and tool five different ways, asks for sixteen table names of the platform and of other tools, and the test reads every call that reached the database: each was for the hostile tool itself, live, and nothing else.

A person can download **his own** visible data (a tool's CSV, or the saved-records export if he looks after the tool). That is his access, not a leak.

## Could a tool copy people's private records?
Only one way, and it is stated plainly. A tool's code runs with the rights of whoever has it open. A manager who wanted to could upload a version that reads each user's private records **of that tool** and writes them into a shared table **of the same tool**.
- It gets only the private records of the person who has it open, never anyone else's, and only of that tool.
- Each copy is stamped by the database with that person as its owner. The tool cannot fake it.
- Every version is kept unchanged, with who uploaded it and who made it live, in the audit.
- Review by a second person before Make live (planned) closes it.

Tested in the data test: a tool copies its user's private records into a team table; it gets only his, each copy is marked as his, and another person still sees only his own private records.

## Can one heavy tool slow the site for everyone?
The owner's one concern with a single database. It is covered from the tool outwards.

| Limit | Value | Where |
|---|---|---|
| What a tool can run | Only the platform's functions; no SQL of its own, no join, no scan | The database |
| Requests from one open tool | 300 in 10 seconds | The shell |
| Calls of one open tool under way at once | 6; the rest wait their turn | The shell |
| Records in one answer | 1,000 at most, 100 by default | The database |
| Time for one call | 8 seconds, then it is stopped | The provider (Supabase's limit for signed-in calls) |
| Size of the data | Records per space (quota) | The database |
| Exports | 1,000 records at a time, one after the other | The Data window |
| A tool that misbehaves | Switched off by its manager or IT; everyone else carries on | Admin pages |

Measured on 2026-12-01: without the six-call line, the hostile tool's flood kept **204 calls open at once**, enough to fill the database's small pool of connections. With it: **6**.

**What is left:** a person with an approved account who writes his own script and calls the functions directly, without the site's pages, goes around the shell's limits. Only the 8-second limit and the provider's own limits slow him. He must hold an account IT approved, and IT can switch it off. On IT's servers a gateway limits calls per person and closes this.

## How do tables come to exist, and change, without SQL?
- **Made:** the tool's page lists what it keeps (`dame.json`, written by the AI from the starter kit). The site shows it in a window; nothing exists until the manager presses Create. The site writes the SQL from a fixed list: text, long text, number, date, yes or no, one of a list, a person, structured data.
- **Every table carries** `id`, `owner`, `created_at`, `updated_at`, `updated_by`, written by the database, never by the tool; and one sharing rule.
- **Changed:** only through "Improve this tool": the AI gets the tool's page and its fields, brings a new version, the site adds what is new. Labels, help lines, order, hidden and "must be filled in" are settings on the site that tools read, so they change **without rebuilding the page**.
- **Renamed:** a field can be renamed; old pages keep working, because the record comes under both names while the old one is kept.
- **Removed:** a field is **retired**, not deleted: its values stay, no tool reads them. The database refuses to retire what the live version uses. Only a retired field the live version does not use can be deleted for good, after its name is typed. So there are no dead columns, and no data lost by a slip.
- **Limits:** 10 tables a tool and 60 fields a table by default (quota), 1,000 characters a text, 20,000 a long text, 300,000 a record.

## Who can see what is saved?
| Sharing rule | The people with the tool | The tool's managers and space admin, in the saved-records window | IT |
|---|---|---|---|
| Team | Everyone sees all records; changing depends on the level | See and export (CSV), audited | As space admin |
| Reference | Everyone reads; only managers change | See and export, audited | As space admin |
| Private | Each person only his own | Nothing, unless the table was opened to managers **while it was still empty**; the tool then tells its users so | The same as managers |

Opening a private table to managers after people saved in it is refused by the database, so nobody's private records become visible behind their back. Each look and each export is in the audit with the table and the count.

## Two people change the same record
The second save is refused with the name of who changed it first, until its author has seen the record as it is now. The site's shell sends the moment each record was read; the database compares. It works for every tool, also old ones, and a tool cannot switch it off.

## What is recorded, and what is not
- **The audit** (`core.audit`): every change to people, rights, spaces, tools, tables, fields, versions, shares, quotas, settings; sign-ins; IT opening a tool it is not named in; each look at and export of saved records. Written in the same transaction as the change. Update, delete and truncate are refused by triggers, for every role.
- **Each record** carries who added it, who changed it last and when, stamped by the database.
- **Not recorded:** each single save as an audit line (it would double the writes; a history table is possible if IT wants it), reads by a tool, refused attempts (they are in the provider's logs), files a tool saves to the person's computer.

## Can the database be filled up?
Each space has a quota set by IT: 10,000 records in the whole space, 10 tools, 10 tables a tool, 60 fields a table by default. A full space still reads, changes and deletes; only new records are refused. The space admin asks for more from Health, IT answers in the space's window, every step audited. Not limited yet: size in bytes and stored version files.

## SQL injection?
Values are always passed as parameters. Names (table, field, sort) are checked against a pattern, looked up in the tool's own list and quoted with `format('%I')`. A name the site did not record cannot be named at all. Only two places build SQL at run time: the table maker and the record service. Tested with names made to break the SQL, in the data, rename and column tests.

## Who can change the database itself?
- Nobody from the site. The functions are fixed; a tile admin makes tables from the fixed list, nothing else.
- The owner, by pasting a file he has read into the provider's SQL editor. `db/` always holds the final database once (`01` to `10`), `install.sql` builds it in one go, `check.sql` answers "is this database exactly that version?" with yes or no.
- After every change `core.security_check()` must return nothing: no table without forced row security, nothing in `public` but `dame_*` functions, no function a visitor can run but `dame_site_info`, no public bucket.
- On IT's platform: IT's pipeline with review and staging.

## Backups, restore, export, delete
- **Demo:** the provider's plan. On the free plan nothing to rely on.
- **What a full copy is:** schema `core`, every `t_` and `p_` schema, the bucket `tools`. Ordinary PostgreSQL tables and files.
- **Export today:** the saved records of a table, by its managers, as CSV, audited. Not built: an export of a whole space or site.
- **A delete is final** (record, table, tool, space), after the name or id is typed. "Switch off" is the safe action and can be undone.

## Moving to IT's servers
The whole site is built to move to IT's own servers and domains. For the database that means:

:::chain
Copy | `core`, every tool's schemas, the stored pages
Build | `db/install.sql` on IT's PostgreSQL, then load the copy
Replace | The nine places marked `SUPABASE:` in `db/`
Set | The three settings below
Check | `db/check.sql` says yes; `core.security_check()` is empty; the tests pass
:::

**Proven to run on plain PostgreSQL.** The tests build the whole database from `db/` on a local PostgreSQL (PGlite) with a 57-line stand-in for the parts Supabase provides (`tests/sql/local-shim.sql`): the two sign-in helpers `auth.uid()` and `auth.jwt()`, the file store's two tables, and the two roles. 1,874 cases pass on it.

**The nine places that belong to Supabase**, each marked `SUPABASE:` in `db/`:
| Where | What it does | On IT's platform |
|---|---|---|
| `db/03_access.sql` (2) | Reads who is calling from the sign-in token | The same two helpers, reading the company sign-in's token |
| `db/04_people.sql` (5) | Reads accounts; makes username accounts and resets passwords in the sign-in service's tables | Company sign-in: accounts come from the directory; these go |
| `db/06_releases.sql` (2) | The private bucket for uploaded pages and its two rules | IT's file store, asking the same database function before each read and write |

**Three things Supabase gives today that IT must set itself**, or they are lost in the move:
| Setting | Why | How |
|---|---|---|
| A time limit per call | Stops a slow call holding a connection | `statement_timeout` of about 8 seconds for the site's role |
| A limit per person at the gateway | Closes the one gap above: a person calling directly with a script | IT's API gateway or reverse proxy |
| A connection pool | Keeps many people on a few connections | A pooler in front of the database (for example PgBouncer) |

Also IT's: backups with a tested restore, the region the data lives in, encryption at rest, log forwarding.

## How big can it grow?
The goal is 5,000 people using the site every day. One PostgreSQL server handles that kind of small-tool work comfortably: each call is short, reads one tool's rows and returns at most 1,000. Seven departments at the default quota is 70,000 records; even fifty spaces at 10,000 each is half a million, which is small for PostgreSQL. **Not measured under load yet**: the first load test belongs on IT's servers, with IT's sizing.

## Where each answer is tested
| Question | Test |
|---|---|
| Another department's data | `tests/browser/company.mjs` (seven departments against each other), `tests/sql/spaces_tools_test.sql`, `shares_test.sql` |
| A page scanning or naming another tool | `tests/browser/phase3.mjs`, the hostile tool |
| Copying private records | `tests/browser/phase4.mjs` |
| One tool slowing the rest | `tests/browser/phase3.mjs` (at most 6 calls open), `tests/sql/data_test.sql` (1,000 cut) |
| Sharing rules and levels | `tests/sql/data_test.sql`, `data_view_test.sql` |
| Fields, rename, retire | `fields_test.sql`, `rename_test.sql`, `retire_test.sql`, `columns_test.sql` |
| Two people, one record | `save_check_test.sql` |
| Quotas | `quotas_test.sql`, `tools_quota_test.sql` |
| Nothing left open | `core_test.sql`: every function signed out, pending and switched off; `core.security_check()` after every file |
| Plain PostgreSQL | `tests/sql/run-local.mjs` builds it all on PGlite |
