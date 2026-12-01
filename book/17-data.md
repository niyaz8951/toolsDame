# Tables and rows, in detail

Contract 5: each tool has its own tables; every table has five standard columns and one sharing rule; the row rules are written by the platform, not by the tool.

## Who makes a table, and how
Nobody types SQL. The database holds a table maker (`db/07_data.sql`). From then on:
1. A page says what it needs, inside itself: `<script type="application/json" id="dame-tables">` with table names, columns and a sharing rule. (For a tool of several files, a `dame.json` with the same content.)
2. After the check, the review window shows that list. The manager may add columns.
3. He presses "Create in the database and go on". The page calls `dame_table_create(space, tool, name, sharing, columns)` (tool manager only).
4. The database checks every name against `^[a-z][a-z0-9_]{1,40}$`, refuses the five standard names, checks each column kind against a fixed list, and builds the `create table` statement itself with quoted names.
5. It creates the table twice (live schema and preview schema), turns forced row security on, takes every right away from the site's roles, and records the definition in `core.tool_tables`.
6. The audit gets `table.created`.

Adding a column later is `dame_table_add_column`; removing one is `dame_table_drop_column`, with the column's name typed; deleting a table is `dame_table_drop`, with its name typed.

On the Data page each table is drawn like a sheet: column letters, the name and kind of each column, two made-up example lines. Until 2026-11-30 saved rows were never read there; since then the saved records are a part of their own under each table, fetched only when asked for (see below). Since 2026-11-30 the page is **for looking**: no table and no column is made there. Tables and columns come only from the page a tool is built with, after the review window. Each column and table says whether the live page uses it (the site reads the list of tables in the live page; it does not run it). Only what the live page does not use can be removed, by typed name; this is a help on the page, and the database rule that enforces it comes with step R3 of `docs/ARCHITECTURE-REVIEW.md`.

**Retire instead of delete (R3, 2026-11-30).** A column gets `"retired": "<when>"` in its entry, a table gets `retired_at`. The data service works on `core.table_live` (the table without its retired columns; a retired table is refused in words) and takes retired columns out of every row it returns; the values stay in the table. `dame_table_retire_column` and `dame_table_retire` ask `core.live_uses`: what the live version's page declared at upload (`core.tool_versions.tables`) decides; "yes" and "not recorded" both refuse. `dame_table_drop_column` and `dame_table_drop` act only on what is retired, by typed name. `core.version_fits` runs when a version is sealed, previewed or made live: it brings back what the version needs and refuses a version whose table or field was deleted for good. What a version uses is declared by the page and sent by the admin page; it guards against mistakes and is no security rule (a manager may do anything inside his tool anyway).

**The saved records for the people who look after a tool (2026-11-30).** `dame_data_rows(space, tool, table, options, preview)` gives the tool's managers and the admins of its space the records of a table, 1 to 1,000 at a time, sorted, with the total and the names in them. It refuses a private table unless `core.tool_tables.report` is true. That flag is set when the table is made (`dame_table_create(..., p_report)`, from `"report": true` in the page's list of tables) or by `dame_table_report_set`, which switches it on only while the table holds no record, live or preview. The first page of a look writes `data.viewed`, the first page of an export `data.exported`. The Data part fetches nothing until asked. This replaces the earlier rule that the Data page never reads a saved row; the wall is unchanged: no table is exposed, the function checks the caller first, and no new right is given for team and reference tables.

**Two people on one record (R6, 2026-11-30).** `dame_rows_update` takes `p_seen`, the record's `updated_at` as the person last saw it; if the record was changed since, it fails with the code `changed` and writes nothing. The shell (`pages/tool.js`) keeps the `updated_at` of every record it handed to the tool and sends it with each change, so the check holds for every tool and cannot be skipped from inside the sealed frame. `updated_at` is set from `clock_timestamp()`.

