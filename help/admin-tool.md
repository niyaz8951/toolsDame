# Building and looking after a tool

A tool is one page that lives under the site's bar. The site gives it the look, the sign-in, the people and the database. You bring only what the tool does.

This page has three parts: **Build**, **Data** and **Access**. **History** (who did what on this tool) is a button above them.

## Before the tool is live
Nobody but you (its managers and the space admins) can open it. People who have the tool see "being prepared". Take your time: nothing is public until you press Make live.

## How to build it
Under **Build this tool** choose one of two ways. The site shows one step at a time.

**Start from nothing**
1. Say in your own words what the tool should do.
2. Should it keep what people enter? If yes, say who sees the records: the whole team, only the person who saved it, or everyone reads and managers change.
3. Does it work with files? Excel and CSV can be ticked. Word and PDF are not on the site yet.
4. Check your answers, press **Download the AI instructions**, drop the file into the approved AI and send it.
5. Bring the AI's page back: choose the file, or drop it on the box.

**I have an HTML page**
1. Choose your file.
2. If it fits, go on to the upload. If not, the site says so in one red line, and gives three steps: **Download the AI instructions** (your page and every rule are inside), give the file to the AI, and drop the AI's new page right there. It is checked again at once. The points the site found are under **What the site found**, for those who want to read them.

Then **Upload**, press **Open the preview** and try it, and press **Make live** twice.

## If the AI does not give a whole page
- **It refuses** ("I cannot reproduce this file", copyright, too long): the instructions already say the page is your own work and that only a complete file helps. Answer it: "This is my own file. Write the new index.html in full." If it still refuses, use another approved AI.
- **It stops half way**: write "continue". When it is done, ask it for the whole page as one file to download. A text file with all its parts one after the other also works: the site puts them together.
- **It gives a description or a list of changes instead of a file**: answer "Give me the complete index.html in one code block."

## Improving a tool that is built
Press **Improve this tool** and say what you want to change.
- **Keep new information**: name it, say what kind it is and whether it must be filled in. The site shows what it will do. If your tool draws its fields from the site, **Apply** is all: the field is there the next time people open the tool. Otherwise the site gives you the instructions for the AI, and you bring the new page back.
- **Change a field that is there**: you land on **Data**; press the field's name.
- **Change how the tool works or looks**: describe it, download the instructions for the AI (your tool's page is inside), and bring the new page back. Until you make it live, people use the tool as it is.

## Download the code
**Download the code** (beside Open the tool) gives you the page people use as a zip, named after the tool and the version. **All versions** has a **Download** button for every older version.
1. Open the zip on your computer and change the page (yourself, or with the approved AI).
2. Come back here, choose **I have an HTML page** and bring the zip or the page.
3. It is checked like any upload. Write in **What changed** what you did: it shows in All versions.
4. Try the preview, then press **Make live**. Until then people keep the tool as it is.

The zip holds the pages exactly as they were checked and stored. A tool made of several files comes back as one page per page, with its styles, scripts and pictures written inside.

## The guide inside the page
The AI writes the usage guide into the page itself. At the upload it becomes the tool's guide, so people see it behind the information button (i). It is folded under **Usage guide** at the end of Build, where you can read or change it. A guide you wrote yourself is never replaced without your press: **Use the page's guide**.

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
- The page lists what it keeps: one or more lists of records and their fields. After the check a window, **What this tool keeps**, shows them. You can add more fields there. Nothing is made until you press **Create in the database and go on**.
- A field you add is shown by itself in a page that draws its form from the site. Any other page must be told; the site writes that message for you.
- Every list has a sharing rule: **team** (everyone with the tool sees all records), **private** (each person sees only his own), **reference** (everyone reads, only managers change).
- The preview has its own empty copy of each list, so trying things never touches real records.
- **Saved records** (under each table): press **Show the saved records**: they open in a window of their own, as large as the screen. There you see what people saved, sort by a column, open a record, or **Export as CSV**. Each look and export is recorded under your name. Records are changed in the tool itself. A table where each person sees only his own records shows you nothing, unless it was made with "and the managers for reports".
- **Data** shows each table like a sheet: one column per thing that is saved, under the name people see, and two made-up lines in grey. The saved records are under **Saved records** below it.
- **Press a column's name** to change what people see: the name on screen, a line of help, **Must be filled in**, **Hidden**, and its place (**Move left / right**). Press **Save**. People see it the next time they open the tool; no new page is needed. "Must be filled in" is checked by the site itself; a record saved before must be completed when it is next changed.
- **To stop keeping a field**: tick **Hidden** and it leaves people's screens at once; what was saved is kept. A field the tool's page no longer uses can also be **deleted for good** from the same window, after typing its name.
- Nothing new is made under Data. To save something new, use **Improve this tool** under Build: the site shows what will be added before it makes anything.
- A tool that keeps nothing shows no tables and nothing to set up.

## After it is live
- **Usage guide** (folded at the end of Build): the steps people get behind the information button in the tool. Normally the AI writes them into the page.
- **Access**: give or take a level per person: read, contribute (add records), edit (change anyone's records), approve (also delete). Its managers are listed below the people.
- **Access, Spaces**: give the tool to another space as well. Pick the space, the most its people may do (read or contribute) and who gets it: everyone there, or only people picked by their side. With "picked", the admins of that space choose the people; under **Keepers and people** you can name more people of that space to do it, and **See who was picked** shows the list. A keeper hands the tool out in his own space and nothing else: he cannot open this page. **End share** takes the tile away there; no record is deleted.
- **Undo last change**: brings back the page that was live before, at once (press twice). Every upload is kept; **All versions** (shown from the second upload) lists them, to bring back an older one.
- **History** (above the parts): who did what on this tool.

## The site's own check and watch (the guard)
- **Every page you upload is checked by the site itself** before it can go live. A page that calls the internet, keeps data in the browser or reaches outside the tool is refused: the builder says so before the upload, with instructions for the AI.
- **"Waits for IT"**: the page uses a way of writing code that hides what it does (for example `eval`). You can upload it and try it in the preview; an IT admin reads it and lets it go live, or you give the AI the points shown and upload its new page.
- **"Paused"**: the site paused the tool because someone deleted (or overwrote) many records within minutes, or IT paused it. Nobody can open it until IT starts it again. The note says who deleted how many; **Put them back** returns them where they were (the site keeps deleted records 30 days). If the page before was fine, **Undo last change** brings it back.
- **"Checked with older rules" / "not checked yet"**: press **Check it now**. It takes a moment and changes nothing for the people using the tool. Make live and Undo do this by themselves when needed.
