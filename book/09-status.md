# Where we are

## Built
- Sign-in, access requests, approval, accounts made by IT, the hub, the IT admin page.
- Accounts: My account (details, password, access, sign-ins); IT opens a person, corrects the account and resets a password.
- Spaces and tools: create, admins, managers, access, on and off, delete.
- A tool shared with a second space: one tool, one database, a tile in both spaces; for everyone there, or for people picked by keepers of that space.
- My shortcuts on the hub: tools a person pinned.
- The sealed frame, the tool kit, uploads, versions, preview, make live, roll back.
- The Build page: start from nothing (four questions) or bring an HTML page; one red line and three steps when a page does not fit; "Improve this tool".
- Tables from the site, the review window, the data service, the three sharing rules.
- Fields set on the site (name on screen, order, must be filled in, hidden), retire instead of delete, renaming, the save check when two people change one record.
- Saved records for the people who look after a tool, with CSV export, audited.
- Quotas, and Health for IT and for each space.
- The information button, usage guides, day and night, the look.
- This site book, shown to IT admins only.

## Proven where
On 2026-11-30 the live project answered `db/check.sql` with `yes` for the version before the keepers delivery. One file is waiting: `db/upgrade-8-keepers.sql`.

| What | Locally (tests) | On the live project |
|---|---|---|
| Sign-in, approval, hub, IT admin, accounts | Yes | Yes |
| Spaces, tools, sharing a tool with a second space | Yes | Database yes; to be walked once |
| Uploading a tool, making it live, a tool that saves rows | Yes | Yes, done by the owner |
| Fields, retire, rename, save check, saved records, health | Yes | Database yes; to be walked once |
| A share for picked people, with keepers | Yes | After `db/upgrade-8-keepers.sql` ran there |

## Parked until IT approves the basics
- Relay (work passed from team to team along the value chain). Built and tested on 2026-11-27, taken out on 2026-11-29 to keep the first version simple. Kept whole in the repository under the tag `relay-2026-11-27`.

## Not built yet
- Pinned notes and ideas with votes on every page.
- A second person approving before a tool goes live.
- A free SQL console for space admins; a backup of the whole site (IT's, on its own servers).
- Charts as a building block.
- Company sign-in (that is the target, not this build).

## What the owner does next
1. Paste `db/upgrade-8-keepers.sql`, then `db/check.sql`: it must say `yes`.
2. Walk the journey once on the live site with a test tool: build, use, change a field, roll back, share with a second space.
3. Supabase: minimum password length 12; Advisors > Security shows no errors.
4. Walk IT through this book. "Threats, one by one", "Questions IT will ask" and "Open gaps and hand-over" are the three chapters to open first.
