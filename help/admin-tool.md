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

## If the AI does not give a whole page
- **It refuses** ("I cannot reproduce this file", copyright, too long): the instructions already say the page is your own work and that only a complete file helps. Answer it: "This is my own file. Write the new index.html in full." If it still refuses, use another approved AI.
- **It stops half way**: write "continue". When it is done, use **Paste the code instead** and paste all parts one after the other; the site puts them together.
- **It gives a description or a list of changes instead of a file**: answer "Give me the complete index.html in one code block."

## Improving a tool that is built
Press **Improve this tool** and say what you want to change.
- **Keep new information**: name it, say what kind it is and whether it must be filled in. The site shows what it will do. If your tool draws its fields from the site, **Apply** is all: the field is there the next time people open the tool. Otherwise the site gives you the instructions for the AI, and you bring the new page back.
- **Change a field that is there**: you land on **Data**, where Fields, rename and retire are.
- **Change how the tool works or looks**: describe it, download the instructions for the AI (your tool's page is inside), and bring the new page back. Until you make it live, people use the tool as it is.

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
- **Saved records** (under each table): press **Show the saved records**: they open in a window of their own, as large as the screen. There you see what people saved, sort by a column, open a record, or **Export as CSV**. Each look and export is recorded under your name. Records are changed in the tool itself. A table where each person sees only his own records shows you nothing, unless it was made with "and the managers for reports".
- **Data** is for looking. Each table is drawn like a sheet: one column per thing that is saved, its kind under its name, and two made-up lines in grey. The saved records are under **Saved records** below it.
- Nothing is made under Data. Tables and columns come from the tool's page: to keep something new, bring a page that uses it under **Build**.
- Each column says **Used** or **Not used** by the live page. A field or table the live page does not use can be **retired**: tools stop showing it, what was saved is kept, and **Bring back** restores it. What the live page uses cannot be retired: first make a version live that no longer uses it.
- **Rename in the database** (on a field's line under Fields) changes the field's real name. Every value stays, and the field keeps answering to its old name, so the tool goes on working. To change only what people read, use **Name on screen** instead. **Give up the old name** once the live page uses the new one.
- Only what is retired can be **deleted for good**, after typing its name. Then it cannot come back, and an older version that needs it can no longer be made live.
- Rolling back to an older version brings back by itself the retired fields that version needs.
- A tool that keeps nothing shows no tables and nothing to set up.
- **Fields** (under each table): change a field's name on screen, add a line of help, move it up or down, tick **Must be filled in** or **Hidden**, change the choices of a list. Press **Save the fields**. People see it the next time they open the tool; no new page is needed. "Must be filled in" is checked by the site itself. A record saved before stays; it must be completed when it is next changed.

## After it is live
- **Usage guide**: write the steps people get behind the information button in the tool.
- **Access**: give or take a level per person: read, contribute (add rows), edit (change anyone's rows), approve (also delete).
- **Access > Spaces**: give the tool to another space as well. Pick the space, the most its people may do (read or contribute) and who gets it: everyone there, or only people picked by their side. With "picked", the admins of that space choose the people; under **Keepers and people** you can name more people of that space to do it, and **See who was picked** shows the list. A keeper hands the tool out in his own space and nothing else: he cannot open this page. **End share** takes the tile away there; no record is deleted.
- **Versions**: every upload is kept. Roll back brings an older one back at once.
- **Audit**: who did what on this tool.
