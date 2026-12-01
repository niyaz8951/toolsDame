# The journey of a normal user, 2026-11-30

Review step R7. A department admin who is not IT and not a developer ("Dana") adds a tool, builds it, changes its fields, replaces its page and rolls back. A member ("Uma") uses it; a member who may only read ("Rao") meets the limits. Walked in a real browser at desktop width and at 390 px by `tests/browser/journey.mjs`, which notes what each screen said, word for word. This document is written from those notes and the screenshots, on the code of this delivery.

What this is not: a test with real colleagues. It finds what a careful reader of every screen finds. Words that confuse a real first-time user will only show with real people; five of them for an hour would be the next step.

Result in one line: every scenario can be completed without a developer and without SQL; nine points were found, six are fixed in this delivery, three are open and listed at the end.

## A. Adding, building and using a tool

| Step | What the person does | What the screen said | Finding |
|---|---|---|---|
| A1 | "Add a tool": a name, open to the space, level | Lands on the tool's Build part: "The tool is created. Now build it ..." and two ways to start | Clear. The level list said "rows"; the rest of the site says "records" (fixed, F-1) |
| A2 | A member opens the tile before it is built | "This tool is being prepared. It will open here as soon as its manager makes it live." | Clear; no way into the builder for a member |
| A3 | Start from nothing: four screens, download the instructions (11,033 characters), bring the page back | "Your page fits the site. One thing left: its database tables, below.", then the window with the table and its columns, then "The tables are made in the database" | Works in order. The window says "New table", "From your page", "Text (short)": readable. It said "Team: everyone ... sees all rows" (fixed, F-1) |
| A3 | Upload, Make live twice | "Version 1 is uploaded ... Its usage guide is on the Guide tab now", then "Version 1 is live. Everyone with the tool gets it now." | Clear. Nobody typed a guide |
| A4 | The member fills the form, saves, closes, opens again | The record is in the list; "Change" opens it | Works like an app. The tool itself said "Add a row", "No rows yet" (fixed, F-1) |
| A4 | The information button | The guide the page brought, then "What is saved" and "What you may do" | Clear |

## B. Changing the database

| Step | What the person does | What the screen said | Finding |
|---|---|---|---|
| B1 | Improve this tool > Keep new information > "Refrigerant", one of a list | "What the site will do": the field is added, old records keep everything, "the new field shows in its form and list by itself. No AI and no upload are needed. Nothing happens before you press Apply." | The strongest screen of the journey. The member sees the field after a reload, with no upload |
| B2 | Improve > Change a field that is there | Lands on Data with: "Fields are changed here, under each table: press Fields ..." | Clear. On a phone the Fields list is long (five fields are about four screens); it works, it is not elegant (open, O-3) |
| B2 | Rename in the database: "Unit model" | "This changes the field's name in the database, not only on screen. Every saved value stays ..." then "The field model is now unit_model. Every value is kept, and it still answers to model." | Clear, and the two kinds of renaming are told apart on the spot |
| B3 | Wants to stop keeping "selected_on" | The field is marked "Used" and has no x. Nothing said why, or what to do instead | **Found: a dead end without words.** Fixed (F-2): Data now says that a Used field cannot be retired yet and that "Hidden" under Fields takes it off people's screens at once. Asked directly, the database answers: "The live page uses the field selected_on. Retiring it now would stop people from saving. First make a version live that no longer uses it, then retire it." |
| B3 | Ticks Hidden instead | "The fields of selections are saved. People see the change the next time they open the tool." | Works at once and can be undone |
| B4 | Wants a number field to become text | Fields shows the kind and offers nothing | **Found: no word that a kind cannot be changed.** Fixed (F-3): the Fields box now says so and names the way (a new field, hide the old one) |

## C. Updating the page

| Step | What the person does | What the screen said | Finding |
|---|---|---|---|
| C1 | Brings a new page with one more field | "It needs the following tables ... (one for real use, one empty copy for the preview)" and "New column in selections: remarks longtext" | **Found: wrong words for a small change** (it spoke of tables when one field was added, and showed the raw kind). Fixed (F-4): "This page keeps something the database does not have yet. The site adds it for you; nothing saved is touched." and "New field in selections: remarks (text (long))" |
| C2 | Brings a page made elsewhere | One red line: "This page is not compatible with this site yet. Nothing was uploaded. The AI puts it right in one go: do the three steps below." | As asked for by the owner. The six points are folded under "What the site found (6 points)" |
| C3 | Rolls back to version 1 | "Rolled back: version 1 is live again." The member's tool works and shows the saved record, although version 1 knows the renamed field by its old name | Works because the old name still answers (R4) |
| C3 | (observed) | After the roll back the field hidden in B3 is still hidden | Field settings belong to the site, not to a version: a roll back does not undo them. Correct, but nowhere said (open, O-1) |

## D. When something is wrong

