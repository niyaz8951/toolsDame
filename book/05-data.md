# Tools that save data

Some tools only calculate. Others must keep what people enter. Those save it in the site's database.

=> The page lists its tables | The site shows them | One press makes them | The tool saves rows

## How a table comes to exist
1. The page carries a small list: which tables it needs, their columns, and who shares the rows. The starter kit tells the AI to write it.
2. After the check, a **window**, "What this tool keeps", opens with the lists and fields the site read from the page.
3. The builder can **add more columns** there: a name, what it holds, and the choices if it is a list.
4. Nothing exists until he presses **Create in the database and go on**.
5. The site makes two copies: one for real use, one empty copy for the preview. Trying things never touches real rows.

Nobody types SQL. The site writes it, from a fixed list of column kinds, after checking every name.

## Who sees which rows
:::cards
Team | Everyone with the tool sees all rows. Who may change them depends on his level | shared
Private | Each person sees only his own rows. Not even the admin sees them, unless the table was opened to managers while it was still empty | personal
Reference | Everyone reads. Only the tool's managers change | look-up
:::

One of the three is chosen per table, when the table is made.

## What every row carries by itself
- Who added it and when, who changed it last and when.
- The tool cannot set or fake these. The database writes them.

## One service for all tools
- A tool never talks to the database. It asks the site: list, get, add, change, remove.
- The site adds the person's session, and the database checks his level, the table, the columns and the values.
- A tool can only name tables of **its own** tool. Two departments can both have a table called "entries": they never meet.

## One database, every department kept apart
:::walls
One database | The whole site. Faster, more reliable and easier to restore than one per department
A schema per tool | Each tool's tables lie apart; two tools never meet
The functions | The only door. Each checks who asks, for which tool, at which level, on every call
Row rules | Private, team or reference, applied by the database
:::

A department can be given a database of its own later, for a written legal or confidentiality reason, without changing any tool.

## Changing what a tool keeps
- Name on screen, help line, order, hidden, "must be filled in": settings on the site, changed in the Data part. No new page needed.
- A new field or list: "Improve this tool" brings a new version; the site adds what is new.
- A field no longer used is **retired**, not deleted: its values stay. The site refuses to retire what the live tool still uses.

## The saved records, for the people who look after a tool
The tool's managers and its space admin open a window with the saved records, like a list in Excel, and export them as CSV. Each look and each export is in the audit. Private records stay private unless the table was opened to managers before anyone saved in it.

## One tool cannot slow the rest
300 requests in 10 seconds, at most 6 calls at once, 1,000 records a call, 8 seconds a call, inside the space's quota. A tool that misbehaves is switched off; the others carry on. Every question about the database, answered: "The database: every question".

## Kinds of column
Text, long text, number, date, yes or no, one of a list, a person, structured data. A field left empty on a form is saved as "no value".
