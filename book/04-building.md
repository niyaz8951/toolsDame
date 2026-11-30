# Building a tool

A tool is one page. The site gives it the look, the bar, the sign-in, the people and the database. The builder brings only what the tool does.

:::chain
Describe | What the tool should do, in his own words
Starter kit | One text for the approved AI
Paste the answer | The site only reads it
Check | Plain words, and a complete fix request
Preview | Only managers see it
Make live | Two presses
:::

## Step by step
1. The space admin creates the tile: a name, an id, a colour, who gets it.
2. On the tool's admin page the builder chooses **one of two ways**: build a new page, or bring a page he already has.
3. **Start from nothing**: four short questions, one per screen: what the tool does; whether it keeps what people enter (and if so, who sees the records); which files it works with. Then his answers in one look.
4. He presses **Download the AI instructions** and drops the file into the approved AI. The file holds the rules of the site, the building blocks, a starting page (for a tool that keeps records, a complete working one), the usage guide to put in the page, and his description.
5. He brings the AI's page back. The site **checks** it. If it fits: one green line. If not, one red line ("not compatible with this site yet") and three steps: download the AI instructions for the fix (the points, every rule, the database rules and the page itself), give them to the AI, drop the new page right there. **I have an HTML page** starts at this step.
6. He uploads. The upload becomes the **preview**: only managers see it. He tries it.
7. He presses **Make live** twice. Now everyone with the tool gets it.

The site shows one step at a time. The next step appears only when this one is done.

## What the check looks for
- Anything loaded from the internet, or a call to a server.
- Its own header, sign-in, fonts or colours.
- Browser storage, background workers, a password box.
- A table the page uses but does not describe.

## Versions
- Every upload is a new version and is never changed afterwards.
- **Roll back** brings an older version back at once.
- A stored page runs only if its fingerprint still equals the one recorded at upload.

## Helping the people who use it
- **Usage guide**: the manager writes a few steps. People get them behind the information button of the tool. With no guide written, the site writes a short one itself.
- Until a tool is live, its information button carries a red dot and explains everything about building.

## What a builder never needs
> No repository, no hosting, no SQL, no key, no IT ticket. And no real names, prices or customer data go into the AI: the kit contains only the site's public rules and the builder's own description.