**On screen (F-91W review, 2026-11-30).** The Data part shows only the names people see. Pressing a column's name opens its window: name on screen, help line, must be filled in, hidden, place, and delete for good when the page no longer uses the field (retire, then delete, in one press after the name is typed). Field ids, kinds, renaming in the database and the five site columns are not on screen; the functions below stay for pages and for IT.

**Rename (R4, 2026-11-30).** `dame_table_rename_column` renames the column in the live and the preview table and in the column list, and keeps the former name in the entry as `"was"`. The data service answers to both: `core.row_clean` takes a value sent under the old name (the new name wins if both are sent), list filters and sorts translate it (`core.column_real`), and every row returned carries the value under both names (`core.row_out`). `core.live_uses` counts a version that names the old name as using the column, so it can be neither retired nor lose its old name (`dame_table_old_name_drop`) while live pages need it. One old name per column; it is reserved until given up. Types are not changed: add a new column and retire the old one.

**Field settings (R2, 2026-11-30).** Each column carries, next to its name and kind: a label, a help line, hidden, required, and its place in the order. A tool's manager sets them with `dame_table_fields_set` (every column named once, in the order to show; name and kind cannot change there; hidden and required exclude each other; one field stays visible; audited as `table.fields_set`). A tool reads them with `Dame.fields('table')` (`dame_fields`, for everyone who has the tool) and builds its form and list from them, so these changes need no new page. **Required is enforced in the data service** (`core.row_required`, called by `dame_rows_add` and `dame_rows_update` on the whole row as it will be stored), not by `NOT NULL`: rows saved before stay valid until next changed.

## The fixed list of column kinds
| Kind | Stored as | Checked on every write |
|---|---|---|
| text | text | A string of at most 1,000 characters |
| longtext | text | A string of at most 20,000 characters |
| number | numeric | A number |
| bool | boolean | true or false |
| date | date | `YYYY-MM-DD` and a real date |
| choice | text | One of the listed choices |
| person | uuid | The id of a person |
| json | jsonb | At most 100,000 characters |

A tile admin cannot invent a kind, a default, a trigger or a constraint. That is what makes "tables from the site" safe.

## The five columns of every table
`id`, `owner`, `created_at`, `updated_at`, `updated_by`. The database sets them on every write. A row sent with any of them is cleaned: the tool cannot say who added a row.

## One row service for all tools
Five functions: `dame_rows_list`, `dame_rows_get`, `dame_rows_add`, `dame_rows_update`, `dame_rows_remove`, each taking `(space, tool, table, ..., preview)`.

Each call does this, in order:
1. **Gate** (`core.rows_gate`): for live data, the caller must have the tool at least at "read"; his level is worked out now. For the preview, he must be a manager.
2. **Definition** (`core.table_def`): the table is looked up in `core.tool_tables` for this space and tool. Not there: refused. The schema name is derived from the two ids, never taken from the caller.
3. **Rule**: the table's sharing rule and the caller's level decide (table below).
4. **Clean** (`core.row_clean`): only columns of the definition are accepted, each value checked against its kind. The whole row may have at most 300,000 characters.
5. **Write**: one statement, built with quoted names, values as parameters.

## The three sharing rules, exactly
| Rule | Read | Add | Change | Delete |
|---|---|---|---|---|
| team | Everyone with the tool sees all rows | contribute | Own rows: contribute. Anyone's: edit | approve |
| private | Each person only his own rows. Managers and admins do not see them either | contribute | Own rows only | Own rows only |
| reference | Everyone with the tool | Managers only | Managers only | Managers only |

For a private table, a row that is not yours answers "not found", the same as a row that does not exist. Nobody can test whether someone else has rows.

> What "private" does not promise: the tool's code runs with the rights of whoever has the tool open, and the tool's manager decides that code. A manager could publish a version that copies each person's private rows into a shared table of the same tool. Every version is kept unchanged with the name of who made it live; review by a second person before go-live closes this.

