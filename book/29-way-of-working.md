# How the site is built and changed

Who decides, how a change is made, tested and delivered, what the repository holds, and where every decision is written down. For IT this is the answer to "how was this made, and could we keep it going?".

:::chain
A question or a need | From the owner, or found in a review
A proposal | What, why, what it costs, what it weakens. Nothing built yet
The owner's go | One step at a time. A step not given is not built
Built and tested | Every function with an allowed case and refused cases. All tests pass
Written down | Decisions, change log, status, this book
Delivered | Pushed to the repository; database files for the owner to paste
:::

## Who does what
| Role | Does | Never |
|---|---|---|
| The owner (Niyaz, first IT admin) | Decides each step; reads and pastes every database file himself; walks the live site; keeps the two accounts behind the demo (GitHub, Supabase) | Hands out the secret keys. They are in no file, chat or screenshot |
| The builder (an AI assistant, at the owner's instruction) | Reads the repository first, proposes, builds, runs every test, writes the documents, pushes | Assumes an earlier delivery was pushed; builds a step without the go; weakens security on request |
| Company IT (the reviewer) | Reads this book, runs the tests, decides | - |
| On IT's platform | IT's own people and pipeline take over both roles | - |

Code written by an AI is treated like any other: the tests decide, not trust. The same is true for tools people upload: the frame and the database are the wall, not the author.

## The rules of work
1. **Security wins over every request.** A request that would weaken it is refused with the reason, whoever asks.
2. **One step at a time, on the owner's go.** A review comes before building; an expensive or unclear step is asked about first.
3. **Check the logic, also in what the owner supplies.** Assumptions are challenged before they are built.
4. **Every function has an allowed test and refused tests**: signed out, pending, switched off, wrong space, wrong tool, level too low, someone else's record.
5. **The hostile tool only ever gets more attempts.** A later delivery adds checks; it never removes one.
6. **Plain words on every screen**, for people who are not developers. Measured: no database word on an admin screen, fewer than 20 things to press per part.
7. **The seven contracts never break.** A change that would break one is added as a new version beside the old.
8. **Feature freeze now**: until IT has decided, only fixes, hardening and documents.

## What the repository holds
| Folder | Holds | Changes how |
|---|---|---|
| Root pages (`index.html`, `hub.html`, `space.html`, `tool.html`, `frame.html`, `account.html`, `book.html`, `blocks.html`, `pack.html`) | The site's pages. Markup only, no inline script | A push |
| `pages/` | One script per page | A push |
| `admin/` | The three admin pages: IT, space, tool | A push |
| `kit/v1/` | The tool kit (`dame.js`, `dame.css`), the shell, the API client, the page packer, the shelf of approved libraries | Additions only, for v1 |
| `kit/` | The AI prompts (new tool, fix, improve), the starter pages, the tool guide, the `dame.json` schema | A push |
| `help/` | The text behind the information button of each page | A push |
| `book/` | This book. `index.json` lists the chapters in order | With every change that touches a chapter |
| `db/` | The whole database once: `01` to `10` by subject, `install.sql`, `check.sql`, `README.md` | See below |
| `tests/` | `phase0.mjs` (page rules), `sql/` (21 files), `browser/` (11 tests, the hostile tool, the stand-in for Supabase) | Only ever more checks |
| `examples/` | Sample tools of the departments, used by the tests and the rehearsal | A push |
| `tools/` | `serve.mjs` (serves the repository as GitHub Pages does), `stamp.mjs` (delivery stamp and database address) | A push |
| `functions/` | Empty: the SQL console of the last phase will live here | - |
| `docs/` | BEDROCK, DEMO-STACK, SECURITY, DECISIONS, STATUS, CHANGELOG, RUNBOOK, IT-REVIEW, ARCHITECTURE-REVIEW, JOURNEY, ROADMAP | With every delivery |

Every source file starts with a short note: what it is for, which contract it serves, what must not change.

## How a change to the pages is delivered
1. Read `docs/STATUS.md` and the repository as it is.
2. Make the change; add or extend its tests.
3. `node tools/stamp.mjs`: every style and script line gets the delivery's stamp, so browsers fetch the new files; the database address from `kit/v1/config.js` is written into each page's policy.
4. Run every test (below). All must pass.
5. Update `docs/CHANGELOG.md`, `docs/STATUS.md`, `docs/DECISIONS.md` when something was decided, the chapter of this book the change touches, and a line in "Notes and changes".
6. Push to the main branch. GitHub Pages serves it within minutes.

## How a change to the database is delivered
:::chain
Change the subject file | `db/05_spaces_tools.sql`, for example. `db/` always shows the final database once
New fingerprint | Written into `db/check.sql`
An upgrade file | `db/upgrade-N-subject.sql`: only the change, safe to run twice, tested on the version before
The owner pastes it | After reading it, in the Supabase SQL editor
Checked | `check.sql` says yes; `core.security_check()` is empty; the Security Advisor is clear
Removed | The next delivery deletes the upgrade file
:::

Nobody else pastes SQL, ever. A tile admin makes tables from the site, from a fixed list.

## The checks before every delivery
| Command | Proves |
|---|---|
| `node tests/phase0.mjs` | Every page starts with its security policy, no inline script, nothing from outside, no key but the publishable one; the shelf's fingerprints; every chapter of this book is there |
| `node tests/sql/run-local.mjs` | The database built from `db/` on a local PostgreSQL, refused a second time, `check.sql` says yes; 1,874 cases, each file twice, nothing left behind |
| `node tests/browser/phase1.mjs` to `phase4.mjs`, `accounts`, `quotas`, `shares`, `journey`, `f91w` | The real pages in a real browser, at desktop width and at 390 px; the hostile tool inside `phase3` |
| `node tests/browser/company.mjs` | The rehearsal: seven departments, fourteen tools built through the site, each department against the others |

The browser tests run against a stand-in for Supabase that builds the database from the real `db/` files. What only the real project can prove (the provider's sign-in and file store) is walked by the owner on the live site.

## Where things are written down
| Document | Answers |
|---|---|
| `docs/STATUS.md` | Where things stand today, and the plan in order |
| `docs/CHANGELOG.md` | Every delivery: what changed, files, what the owner must do |
| `docs/DECISIONS.md` | Every decision with its date, the owner's words and the reason |
| `docs/BEDROCK.md` | The seven contracts |
| `docs/SECURITY.md` | The security rules and their limits |
| `docs/DEMO-STACK.md` | How each part of IT's platform is stood in for, and what is weaker |
| `docs/RUNBOOK.md` | How to run, check and deliver |
| This book | All of it for IT, in pictures and plain words; kept in step with every change |

## How the work went
The site was built in phases, each started on the owner's go and ended on its test: the empty site; sign-in and IT admin; spaces and tools; the sealed frame and uploads; tables and the data service; then reviews instead of features. An architecture review (steps R1 to R7: data view only, field settings on the site, retire instead of delete, rename, "Improve my tool", two people on one record, the journey of a normal user); the F-91W review (only what most people use daily, configuration the exception); and on 2026-12-01 the database review (one database; one tool cannot slow the rest). Relay, a hand-over flow between departments, was built, then parked on a branch to keep the first version simple.

## On IT's platform
The same flow, with IT's tools: the owner's go becomes IT's change approval, the push becomes a pipeline with review and staging, pasting database files becomes migrations run by that pipeline, and the tests run on every change. Nothing in the repository depends on the demo's way of delivering: `db/install.sql` builds the database anywhere PostgreSQL runs, and `tools/stamp.mjs` writes IT's database address into the pages from one line in `kit/v1/config.js`.
