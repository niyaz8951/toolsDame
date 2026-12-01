# Security (demo)

Security rules win over every other rule and every request.

## Public and not
| Thing | Who sees it | Rule |
|---|---|---|
| Pages, CSS, JS in this repo and its history | Anyone | Code only. No data, ever. |
| Supabase URL + publishable key | Anyone | Safe by design; they open nothing alone. |
| Rows, uploaded tool files | Approved users with access | Enforced in Supabase, never by a page. |
| The site book (`book/`) | Shown to IT admins only by the hub and the book page | Show and hide in the demo: its chapters are files of a public test site and hold no key or data. On IT's servers the web server closes `book/` to everyone but IT. |
| Secret key, service role key, database password | Owner only | Never in a file, repo, chat or screenshot. |

## Database (the real wall)
1. Only `public` is exposed, and it holds only `dame_*` functions. No table, view or sequence.
2. RLS enabled and forced on every table in every schema; no policies unless a rule needs one.
3. Functions: `security definer`, `set search_path = ''`, names fully qualified, first line `core.require_user()`, `core.require_it()`, `core.require_space(space, role)` or `core.require_tool(tool, level)`.
4. `revoke execute ... from public, anon`; grant to `authenticated` per function. `anon` runs only `dame_site_info()`.
5. Dynamic SQL only in the table builder and data service: every identifier checked against a pattern and against `core.tool_tables`, then quoted with `format('%I')`; every value passed as a parameter.
6. Storage: bucket `tools` private; policies use `core.has_tool(auth.uid(), tool, level)`; preview versions readable by managers only.
7. `core.security_check()` returns one row per problem (table without forced RLS, anything in `public` that is not a `dame_*` function, a function runnable by `anon`, a public bucket). Empty after an install and after every change; Security Advisor clean.

## Browser
- Every platform page: strict Content Security Policy as the first `<head>` element; no inline script; `textContent` only, never `innerHTML` with data; `robots` noindex.
- Uploaded tools: sealed frame, `sandbox="allow-scripts allow-forms allow-modals"`, no same-origin, policy with no network. Data only by `postMessage` to the shell. Outside links open after the user confirms.
- The shell validates every message from the frame: known action, the frame's own tool only, sizes capped.
- A browser test proves on every run: no origin, no storage, no token, no network, no top navigation.

## The sealed frame, as built in the demo (phase 3)
How a tool is run: `tool.html` (the shell, holds the session) shows `frame.html` (no script, the strictest policy), and inside it a frame with `sandbox="allow-scripts allow-forms allow-modals"` that holds the tool. The tool's frame inherits the policy of `frame.html` and carries the same policy again at its own top: its own inline code may run; nothing may be loaded, called, framed or submitted anywhere.

What the hostile-tool test proves on every run (`tests/browser/phase3.mjs`, 30+ attempts): no origin, no storage or cookie of the site, no reach into the shell or the page above, no fetch, XHR, image, script, style sheet, web socket, event stream, beacon, worker or nested frame, no pop-up, no form target, no move of the page or of itself; the private line gives `id`, `name`, `level` and refuses everything else; another space or tool named in a message is ignored (every call that reaches the database is checked to be for the tool itself, live); sixteen table names of the platform and of other tools are refused; a flood keeps at most 6 calls under way. The same test fails loudly when the policy or the seal is loosened (checked by hand on 2026-11-26).

Known limits, said plainly:
1. **A tool can show its user anything**, also a false "sign in again" form. It cannot send what is typed anywhere, but people must know: the platform never asks for a password inside a tool. The bar at the top is the platform; everything below is the tool.
2. **Name look-up hints** (`dns-prefetch`) are not governed by the page policy in every browser, and the test cannot see name look-ups. In theory a hostile tool could leak a few characters this way, and only of data its user can already see in that tool. Never the session: the tool has no way to read it.
3. **Outside links**: the tool may ask to open an address; the shell shows the full address and opens it only after the person presses the button. The address itself can carry text the tool chose.
4. **The checks are an alarm, not a wall.** The builder's checks run in the manager's browser and could be skipped; since 2026-12-01 the database checks every page again itself (the guard, below), and a page it refuses can never go live. But any check reads the code's text, and code written to hide what it does can get past a check. What contains whatever got past is the frame. The hostile-tool test proves it by putting the hostile tool live as if every check had missed it.
5. A stored page is run only if its fingerprint (SHA-256) equals the one recorded when the version was closed.
6. Files of a deleted tool stay in the store, unreachable; clearing them is part of phase 6.

## The guard (2026-12-01)
The sealed frame is the wall; the guard is the alarm in front of it. It catches mistakes early, says them in plain words, holds back code that hides what it does, and stops a live tool that harms the data. It never replaces the frame, and nothing in it is a reason to loosen the frame, its policy or the shell's checks.

