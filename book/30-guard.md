# The guard: checks before and while a tool is live

The sealed frame is the wall. The guard is the alarm in front of it: it reads every page before it can go live, holds back code that hides what it does until IT has read it, and stops a live tool that harms the data. It does not make the frame less needed, and nothing in it loosens the frame.

=> Upload | The database checks the page | Preview | IT, if held | Live | Watched

:::walls
The sealed frame | The wall. Whatever got past every check still has no network, no session, no storage, no way out
The guard while live | The database counts what each person does in each tool; the shell watches each screen
The guard before live | The database checks every page from its own text; a refused page never goes live
:::

## Before a page goes live
- The builder checks the page in the person's browser and says at once what to fix. That check only helps: it could be skipped.
- **The database checks it again itself.** The page's text goes to the database, which first proves that it is the stored file: the same SHA-256 fingerprint and the same size as recorded at upload. Only then does it read it against 18 rules. Since the site runs a page only when its fingerprint matches as well, the page that was checked is the page that runs.
- **Refused:** the page calls a server, a beacon or WebRTC, starts a worker, loads more code, keeps data in the browser, holds a frame or plug-in, changes where it points or the rules it runs under, loads scripts or links from elsewhere, reaches for the page around the tool, or asks for a password. A refused page is never closed as a version and never goes live, whoever asks, also IT.
- **Held for IT:** the page hides what its code does: text turned into code (`eval`, `new Function`, text timers), text written as character numbers or long escape codes, long encoded blocks inside code, scripts written while it runs, invisible characters that change the order of text. It becomes the preview, so its managers can try it, and waits.
- **IT lets a held version through** after reading it, with one sentence that goes into the audit. Never a refused one. Never his own upload: a second IT admin does.
- **Nothing goes live unless it passed today's rules.** When the rules change, a version checked with older rules is checked again before it goes live, rolls back or comes back by Undo; the page does it by itself. IT has "Check them now" under Health for every live page at once. A live page that breaks a rule added later stays live and shows on Health: IT decides.

:::cards
Refused | Never live. The builder's fix request says what to change | warn
Held | The preview only, until an IT admin has read it | warn
Passed | Live when its manager presses Make live | ok
:::

## While a tool is live
- **The database counts.** Every change of every tool passes the same data service. There it counts, per person and per tool: more than 300 changes in one minute are refused as too fast; more than 100 deletions, or overwrites of other people's records, in 10 minutes **pause the tool for everyone**. Adding records is not counted: the space's quota counts it. IT sets both numbers.
- **Paused** means nobody opens the live tool or reaches its live data, its managers and IT included. The person sees why, in words. Its managers can still try the preview and roll back. **Only IT starts it again**, with a sentence. IT can also pause a tool by hand, with a reason people read.
- **Deleted records are kept 30 days.** A manager sees who deleted how many, never the records themselves, and puts back what one person deleted with one press, counted against the space's records.
- **The screen watches too.** The shell counts what a tool asks that the site does not allow: requests far too fast, requests the site does not know, refusals of the database again and again. Past a limit within one minute it cuts the tool's line on that screen for good, puts the tool away and says why. The audit gets one line, at most ten a person, tool and hour.
- **A screen's report pauses nothing.** Anybody with the tool could send one, so it is only a note for IT. What pauses a tool is only what the database counts itself.

## What the guard cannot do, said plainly
- A check reads text. Code written to look harmless (a name put together from pieces) can pass it. That is why the frame is the wall: the hostile-tool test puts its 37 attacks live **as if every check had missed them**, and every one is blocked.
- It does not keep old values of a changed record: undoing a change is the backup's work.
- Libraries from the shelf are put in by the shell at load, so the guard does not read them; IT checks each one when it adds it, and its fingerprint is tested.
- On GitHub Pages a browser cannot report the attempts its policy blocked. On IT's servers, with the policy sent as a header, every blocked attempt reaches IT's log.

## How it is proven
:::stats
18 | rules, one list in the database and the same in the builder
77 | pages and snippets read the same by both
163 | database cases of the guard
:::

- `tests/sql/guard_test.sql`: every rule, who may have a page checked, a refused page never live (also made ready behind the site's back), held and let through, his own upload, older rules, too fast, a pause by deletions and by overwrites, putting back, only IT starts again, a screen's report, delete with cleanup.
- `tests/guard-rules.mjs`: the database's list and the builder's list are the same, word for word, and answer the same.
- `tests/browser/guard.mjs`: the whole guard as people use it, at desktop and phone width.
- `tests/browser/phase3.mjs`: a manager who goes around the builder is stopped by the database; the hostile tool, put live as if every check had missed it, is still blocked, and the screen cuts its flood.

## Why this way
- **In the database, not in an Edge Function.** The check needs the page and a place the person cannot change. The database has both: it proves the text is the stored file and writes the result where no page reaches. No secret key, no second service.
- **Hold, not refuse, for hidden code.** Some honest pages use these forms; a person can read them in a minute. Refusing would send every such page back to the AI; holding sends it to the one who can judge.
- **Count in the data service, not in the tool.** The tool runs untrusted code: anything counted inside it can be switched off by it.
- **Only IT starts a paused tool.** If a manager could, a manager's own page could pause and restart itself without anyone else seeing it.

## Considered and not done
- An AI that reads every page: the site calls no AI (site setting), and an AI's verdict cannot be tested like a rule.
- A second person approving every Make live: planned after IT's approval (Where we are).
- Pausing a tool on a screen's report: it would let any member stop any tool.
