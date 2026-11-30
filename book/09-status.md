# Where we are

## Built
- Sign-in, access requests, approval, accounts made by IT, the hub, the IT admin page.
- Accounts: My account (details, password, access, sign-ins); IT opens a person, corrects the account and resets a password.
- Spaces and tools: create, admins, managers, access, on and off, delete.
- A tool shared with a second space: one tool, one database, a tile in both spaces.
- My shortcuts on the hub: tools a person pinned.
- The sealed frame, the tool kit, uploads, versions, preview, make live, roll back.
- The guided builder: two ways, one step at a time, the starter kit for the AI, the check, the complete fix request (rules, database rules and the page).
- Tables from the site, the review window, the data service, the three sharing rules.
- The information button, usage guides, day and night, the look.
- This site book, shown to IT admins only: an overview to present, the detail of every mechanism, what a reviewer asks (threats, sharing of rights, data handling, operations), every decision and gap.

## Proven where
| What | Locally | On the live demo |
|---|---|---|
| Sign-in, approval, hub, IT admin | Yes | Yes |
| Spaces and tools | Yes | Yes |
| Uploading a tool and making it live | Yes | Yes, done by the owner |
| A tool that saves rows | Yes | Yes, done by the owner |
| Email domains, sign-ins in the audit | Yes | When `db/check.sql` says yes there |
| Usage guide, add by email, space colour, new user | Yes | When `db/check.sql` says yes there |
| My account, password change, reset by IT | Yes | When `db/check.sql` says yes there |
| A tool shared with a second space | Yes | After `db/upgrade-1-shares.sql` ran there |
| A share for picked people, with keepers in the other space | Yes | After `db/upgrade-8-keepers.sql` ran there |

## Parked until IT approves the basics
- Relay (work passed from team to team along the value chain), My work and the chain on the hub. Built and tested on 2026-11-27, taken out on 2026-11-29 to keep the first version simple. Kept whole in the repository on the branch `relay-parked`.

## Not built yet
- Pinned notes and ideas with votes on every page.
- A second person approving before a tool goes live.
- Export, a health page, a free SQL console for space admins. (Quotas on rows, tools, tables and columns are built.)
- Charts as a building block.
- Company sign-in (that is the target, not the demo).

## What the owner does next
1. Paste `db/upgrade.sql` into the live project's SQL editor (it takes Relay out and adds shared tools). Its last result must say `yes`.
2. Try "New user" once on the live demo: it is the part most tied to the sign-in service.
3. Walk IT through this book. "Threats, one by one", "Questions IT will ask" and "Open gaps and hand-over" are the three chapters to open first.