| Where | What it does | Why it cannot be gone around |
|---|---|---|
| The database, at upload (`dame_version_scan`, `db/10_guard.sql`) | Checks every page from its own text against 18 rules: **refuse** (server calls, beacons, WebRTC, workers, `import()`, browser storage, frames and plug-ins, `<base>`, `<meta http-equiv>`, scripts or links from elsewhere, `parent`/`top`/`opener`/`document.domain`, a password field), **hold** for IT (`eval`, `new Function`, text timers, character-code lists, long escape codes, long encoded blocks, scripts made while running, invisible direction characters) | It checks the text only after proving it is the stored file (SHA-256 and size as recorded at upload). `dame_version_seal` refuses a page without a check; `dame_version_make_live` refuses a version that did not pass today's rules. The shell runs a page only when its fingerprint matches: what was checked is what runs. |
| IT, for a held version (`dame_version_clear`) | An IT admin reads it and lets it through, with a sentence that goes into the audit | Only IT; never a refused page; never the IT admin who uploaded it. |
| The database, while live (`core.guard_watch` in `dame_rows_update` and `dame_rows_remove`) | More than 300 changes of one person in one tool in a minute: refused. More than 100 deletions or overwrites of other people's records in 10 minutes: **the tool is paused for everyone** | Counted inside the data service, which every call of every tool passes; the tool never reaches it. |
| A paused tool | `dame_tool_open` and every live data call refuse, with the reason, for everyone including its managers and IT; the preview still works; a manager may roll back | Only IT starts it again (`dame_tool_unpause`), with a sentence. |
| Deleted records | Kept 30 days in `core.removed_rows`; a manager puts back what one person deleted (`dame_removed_restore`) | Nobody reads their values there; they only go back where they were, counted against the space's records. |
| The shell, on one screen (`pages/tool.js`) | In one minute: 100 requests slowed for speed, 20 requests the site does not know, or 60 refusals of the database, and the line is cut for good on that screen; the person reads why | Counted in the shell, outside the frame. It reports one audit line (`dame_tool_signal`, at most 10 a person, tool and hour). **A report pauses nothing**: anybody with the tool can send one. |

- **One rule list, two places.** `core.guard_rules()` decides; the copy in `kit/v1/pack.js` only tells the person before the upload. `tests/guard-rules.mjs` proves they are the same, word for word, and answer the same on 77 snippets and pages. A change goes into both and raises `core.guard_rules_version()`; versions checked with older rules are checked again before they go live (the page does it by itself; IT has "Check them now" under Health for every live page).
- **What the guard cannot see:** code built to look harmless (a name put together from pieces, for example). The frame holds such code: no network, no session, no storage, no way out. The hostile-tool test runs against exactly that case.
- **Shelf libraries** are not part of a stored page (the shell puts them in at load, inside the frame), so the guard does not read them. IT checks each one when it adds it, and its fingerprint is checked by `tests/phase0.mjs`.
- **What IT adds on its own servers:** the page policy as a header with a reporting address, so that a browser reports every blocked attempt to IT's log. GitHub Pages cannot send headers.

## Building with AI (phase 3b)
- The starter kit goes OUT to an AI: it holds only the site's public rules, the tool's name and what the person typed as description. No address, key, token, email or data. A test proves it. People are told on the page: no real names, prices or customer data into the AI.
- What comes BACK from an AI is untrusted like any upload. Pasted code is only read by the checker in the hidden helper page; it runs nowhere but in the sealed frame, after upload.
- A library from the shelf runs inside the sealed frame with the tool's rights: no network, no session, no storage. Only IT adds a library; its file is the publisher's, its fingerprint is recorded and checked by `tests/phase0.mjs`.
- Downloads: a tool asks the shell to save a file it made (`Dame.download`). The shell saves only named kinds of file (Excel, CSV, PDF, pictures, text; never html, programs or archives), at most 100 MB and 20 a minute. The frame itself cannot download. Nothing is sent anywhere.
- A tool is slowed to 300 requests in 10 seconds, and at most 6 of its database calls are under way at a time (the rest wait), so one tool cannot fill the database's connections. Its script errors go to the shell as text and are shown as text.
- Background workers stay forbidden, so the policy of the sealed frame did not change in this phase.

## Accounts
- Who may ask for access: the email domains IT lists (site setting); then IT approves each person. Sign-ins are in the audit.
- A person's functions (`dame_account_*`, `dame_password_*`) take no user id: they answer for the caller only. Opening, correcting or resetting another person is `core.require_it()` first.
- A temporary password (new account or reset) is hashed by the database, never in the audit, shown to IT only until the window closes, valid 7 days. A reset ends every session of the person, in the core and in the sign-in service.
- After a temporary password nothing opens until the stored password changed AND the caller showed the temporary one. A leftover sign-in of someone else cannot finish a reset.
- No password is ever kept by a page: not in storage, not in an address. The start page holds the temporary one in memory until the new password is saved or the page is left.
- Gaps ranked for the demo: `IT-REVIEW.md`.

