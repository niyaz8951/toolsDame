# Write my tool again, for the DAME site

I am not a programmer. My company's internal site, DAME, checked {{WHAT}} and refused it. Write the tool again as ONE complete `index.html` that the site accepts.

The old page (part 4) is my own work for my company, and the rules in part 3 are given by the site for this use. You write a new file: the look and the way data is kept are replaced, only what the tool does stays. A description, a diff or pieces are of no use to me.

## Part 1. What the site found
{{PROBLEMS}}
<!--notes-->

The site also noted these:
{{NOTES}}
<!--/notes-->

This list is what the check saw first. The next check reads the whole file against part 3.

## Part 2. How to write it
- **Keep what the tool does:** every input, calculation, result, export and the words on screen. Same numbers in, same numbers out. Add nothing nobody asked for.
- **Throw the old design away:** every style sheet, `style="..."`, colour, font, shadow, animation and theme. Use only the building blocks of part 3: the page in `dame-page` with a `dame-head`; each panel, box or pop-up a `dame-card`; buttons `dame-btn`; inputs `dame-field` with `dame-input`; tick boxes `dame-check`; tabs `dame-toggle`; tables `dame-scroll` with `dame-table`; key figures `dame-stats`; messages `dame-note` or `Dame.toast`; nothing to show yet `dame-empty`; files in through `dame-drop`; a loading bar `dame-progress`; tags `dame-badge`.
- Own styles: layout only, at most {{MAXCSS}} characters, no colour value, no font.
- A chart is an inline `<svg>` drawn by your code with `currentColor` and the theme variables.
- "Are you sure?" is a second button on the page, never `confirm`.
<!--data-->
- **Data goes into tables of this site, and nowhere else.** Everything the old page kept or fetched (`localStorage`, a server, Firebase, Google Sheets, a list in the code that people add to) becomes a table: One table for each kind of thing the tool keeps, one row per record, one column per field, with names that say what they hold (`quote_lines`, `unit_price`).
- Declare the tables in the `dame-tables` block of part 3. No columns for id, owner or dates: every row has them. No users, roles or passwords of the tool's own: `Dame.ready()` says who the person is.
- It works like any app (part 3): the saved records listed on opening, each one opens with all its values, Save changes it with `update`, delete is a second button. The tool starts empty and writes no sample rows.
- Build the form, list, search and download from `await Dame.fields('table')`.
<!--/data-->
<!--nodata-->
- This tool keeps nothing: no `Dame.table`, no browser storage, no server. If the old page kept something between visits, leave it out and name it under "Left out".
<!--/nodata-->
- **Libraries:** none but those in part 3. Remove SheetJS/XLSX, jQuery, Bootstrap, Tailwind, Chart.js, React, Vue and write plain JavaScript. {{LIBHOW}}
- A tool cannot send email, call an outside service, show another site or run in the background. Leave such things out and name them under "Left out".

## Part 3. The rules of the site
{{KIT}}

## Part 4. The page to rebuild
{{PAGE}}

## Your answer (this replaces "Your answer" in part 3)
1. `index.html`, complete, as a file named `index.html` that I can download (if you cannot make files: in one code block), with the usage guide inside. If one answer cannot hold it, do not shorten it: end with the line `CONTINUES` and go on from there when I write "continue".
2. **Tables:** one line per table (name, sharing, columns with types), or "none".
3. **Left out:** one line for each thing the old page did that a DAME tool cannot do, or "nothing".