## Why the rules live in one function and not in row policies
- Tables are made on the fly by tile admins. With policies, each new table would need generated policies that must be exactly right; a wrong one is a silent leak.
- Here the rule is the same few lines for every table, read once, tested once (157 cases), and a new table cannot have a different one.
- Forced row security with no policy still sits behind it: without the function there is no way to a row at all.

## Lists
`list` takes exact-match filters, a sort column, a limit and an offset. Limit: 100 by default, 1,000 at most. Filter and sort columns must be columns of the definition (or standard ones). Empty values sort last.

## Limits
- Tables a tool and columns a table: the space's quota, below. By default 10 tables a tool and 60 columns a table.
- A column cannot be renamed or retyped, and a table cannot change its sharing rule: make a new table. A column can be removed: only by a tool manager, after typing its name, never one of the five standard columns or the last one; its values are gone for good, and the audit keeps how many rows had one. A page that still sends it is refused on save, so the site hands the manager a request for the AI.
- File columns are refused for now ("not built yet").
- **Two people changing the same row:** the second save is refused until its author has seen the first (see "Two people on one record" above). The row is locked for the instant of the write, so it never gets half of each.
- Row changes are not written to the audit one by one. Each row carries who changed it last and when.

## Quotas: how much of the database a space may use
Four limits per space, enforced by the database (`db/09_quotas.sql`), shown by the pages.

| Limit | Counts | Default | IT may set |
|---|---|---|---|
| Rows | Every row of the space: all its tools, live and preview together | 10,000 | 100 to 10,000,000 |
| Tools | Tools in the space | 10 | 1 to 200 |
| Tables | Tables in one tool | 10 | 1 to 100 |
| Columns | Own columns in one table | 60 | 1 to 200 |

- **Who sets them.** IT only: the site's default (for every space without limits of its own), on the IT admin page under Settings ("Change the default"); and one space's own limits, in the window of that space's tile under Spaces ("Change its limits"). The screens call them "room": records, tools, lists of records in a tool, fields in a list.
- **Who asks.** An admin of the space, under Health on his admin page: the room is one bar (records used of records allowed) with **Ask IT for more**, a window for the numbers he wants and a sentence why. One request per space at a time; it waits under the bar and he can take it back. IT grants (with the numbers asked, or others), or declines with a sentence. The admin reads the answer under the bar.
- **Nobody raises his own limit.** Asking is the space admin's function, deciding is IT's; neither can call the other's. An IT admin, who acts as admin of every space, does not ask: he is told to change the limits himself in the space's window on IT admin.
- **When the rows are used up.** Reading, changing and deleting work as before. Only a new row is refused, in every tool of the space, with: "the space has reached its limit of N rows... tell the admin of the space". The admin sees a warning from 80% used.
- **How rows are counted.** One number per space, raised by each added row and lowered by each deleted one in the same statement that checks the limit, so two people adding at once cannot both take the last free row. The number is counted again from the tables whenever the admin or IT looks, and when a table or tool is deleted.
- **A limit below what is used** deletes nothing. New rows, tools, tables or columns are refused until there is room.
- **Why tools are limited too.** Tables are limited per tool; without a limit on tools a space could still grow without end. With the defaults a space holds at most 10 tools and 100 tables.
- **In the audit:** `quota.set`, `quota.default_set`, `quota.requested`, `quota.request_taken_back`, `quota.granted`, `quota.declined`.
- **Not counted:** the size of a row (one row can still hold 300,000 characters), and the stored files of a tool's versions.

## Considered and not done
- **A free SQL console for tile admins**: planned for the last phase, as a function that connects with a per-space database role limited to that space's schemas, every statement audited. Until it exists and is tested, there is no free SQL for anyone but the owner.
- **Joins and searches inside the service**: not built. A tool lists rows and combines them itself.
- **Letting a tool create its own tables while running**: rejected. Tables are made by a manager's press, never by tool code.