## A tool shared with a second space
- The one way a tool crosses spaces. The tool stays in its own space: one address, one schema, one set of versions. A share is one row in `core.tool_shares` (tool, other space, level, and who of that space gets it: everyone, or picked people only).
- Who gets in through a share: the admins and members of the other space, at the level of the share, **read or contribute only**. The level is taken for every request by the same function as every other right (`core.named_tool_level`, through `core.share_rank`); there is no second path to the data.
- Only whoever looks after the tool (its managers, the admins of its space, IT) starts a share, changes it or names its keepers (2026-11-30; before, a manager could not). A manager could already give the tool to any person by name, so this adds no reach he did not have. Nobody can pull another space's tool into his own. An admin of the other space can end the share for his space.
- **A share for picked people only** (2026-11-30). Nobody in the other space gets the tool by being a member. Its **keepers** pick the people: the admins of that space always, and the people of that space the tool's side names (`core.share_keepers`, at most 10). A keeper can do one thing: give the tool to a person **of his own space**, at read or contribute, **never above the level of the share**, and take it away (`dame_share_person_set`, rows in `core.share_people`). The ceiling is applied twice: when he picks, and again on every request (`core.share_rank` takes the lower of the two levels), so lowering the share lowers everyone at once.
- A keeper is not a manager. He cannot open the tool's admin page, upload, see the preview, change fields or settings, see or export other people's private records, give access on the tool itself, name keepers or change the share. Tested call by call (`tests/sql/shares_test.sql`, part 9b).
- What a keeper sees that a plain member does not: the names and emails of the active members of **his own** space, to pick from (`dame_share_get`). The tool's side gets the keepers and the picked people of its share, never the member list of the other space.
- A person taken out of the other space loses his pick and his keeper role with it. Opening a share to everyone clears its keepers and picks; ending it removes them. No record is deleted by any of this.
- A share never gives: managing the tool, uploading, the preview, tables, the access list, the audit of the tool's space, changing or deleting other people's rows, private rows of others, reference tables.
- It stops at once when the share is ended, the person leaves the other space, or the tool, its space or the other space is switched off.
- Deleting the tool or the other space removes the share. Ending a share deletes no row.
- Each start, change and end, each keeper named or taken away and each person picked or taken out is in the audit of both spaces.
- Relay (work passed between teams) was taken out on 2026-11-29 and is not part of what IT reviews now; its old lines stay in the audit.

## The saved records for managers (2026-11-30)
- Managers and space admins read and export a tool's records through `dame_data_rows` only. For team and reference tables that is no new right; for a private table it is refused unless the table was made open to managers, which people are told on screen.
- Opening a private table to managers after people saved in it is refused by the database.
- Each look and each export is audited. The export writes cells that start with `=`, `+`, `-` or `@` as text, so that a saved value cannot run as a formula in a spreadsheet.
- An exported file leaves the site: from then on it is the person's responsibility, like any download. IT may want this named in its data handling rules.

## Retiring (R3)
- The database refuses to retire a field or table the live version uses; the page's Used / Not used marks are only a help.
- What a version uses is declared by its page at upload. A manager could declare less than the page uses; he can only harm his own tool that way, which he may change anyway. It is a guard against mistakes, not a wall.
- Retired data stays in the tool's own schema, behind the same rules; no tool can read it.

## Field settings (R2)
- Label and help line are plain text, one line, length-checked, stored inside the column list; pages and tools put them on screen as text, never as HTML.
- `dame_fields` gives a table's fields to people who have the tool, and nobody else; the preview copy to managers only.
- Required is checked in the database. A page's own check is a convenience.

## What goes into the database
Only what people enter and what must be checked per person: accounts, rights, rows, table definitions, versions, audit, settings. What the site is made of (pages, kit, help, the site book) stays a file: the site is built to be moved to IT's servers inside the company's domains, where the web server guards files. See DECISIONS, 2026-11-27.

## Accounts and keys
- GitHub and Supabase: owner only, MFA on. Secret scanning and push protection on.
- Anything sensitive pasted in a chat or committed: rotate at once, record in `STATUS.md`.

## Checklist for every delivery
- [ ] No data, key or password in the repo or its history
- [ ] Every page: CSP, noindex, guard first
- [ ] Every new function: require-check first, allowed and refused tests
- [ ] `core.security_check()` empty, Security Advisor clean
- [ ] Hostile-tool test green
- [ ] `tests/guard-rules.mjs` green: the guard's two rule lists are the same
