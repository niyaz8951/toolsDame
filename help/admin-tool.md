# Building and looking after a tool

A tool is one page that lives under the site's bar. The site gives it the look, the sign-in, the people and the database. You bring only what the tool does.

## Before the tool is live
Nobody but you (its managers and the space admins) can open it. People who have the tool see "being prepared". Take your time: nothing is public until you press Make live.

## How to build it
Under **Build this tool** choose one of two ways. The site shows one step at a time.

**Start from nothing**
1. Say in your own words what the tool should do.
2. Should it keep what people enter? If yes, say who sees the records: the whole team, only the person who saved it, or everyone reads and managers change.
3. Does it work with files? Excel and CSV can be ticked. Word and PDF are not on the site yet.
4. Check your answers, press **Download the AI instructions**, drop the file into the approved AI and send it.
5. Bring the AI's page back: choose the file (or paste the code).

**I have an HTML page**
1. Choose your file.
2. If it fits, go on to the upload. If not, the site says so in one red line, and gives three steps: **Download the AI instructions** (your page and every rule are inside), give the file to the AI, and drop the AI's new page right there. It is checked again at once. The points the site found are under **What the site found**, for those who want to read them.

Then **Upload**, press **Open the preview** and try it, and press **Make live** twice.

## The guide inside the page
The AI writes the usage guide into the page itself. At the upload the site puts it under **Guide**, so people see it behind the information button (i). A guide you wrote yourself is never replaced without your press: **Use the page's guide**.

## What to upload
- One file, `index.html`, is the normal case. Any file name is accepted.
- Several files (pages, pictures, style sheets, scripts) can be chosen together or as one zip; the site packs them.
- No real names, prices or customer data go into the AI.

## What a tool may not do (the site refuses these)
- Load anything from the internet or call a server.
- Have a design of its own: its own header, sign-in, fonts, colours, pop-up boxes, or more than a few lines of styles (3000 characters). The look belongs to the site.
- Keep data anywhere but in this site's tables: no browser storage, no call to a server.
- Use background workers.
- Ask for a password.

## If the tool saves data
- The data goes into this site's database. Nobody writes SQL.
- It works like any app: people see their saved records in a list, open one with all its values, change it and save it again. The site refuses a page that only adds records nobody can open again.
- The page lists the tables and columns it needs. After the check a window shows you that list. You can add more columns there. Nothing is made until you press **Create in the database and go on**.
- A column you add is shown by itself in a page that draws its form from its list of tables. Any other page must be told; the site writes that message for you.
- Every table has a sharing rule: **team** (everyone with the tool sees all rows), **private** (each person sees only his own), **reference** (everyone reads, only managers change).
- The preview has its own empty copy of each table, so trying things never touches real rows.
- Under **Data** each table is drawn like a sheet: one column per thing that is saved, its kind under its name, and two made-up rows in grey. Saved rows are never shown there.
- **+ Column** at the end of a table adds a column. The **x** next to a column's name removes it after you type its name; what was saved in that column is gone for good, the rows stay.
- After adding or removing, press **Copy the request for the AI** and bring back the new page: a page that still uses a removed column cannot save until it is updated.

## After it is live
- **Usage guide**: write the steps people get behind the information button in the tool.
- **Access**: give or take a level per person: read, contribute (add rows), edit (change anyone's rows), approve (also delete).
- **Versions**: every upload is kept. Roll back brings an older one back at once.
- **Audit**: who did what on this tool.
