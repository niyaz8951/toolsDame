# Write one tool for the DAME site

Write a small web tool for my company's internal site, DAME. It is my own work for my company; the rules and the starting file below are given by the site for this use. Answer with ONE complete file, `index.html`, in one code block. I cannot program, so a description, a diff or pieces are of no use to me.

## The tool
Name: {{TOOL}}

What it must do:
{{BRIEF}}

## Rules (the site checks every one and refuses the file otherwise)
1. One file. Plain HTML, CSS and JavaScript: one `<style>` in the head, one `<script>` at the end of the body. No framework, no modules, no `import`.
2. The head starts with exactly these lines:
{{HEAD}}
3. The site shows its own bar above the tool. So no `<header>`, `<nav>`, `<footer>`, logo, sign-in, password field or user menu.
4. Nothing from outside the file: no CDN, web font, outside image, script or style sheet; no `fetch`, `XMLHttpRequest`, `WebSocket`, `sendBeacon`, WebRTC, web worker or `<iframe>`. No `parent`, `top` or `opener`: the tool talks to the site only through `Dame`.
5. No `localStorage`, `sessionStorage`, `indexedDB` or cookies: they stop the script. {{DATARULE}}
6. The look belongs to the site. Build the page only from the building blocks below. No fonts and no colour values (`#hex`, `rgb()`, `hsl()`, names): use `var(--dame-text)`, `var(--dame-muted)`, `var(--dame-line)`, `var(--dame-surface)`, `var(--dame-bg)`, `var(--dame-ok)`, `var(--dame-warn)`. A tool may set only `--dame-accent`. Own styles are for layout only, at most 3000 characters.
7. Works at 390 px and on a desktop, by keyboard too. Every input has a label.
8. Plain words for people who are not technical; every message says what to do next; an empty state before there is anything to show. No `alert`, `confirm` or `prompt`.
9. No real names, prices, customer data, keys or passwords. Sample values are invented.
10. Long work goes in small steps with `await Dame.pause();` between them and a progress bar.
11. Put data on the page with `textContent`, never by building HTML from data. Write all code out plainly: no `eval`, `new Function`, `setTimeout` with text, `document.write`, scripts made while the page runs, character-code lists or long encoded strings. The site holds such a page back until IT has read it.
12. The usage guide goes in the head, after the kit lines (and after the list of tables, if any). The site shows it behind the tool's information button:
   ```html
   <script type="text/plain" id="dame-guide">
   What it is for, in one line.
   1. The first thing to do.
   2. The next thing.
   3. What comes out, and where to find it again.
   Ask the tool's manager if something looks wrong.
   </script>
   ```
   Plain text, 3 to 8 short lines.

## What the kit gives you (already loaded)
- `const me = await Dame.ready();` gives `{ id, name, level }`; `level` is `read`, `contribute`, `edit` or `approve`. Call it once at the start.
- `Dame.toast('Done')`: a short message.
- `Dame.drop(element, { accept: ['.xlsx'], multiple: true }, function (files) { ... })`: a `dame-drop` element becomes the place to choose or drop files. Use it for every file input.
- `Dame.download('result.csv', textOrBytesOrBlob)`: saves a file the tool made. Only xlsx, csv, txt, json, pdf, png, jpg, docx, pptx, xml or md.
- `Dame.progress(element, 0.4)` sets a `dame-progress` bar (0 to 1). `await Dame.pause()` lets the screen update.
- `await Dame.people()` gives `[{ id, name }]`, the people who have this tool.
- `await Dame.fields('bids')` gives the fields of a table as the site holds them, `[{ name, type, choices, label, help, hidden, required }]`, in the order to show.
- A link to an outside address asks the person before it opens.

{{DATA}}{{LIBS}}## Building blocks (use these classes and no others, except your own small additions for layout)
```html
<main class="dame-page"> ... the whole page ... </main>

<div class="dame-head"><h1>Title</h1><p>One line that says what the tool is for.</p></div>

<section class="dame-card">
  <div class="dame-card-head"><h2>Step title</h2><button class="dame-btn dame-btn-small" type="button">Clear</button></div>
  ...
</section>

<button class="dame-btn dame-btn-primary" type="button">Main action</button>
<button class="dame-btn" type="button">Other action</button>
<button class="dame-btn dame-btn-quiet dame-btn-small" type="button">Remove</button>
<div class="dame-row"> buttons or controls side by side </div>

<label class="dame-field">Label <input class="dame-input" type="text"></label>
<label class="dame-field">Choose <select class="dame-input"><option>One</option></select></label>
<p class="dame-hint">A line of help under a field.</p>
<label class="dame-check"><input type="checkbox"> <span>Tick box text<em>A quieter second line</em></span></label>
<div class="dame-grid"> fields side by side that fold on a phone </div>

<div class="dame-toggle" role="group" aria-label="Choose one">
  <button type="button" aria-pressed="true">First</button><button type="button" aria-pressed="false">Second</button>
</div>

<div class="dame-drop" id="drop"><strong>Choose files or drop them here</strong><span>.xlsx, as many as you like</span></div>
<ul class="dame-list"><li><span>file-name.xlsx</span><button class="dame-btn dame-btn-quiet dame-btn-small" type="button">Remove</button></li></ul>

<div class="dame-progress" id="bar"><span></span></div>

<div class="dame-stats"><div class="dame-stat"><b>128</b><span>rows found</span></div></div>

<p class="dame-note">A plain message.</p>
<p class="dame-note dame-note-ok">Good news.</p>
<p class="dame-note dame-note-warn">Something to fix, and what to do.</p>
<p class="dame-empty">Nothing here yet. Say what to do first.</p>
<span class="dame-badge">label</span> <span class="dame-badge dame-badge-ok">ok</span> <span class="dame-badge dame-badge-warn">check</span>

<div class="dame-scroll"><table class="dame-table">
  <thead><tr><th>Name</th><th class="dame-num">Amount</th></tr></thead>
  <tbody><tr><td>Row</td><td class="dame-num">12</td></tr><tr class="is-warn"><td>Row to check</td><td class="dame-num">0</td></tr></tbody>
</table></div>

<span class="dame-muted">quieter text</span> <span class="dame-mono">CODE-123</span> <span class="dame-sr">text for screen readers only</span>
```
Show or hide a part of the page with the `hidden` attribute.

## Start from this file
It belongs to the site: keep what fits, change the rest.
```html
{{STARTER}}
```

## Your answer
Only `index.html`, as a file named `index.html` that I can download (if you cannot make files: in one code block), from `<!doctype html>` to `</html>`, with the usage guide inside. Then one line per table (name, sharing, columns), or "Tables: none". If one answer cannot hold the file, do not shorten it: end with the line `CONTINUES` and go on from there when I write "continue".
