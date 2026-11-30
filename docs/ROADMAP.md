# Roadmap

What the site is for, in one sentence: **one site where every department builds and runs its own working tools, under IT's rules, and can share a tool with another department.**

**Now: the basics, for IT's approval.** Spaces, tools built from the site, tables from the site, the sealed frame, releases, quotas, accounts, the audit, and one tool shown in two spaces. Nothing else is added before IT has approved this. Daikin's way: reliable and simple first; one way to do each thing.

## Is it worth building? (checked 2026-11-27)
- Low-code suites (Microsoft Power Platform, ServiceNow App Engine, Kissflow and others) cover department apps. None is ruled out; IT may well choose one.
- Cost at this size is real: Power Apps Premium is listed at 20 USD a user a month, 12 USD from 2,000 seats (Microsoft's price page, November 2026). 5,000 people at 12 USD is about 720,000 USD a year at list price, before data capacity.
- What this site does that a suite does not give in one simple place: tools any team builds with AI as plain HTML, run sealed so they cannot harm; no licence per person; all of it readable code and SQL that IT owns.
- The honest risk: IT may prefer to rebuild the idea on a platform it already runs. Then this site is the working specification, and the seven contracts and the tests carry over. Either way the work is not lost.

## Done
1. The master site: spaces, tools built from the site, tables from the site, sealed frame, releases, quotas, accounts, audit.
2. The hub: My shortcuts and the spaces.
3. A tool shared with a second space: one tool, one database, a tile in both spaces (2026-11-29).

## Next, before the review
4. Prove everything on the live project (the steps in `docs/STATUS.md`).
5. Walk IT through the site book.

## After IT's approval, in this order
6. **Health**: per space and for IT.
7. Pinned notes and ideas with votes on every page; a second person approving before a tool goes live.
8. **Work passed between teams along the value chain (Relay).** Built and tested on 2026-11-27, then parked on 2026-11-29 by the owner: planning it before the site is approved was too much. It is kept whole under the git tag `relay-2026-11-27` (page, database file, tests, book chapter): flows of teams, a checklist before each hand-over, pick up, pass on, answer back, send back, close; need to know (a team sees only what was handed to it); a limit of items per team; the "I am blocked" flag; My work and the chain on the hub. Ideas noted for it: flows as BPMN files, circulated approval (ringi), ideas on each hand-over (kaizen), sharing what was solved (yokoten), a process owner per flow, fields per stage, cover by a deputy.
9. The SQL console for space admins, export.

## Later, on IT's platform (the demo has no server of its own)
- **Company sign-in** in place of email and password.
- **Outlook and Teams**, **Salesforce**, **SharePoint**, **Power BI**: links and messages, once the site runs inside the company.
- **AI on a tile**: the site setting already decides whether AI is off or prompt-only. On IT's platform the approved AI can be called from the server. Never from inside a tool's sealed frame.
- Every integration goes through the same `dame_*` functions as the pages, so it obeys the same rules.

## What goes where (for the move to IT)
- **Repository (files):** pages, kit, help, the site book, SQL files, tests. No data.
- **Database:** what people enter and what must be checked per person: accounts, rights, shares, rows, shortcuts, settings.
- Supabase-specific places are marked `SUPABASE:` in `db/`; nothing else depends on it.
