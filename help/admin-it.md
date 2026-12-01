# IT admin

**Health** is the first part: the whole site at a glance. One line on top says whether all is well. "To look at" lists what needs you, in words, each with **Open** to the place where it is put right. "The spaces" shows every space with its state; **Open** leads to that space's own health. It shows counts and states only; no saved record is read for it. Press **Check again** after you changed something.

The page has four parts: **Health**, **People**, **Spaces**, **Settings**. Above them: **Site book** and **History**.

1. **People.** People who asked for access wait at the top, with their number on the tab; approve only people you know and check the email address. **New user**: write a username, a display name and a temporary password (or press Generate), and tell the person both by voice. At the first sign-in the site asks for a new password; nothing opens before that. No email is needed. "Or add by work email" approves an email address in advance: that person signs up himself and is in at once. Below, one line per person: press **Open** to see the account (last sign-in, what he can open, his details) and, only there, correct the details, reset a password, switch a leaver off (he loses everything at his next click) or make someone IT admin. Another IT admin changes your own account.
2. **Spaces.** Press **Add a space**: give it a name, an id (permanent, never used again) and its first admin. That admin then makes the tools. Each space is a tile with what it uses. Press a tile: there, and only there, you change its admins, its room, switch it off or delete it.
   - **Room** is how much a space may save: records in the whole space, tools in the space, lists of records in one tool, fields in one list. "Change its limits" gives the space limits of its own, or puts it back on the default.
   - A tile marked **Asks for more room** comes first and the Spaces tab counts it: open it, change the numbers if you want to give less or more, then **Grant** or **Decline** (twice). Declining needs a note; the admin reads it.
3. **Settings.** The AI prompt button; who may ask for access (the work email domains); and the room every space gets (**Change the default**).
4. **History** (above the parts). Who did what, when, on the whole site. Nothing in it can be changed or deleted.
5. **Site book** (above the parts). The whole site explained for IT and for a review, with a five-minute presentation.

## Reset a forgotten password
1. Be sure who is asking: call the person back on a number you know.
2. People, **Open** on the person, **Generate**, then **Reset password** twice.
3. Tell the person the temporary password by voice. It is shown only until you close the window, and counts for 7 days.
4. The person is signed out everywhere, signs in with it, types it once more and chooses a new password. Nothing opens before that.

## The guard
- **A version waits for you** (Health): open the tool's page, read what the site found and try the preview. If the code only does what the tool says, write in one sentence what you looked at and press **Let version N go live**. You cannot let your own upload through: another IT admin does.
- **A tool is paused** (Health, in red): its page says why and who deleted how many records; the manager can put them back. Write in one sentence what you looked at, then **Start the tool again**. **Pause this tool** on any tool's page pauses it by hand, with the reason people will read.
- **Stopped on a screen**: a tool asked for things the site does not allow, again and again; it was stopped on that person's screen. It pauses nothing. Its History says who and why.
- **Check them now** (Health): checks every live page against today's rules, after an upgrade or new rules. A page that breaks a new rule stays live: you decide whether to pause it.
- **Settings, The guard**: how many changes one person may make in one tool in a minute, and how many deletions in 10 minutes pause a tool.

## Good to know
- A full space still reads, changes and deletes; only new records are refused. A limit below what a space already uses deletes nothing.
- A "Back to ..." button takes you to the page you came from, on the tab you left it on.
- As IT admin you can open every space and every tool and act as their admin, without naming yourself. Everything you change is in the history under your name, and so is every time you open a tool you are not named in. Private records stay with their owner, also for you.
- A person added here still has to prove the email address is his (the confirmation email), unless that was switched off in the sign-in service.

Site rules: `docs/BEDROCK.md`. Security rules: `docs/SECURITY.md`.