| Case | What happens | What the screen said | Finding |
|---|---|---|---|
| D1 A page saves into a table it never lists | The check passes | Headline "Your page fits the site. Press Next: upload", and only a note below said saving would not work | **Found: a misleading headline.** Fixed (F-5): "Your page fits the site, with one warning. It saves into "orders", which it does not list: saving there will not work. Read the note below before you upload." |
| D2 A tool sends a field the table does not have | Refused | "This table has no column named colour. Its columns: project, unit_model, capacity_kw, selected_on, refrigerant, remarks." | Clear for the builder. It names the hidden field too: correct, hidden is not secret |
| D2 A value that does not fit | Refused | "The value for capacity_kw does not fit. It must be a number." | Clear |
| D3 A table that is not there | Refused | "This tool has no table named orders. Its tables: selections. Tables are made on the tool's admin page, under Data." | **Found: the last sentence is no longer true** (since R1 nothing is made under Data). Open (O-2): the sentence is in the database; it changes with the next database delivery |
| D4 A member opens the tool's admin page | Refused | "You do not look after this tool. Ask the space admin." | Clear |
| D4 A reader tries to add | The form is not shown; asked directly: "Your level on this tool lets you read, not add. Ask the tool's manager for the level "contribute"." | Clear, and says whom to ask |
| D5 A tool whose own code fails | The member sees "Something in this tool did not work. If it does not do what you expect, tell its manager." The manager sees the error and "Copy for the AI" | Right split. **Found: the manager was not told the quick way out.** Fixed (F-6): "... To get people working again at once, roll back to the version before on the tool's admin page (Build, Versions). Then give the AI this problem." |

## What was fixed in this delivery

| # | Point | Change |
|---|---|---|
| F-1 | "rows" in some places, "records" in others | "records" in the starter tool, the level lists, the tables window and the text behind the information button. The database's own refusals still say "row" (O-2) |
| F-2 | A Used field: no x and no word why | Data says why, and that Hidden takes it off screens at once |
| F-3 | No word that a kind cannot be changed | Said in the Fields box, with the way |
| F-4 | One new field described as "tables" and "longtext" | Its own sentence; kinds in plain words |
| F-5 | "Fits the site" above a note that saving will not work | The warning is in the headline |
| F-6 | A broken tool: the manager not told to roll back | Told, in the same box as the error |

## Open

| # | Point | Why it matters | Proposed |
|---|---|---|---|
| O-1 (closed 2026-11-30: the line is under Versions) | A roll back brings back the page, not the field settings (label, hidden, required, order) | A manager may expect "everything as it was". Low risk: settings are changed in one place and can be changed back | One line under Versions: "A roll back brings back the page. Field settings stay as they are; change them under Data." Needs no database change |
| O-2 (closed 2026-11-30 for the two sentences a tool's builder meets: "field", and "a table comes from the tool's page"; `db/upgrade-7-health.sql`) | Sentences inside the database still say "column", "row" and "Tables are made ... under Data" | Shown to a tool's builder, rarely to users; one of them is now untrue | Reword in `db/07_data.sql` with the next database delivery (no new function, no new fingerprint) |
| O-3 | Fields on a phone is long | Works; costs scrolling | One field open at a time. Not before real people have tried it |

## For IT: what the journey shows about risk

- **Security.** Nothing a member or a reader tried reached beyond his level; each refusal came from the database, in a sentence that says whom to ask. The AI instructions contain the person's own page: the screen says to take real names, prices and customer data out first. That stays a matter of training, not of code.
- **Compliance.** Every step above is in the audit under the person's name: tool made, table made, field added, fields set, renamed, uploaded, made live, rolled back. Nothing is deleted on the way: a field is hidden or retired, a version is kept.
- **Support tickets to expect**, in order of likelihood: (1) "the AI gave me a page the site refuses again" (the three steps repeat; the AI may need two rounds); (2) "I cannot remove a field" (now answered on the page: Hidden, or a new version); (3) "my roll back did not bring the hidden field back" (O-1); (4) "the AI refuses to write the file" (answered in the help of the Build part).
- **Not walked here**: sharing a tool with a second space, quotas, accounts. Each has its own browser test.

## Walked again, 2026-12-01, after the F-91W review

The same walk (`tests/browser/journey.mjs`, desktop and 390 px) plus `tests/browser/f91w.mjs` for the new screens, on the code of this delivery. Every scenario above still completes; every check passes.

| What was walked | What the screen says now | Finding |
|---|---|---|
| Dana opens her space admin page | Three tabs: Tools, People, Health. Name and look, and History, are buttons above them | Fewer places to look; nothing she used is gone |
| The room of her space | Health starts with one bar: "0 of 10,000 records used in this space", and **Ask IT for more** | Fixed: before, a Quota tab with four numbers, a table and a form of five boxes |
| She asks IT for more | A window with the numbers of now; after Send, "Your request waits for IT ..." under the bar, with Take the request back | Clear |
| IT answers | The Spaces tab shows 1; the tile says "Asks for more room" and comes first; Grant in its window | Clear; before, a separate Quotas tab with a second set of tiles |
| A3, the check of a page that keeps records | "One thing left: what it keeps, below." Window: **What this tool keeps**, lists and fields, "Add field" | Fixed: said "database tables", "columns", "Add column" |
| A3, after the upload | "Its usage guide comes with it: people see it behind the information button (i)." | Fixed: pointed to a Guide tab that is now folded under Build |
| B2, the field window | "Place 2 of 5" | Fixed: said "Column 2 of 5" |
| A new tool's Build part | Two ways to start; no usage guide fold until a page is uploaded | Fixed: the fold showed before there was anything to read |
| Uma signs in (one space, no admin role) | Lands on the Applied space with its tools; Back to the hub opens the hub and stays there | New |
| Each admin part | Fewer than 20 things to press (most 13); no row, column, table, schema or SQL on screen | Measured |

Still open from the first walk: nothing new. The member who meets a broken tool still sees "Copy for the AI" beside "tell its manager"; left as it is (the text he copies helps the manager).
