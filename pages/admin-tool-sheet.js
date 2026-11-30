/*
 * pages/admin-tool-sheet.js - the Data part of a tool's admin page: each table
 * of the tool drawn like a sheet, in the words people see (F-91W review,
 * 2026-11-30): no field ids, no kinds, no letters. Press a column's name for
 * its window: name on screen, help line, must be filled in, hidden, place.
 * Nothing is made here: tables and columns come from the page a tool is built
 * with (review R1). A field the page people use cannot be deleted; one it does
 * not use can, after its name is typed (retire, then delete for good, R3).
 * Renaming in the database (R4) stays in the database for older pages; this
 * page no longer offers it: the name on screen is what people read.
 * Serves: contract 5 (Data). Part of admin/tool.html, loaded before
 * pages/admin-tool.js, which calls init() once and then showTables() and
 * dataForm(). Must not change: saved rows are never read or shown here (the
 * grid is drawn from the column list alone); every change goes through the
 * dame_table_* functions, which check the person's level again.
 */
(function () {
  'use strict';

  var api = window.DameApi;
  var ui = window.DameShell;
  // Given by the page: { space, tool, act, load, copy, tables(), setTables(list), typeWords }.
  var c = null;

  function $(id) { return document.getElementById(id); }

  // ---- each table drawn like a sheet: a column per field, two made-up example rows.
  // The sheet is built from the column list alone; saved records open only on request.

  var SHARING_WORDS = { team: 'Team: everyone with the tool sees all rows', private: 'Private: each person sees only his own rows',
    reference: 'Reference: everyone reads, only managers change' };
  var SHARING_SHORT = { team: 'The whole team', 'private': 'Each person his own', reference: 'Everyone reads, managers change' };
  // What the page people use declares: { version, live: true|false, tables: { name: { column: true } } }, or null (no page yet, or it could not be read).
  var used = null;

  // Reads the list of tables out of the page that is live (or, before the first go-live, the preview).
  // Only the list is read; the page is not run. A page that cannot be read leaves every mark out.
  async function readUsed(live, preview) {
    var version = live !== null && live !== undefined ? live : preview;
    // What was read before stays until the new reading is there: the page is reloaded after every change,
    // and "does the tool draw its fields from the site" must not flicker to "no" meanwhile.
    if (version === null || version === undefined) { used = null; drawTables(); return; }
    if (used && used.version !== version) { used = null; }
    try {
      var bytes = await api.fileBytes(c.space + '/' + c.tool + '/' + version + '/index.html');
      var text = new TextDecoder().decode(bytes);
      var found = { version: version, live: live !== null && live !== undefined, tables: {} };
      var block = /<script\b[^>]*\bid=["']dame-tables["'][^>]*>([\s\S]*?)<\/script>/i.exec(text);
      if (block) {
        var declared = (JSON.parse(block[1]) || {}).tables || {};
        Object.keys(declared).forEach(function (name) {
          found.tables[name] = {};
          Object.keys((declared[name] && declared[name].columns) || {}).forEach(function (col) { found.tables[name][col] = true; });
        });
      }
      // A table the code names without listing it: the table counts as used, its columns are not known.
      text.replace(/\bDame\s*\.\s*table\s*\(\s*(['"])([a-z][a-z0-9_]{1,40})\1/g, function (all, q, name) {
        if (!found.tables[name]) { found.tables[name] = null; }
        return all;
      });
      // Does the page draw its fields from the site? Then label, hidden, required and order show without a new page.
      found.follows = /\bDame\s*\.\s*fields\s*\(/.test(text);
      used = found;
    } catch (e) { used = null; }
    drawTables();
  }

  function tableUsed(name) { return !!used && Object.prototype.hasOwnProperty.call(used.tables, name); }
  // true, false, or null when the page does not say (it names the table but lists no columns).
  // was: the name the column had before it was renamed; a page that still says so uses it too.
  function columnUsed(table, column, was) {
    if (!tableUsed(table)) { return false; }
    return used.tables[table] === null ? null : !!(used.tables[table][column] || (was && used.tables[table][was]));
  }

  function plainDay(addDays) {
    var d = new Date();
    d.setDate(d.getDate() + addDays);
    return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });
  }

  // A made-up value for row 1 or 2 of a column, by its type. Never a saved value.
  function example(c, row) {
    switch (c.type) {
      case 'number': return row ? '3.5' : '12';
      case 'date': return plainDay(row ? 7 : 0);
      case 'bool': return row ? 'No' : 'Yes';
      case 'choice': return (c.choices && c.choices[Math.min(row, c.choices.length - 1)]) || 'one of the list';
      case 'person': return row ? 'A colleague' : 'You';
      case 'longtext': return row ? 'Another longer note' : 'A longer note, many lines';
      case 'json': return '{ ... }';
      default: return row ? 'More text' : 'Some text';
    }
  }

  function plainLabel(name) {
    var text = String(name).replace(/_/g, ' ');
    return text.charAt(0).toUpperCase() + text.slice(1);
  }
  function colLabel(col) { return col.label || plainLabel(col.name); }
  function tableLabel(t) { return plainLabel(t.name); }

  // The sheet: one column per field, headed by the name people see; two made-up example rows.
  // Each head is a button that opens the field's window. o.onOpen(col).
  function grid(o) {
    var wrap = ui.el('div', 'hub-grid-wrap');
    var table = ui.el('table', 'hub-grid');
    table.setAttribute('aria-label', o.label);
    var head = ui.el('thead');
    var names = ui.el('tr', 'hub-grid-names');
    o.columns.forEach(function (col) {
      var th = ui.el('th', col.hidden ? 'is-hidden' : '');
      th.scope = 'col';
      var b = ui.el('button', 'hub-grid-head', colLabel(col));
      b.type = 'button';
      b.setAttribute('data-field', col.name);
      b.setAttribute('aria-label', 'Settings of the field ' + colLabel(col));
      b.addEventListener('click', function () { o.onOpen(col); });
      th.appendChild(b);
      var marks = [];
      if (col.required) { marks.push('Must be filled in'); }
      if (col.hidden) { marks.push('Hidden'); }
      if (marks.length) { th.appendChild(ui.el('div', 'hub-grid-mark', marks.join(' · '))); }
      names.appendChild(th);
    });
    head.appendChild(names);
    table.appendChild(head);
    var body = ui.el('tbody');
    [0, 1].forEach(function (row) {
      var tr = ui.el('tr');
      o.columns.forEach(function (col) { tr.appendChild(ui.el('td', col.hidden ? 'is-hidden' : '', example(col, row))); });
      body.appendChild(tr);
    });
    table.appendChild(body);
    wrap.appendChild(table);
    return wrap;
  }

  function live(t) { return t.columns.filter(function (col) { return !col.retired; }); }
  function retired(t) { return t.columns.filter(function (col) { return !!col.retired; }); }

  // A field may be deleted only when the page people use does not need it, and never the last one.
  function canDelete(t, col) { return !!used && columnUsed(t.name, col.name, col.was) === false && live(t).length > 1; }

  // The window of one field: how it is called and shown, its place, and (when allowed) delete for good.
  var fieldWin = null;
  function openField(t, col) {
    if (fieldWin) { fieldWin.drop(); fieldWin = null; }
    var cols = live(t);
    var rows = cols.map(function (x) {
      return { name: x.name, label: x.label || '', help: x.help || '', hidden: !!x.hidden, required: !!x.required,
        choices: x.choices ? x.choices.join(', ') : null };
    });
    var me = rows.filter(function (r) { return r.name === col.name; })[0];
    fieldWin = ui.dialog({ id: 'field-win', small: true, label: 'The field ' + colLabel(col),
      onClose: function () { if (fieldWin) { fieldWin.drop(); fieldWin = null; } } });
    var b = fieldWin.body;
    b.appendChild(ui.el('h2', null, colLabel(col)));
    var label = ui.textField(b, 'Name on screen', { max: 60, value: me.label });
    label.placeholder = plainLabel(col.name);
    var help = ui.textField(b, 'Line of help under it (optional)', { max: 200, value: me.help });
    var choices = null;
    if (me.choices !== null) { choices = ui.textField(b, 'The choices, with commas', { max: 3000, value: me.choices }); }
    var ticks = ui.el('div', 'dame-row');
    var boxes = {};
    [['required', 'Must be filled in'], ['hidden', 'Hidden']].forEach(function (k) {
      var lab = ui.el('label', 'hub-check');
      var box = ui.el('input');
      box.type = 'checkbox';
      box.checked = me[k[0]];
      boxes[k[0]] = box;
      // Hidden and required exclude each other: nobody could fill in a hidden field.
      box.addEventListener('change', function () { if (box.checked) { boxes[k[0] === 'required' ? 'hidden' : 'required'].checked = false; } });
      lab.appendChild(box);
      lab.appendChild(document.createTextNode(' ' + k[1]));
      ticks.appendChild(lab);
    });
    b.appendChild(ticks);
    // Its place among the columns.
    var at = rows.indexOf(me);
    var place = ui.el('div', 'dame-row hub-fieldplace');
    var where = ui.el('span', 'dame-muted');
    var left = ui.el('button', 'dame-btn hub-small', 'Move left');
    var right = ui.el('button', 'dame-btn hub-small', 'Move right');
    left.type = 'button';
    right.type = 'button';
    function showPlace() {
      where.textContent = 'Column ' + (at + 1) + ' of ' + rows.length;
      left.disabled = at === 0;
      right.disabled = at === rows.length - 1;
    }
    left.addEventListener('click', function () { rows.splice(at - 1, 0, rows.splice(at, 1)[0]); at -= 1; showPlace(); });
    right.addEventListener('click', function () { rows.splice(at + 1, 0, rows.splice(at, 1)[0]); at += 1; showPlace(); });
    showPlace();
    place.appendChild(left);
    place.appendChild(right);
    place.appendChild(where);
    b.appendChild(place);
    if (used && tableUsed(t.name) && !used.follows) {
      b.appendChild(ui.el('p', 'dame-hint', 'This tool\'s page shows its own names and order; "Must be filled in" works at once. See the note above the table to make the page follow these settings.'));
    }
    var save = ui.el('button', 'dame-btn dame-btn-primary', 'Save');
    save.type = 'button';
    save.addEventListener('click', function () {
      me.label = label.value;
      me.help = help.value;
      me.required = boxes.required.checked;
      me.hidden = boxes.hidden.checked;
      if (choices) { me.choices = choices.value; }
      var shown = me.label || plainLabel(me.name);
      fieldWin.drop(); fieldWin = null;
      c.act('dame_table_fields_set', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_fields: rows.map(function (r) {
        var f = { name: r.name, label: r.label, help: r.help, hidden: r.hidden, required: r.required };
        if (r.choices !== null) { f.choices = r.choices.split(',').map(function (x) { return x.trim(); }).filter(Boolean); }
        return f;
      }) }, 'Saved: ' + shown + '. People see it the next time they open the tool.');
    });
    fieldWin.foot.insertBefore(save, fieldWin.close);
    // Delete for good: only what the page people use does not need, after its name is typed.
    var del = ui.el('div', 'hub-field-delete');
    if (canDelete(t, col)) {
      del.appendChild(ui.el('p', 'hub-sub', 'Delete this field'));
      del.appendChild(ui.el('p', 'dame-muted', 'The tool\'s page no longer uses it. Deleting takes it and everything saved in it away for good. To be sure, type its name.'));
      del.appendChild(ui.typedDelete(colLabel(col), 'Delete for good', async function () {
        var w = fieldWin;
        try {
          await api.rpc('dame_table_retire_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: col.name });
          await api.rpc('dame_table_drop_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: col.name, p_confirm: col.name });
        } catch (err) {
          if (fieldWin === w && w) { ui.sayError(w.msg, err); }
          await c.load().catch(function () {});
          return;
        }
        if (fieldWin) { fieldWin.drop(); fieldWin = null; }
        await c.load().catch(function () {});
        ui.say($('msg'), colLabel(col) + ' is deleted, with what was saved in it.', 'ok');
      }));
    } else {
      del.appendChild(ui.el('p', 'dame-muted', used && columnUsed(t.name, col.name, col.was) !== false
        ? 'The tool\'s page uses this field, so it cannot be deleted. Tick Hidden to take it off people\'s screens.'
        : 'To delete a field, first bring a page under Build that no longer uses it.'));
    }
    b.appendChild(del);
    label.focus();
  }

  // A table the page people use no longer needs was taken out: its records are kept until deleted for good.
  function retiredTable(t) {
    var box = ui.el('div', 'hub-block hub-retired');
    box.setAttribute('data-table', t.name);
    var title = ui.el('h3', null, tableLabel(t) + ' ');
    title.appendChild(ui.el('span', 'hub-pill', 'Taken out ' + ui.when(t.retired_at)));
    box.appendChild(title);
    box.appendChild(ui.el('p', 'dame-muted', 'The tool no longer uses this table. Its ' + t.rows + (t.rows === 1 ? ' record is' : ' records are') + ' kept until you delete it for good.'));
    box.appendChild(recordsBlock(t));
    var back = ui.el('button', 'dame-btn hub-small', 'Bring back');
    back.type = 'button';
    back.addEventListener('click', function () {
      back.disabled = true;
      c.act('dame_table_restore', { p_space: c.space, p_tool: c.tool, p_table: t.name }, tableLabel(t) + ' is back, with its records.');
    });
    box.appendChild(back);
    box.appendChild(ui.typedDelete(tableLabel(t), 'Delete for good, with its ' + t.rows + (t.rows === 1 ? ' record' : ' records'), function () {
      c.act('dame_table_drop', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_confirm: t.name }, tableLabel(t) + ' and its records are deleted.');
    }));
    return box;
  }

  function tableBlock(t, many) {
    if (t.retired_at) { return retiredTable(t); }
    var box = ui.el('div', 'hub-block');
    box.setAttribute('data-table', t.name);
    var inUse = tableUsed(t.name);
    var cols = live(t);
    if (many) { box.appendChild(ui.el('h3', null, tableLabel(t))); }
    var line = ui.el('p', 'dame-muted hub-grid-note', (t.rows === 1 ? '1 record saved' : t.rows + ' records saved') + '. ');
    var share = ui.el('span', 'hub-pill', SHARING_SHORT[t.sharing] || t.sharing);
    share.title = SHARING_WORDS[t.sharing] || '';
    line.appendChild(share);
    box.appendChild(line);
    // An older page shows its own names and order: say once how to make it follow the settings.
    if (used && inUse && !used.follows) {
      var older = ui.el('div', 'hub-msg hub-warn');
      older.appendChild(ui.el('p', null, 'This tool\'s page was built before these settings: it shows its own names and order. "Must be filled in" is checked all the same.'));
      var ask = ui.el('button', 'dame-btn hub-small', 'Copy the note for the AI');
      ask.type = 'button';
      ask.addEventListener('click', function () {
        c.copy('Change the index.html of this DAME tool so that it draws its fields from the site. At the start, after Dame.ready(), call `const fields = await Dame.fields(\'' + t.name + '\')`. It gives `[{ name, type, choices, label, help, hidden, required }]` in the order to show. Build the form, the columns of the list, the search and the download from that list: use `label` as the name on screen, show `help` under the field, leave out fields with `hidden: true`, and mark and check `required` ones before saving. Keep everything else as it is. Give me the complete index.html again, in one code block, still following every rule of the starter kit.',
          ask, 'Copied. Paste it into the AI, then upload its page under Build.');
      });
      older.appendChild(ask);
      box.appendChild(older);
    }
    box.appendChild(grid({ label: tableLabel(t), columns: cols, onOpen: function (col) { openField(t, col); } }));
    box.appendChild(ui.el('p', 'dame-hint', 'Press a column\'s name to change what people see: its name, a help line, must be filled in, hidden, its place. The grey lines are examples.'));

    // Fields taken out earlier (kept, unseen by tools) until brought back or deleted for good.
    var gone = retired(t);
    if (gone.length) {
      var fold = ui.el('details', 'hub-more hub-retired');
      fold.setAttribute('data-retired', t.name);
      fold.appendChild(ui.el('summary', 'dame-btn hub-small', 'Fields taken out (' + gone.length + ')'));
      var list = ui.el('div', 'hub-more-body');
      list.appendChild(ui.el('p', 'dame-muted', 'Tools do not see these. What was saved in them is kept until you delete them for good.'));
      gone.forEach(function (col) {
        var item = ui.el('div', 'hub-retired-line');
        item.setAttribute('data-column', col.name);
        item.appendChild(ui.el('p', null, colLabel(col)));
        var back = ui.el('button', 'dame-btn hub-small', 'Bring back');
        back.type = 'button';
        back.addEventListener('click', function () {
          back.disabled = true;
          c.act('dame_table_restore_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: col.name }, colLabel(col) + ' is back, with its values.');
        });
        item.appendChild(back);
        item.appendChild(ui.typedDelete(colLabel(col), 'Delete for good', function () {
          c.act('dame_table_drop_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: col.name, p_confirm: col.name },
            colLabel(col) + ' and what was saved in it are deleted.');
        }));
        list.appendChild(item);
      });
      fold.appendChild(list);
      box.appendChild(fold);
    }

    box.appendChild(recordsBlock(t));
    // A whole table is taken out only when the page people use does not name it.
    if (used && !inUse) {
      var rt = ui.el('button', 'dame-btn hub-small', 'Take this table out');
      rt.type = 'button';
      rt.setAttribute('data-retire', t.name);
      rt.addEventListener('click', function () {
        if (rt.textContent === 'Take this table out') { rt.textContent = 'Press again: its records are kept'; return; }
        rt.disabled = true;
        c.act('dame_table_retire', { p_space: c.space, p_tool: c.tool, p_table: t.name }, tableLabel(t) + ' is taken out. Its records are kept.');
      });
      box.appendChild(rt);
    }
    return box;
  }

  // ---- The saved records (2026-11-30). The people who look after a tool see the records of a table
  // and export them as CSV. Nothing is fetched until "Show" is pressed: every first look and every
  // export is written to the audit, so a look is a deliberate act. A table where each person sees
  // only his own records stays closed, unless it was made open to managers and people are told so.
  var PAGE = 50;
  var names = null;        // id -> name of the people who have this tool, for "a person" fields

  async function peopleNames() {
    if (names) { return names; }
    names = {};
    try { (await api.rpc('dame_tool_people', { p_space: c.space, p_tool: c.tool }) || []).forEach(function (p) { names[p.id] = p.name; }); }
    catch (e) { /* names stay ids */ }
    return names;
  }

  function fieldLabel(f) { return f.label || plainLabel(f.name); }

  // A value as a person reads it. who: id -> name.
  function shown(f, v, who) {
    if (v === null || v === undefined || v === '') { return ''; }
    if (f.type === 'bool') { return v ? 'Yes' : 'No'; }
    if (f.type === 'person') { return who[v] || 'Someone who left'; }
    if (f.type === 'json') { return jsonWords(v); }
    return String(v);
  }

  // A "structured data" value is often a small set of named values (the ticks of a checklist,
  // say): { "c1": true, "c2": false }. Such a value is a flat set: every value plain.
  function flat(v) {
    return !!v && typeof v === 'object' && !Array.isArray(v) && Object.keys(v).length <= 200 &&
      Object.keys(v).every(function (k) { return v[k] === null || typeof v[k] !== 'object'; });
  }
  function plainValue(x) { return x === true ? 'Yes' : x === false ? 'No' : (x === null || x === undefined) ? '' : String(x); }
  // ...read as words: "4 of 6 yes: c1 Yes, c2 Yes, c3 No". Anything else is shown as it is stored.
  function jsonWords(v) {
    if (!flat(v)) { return JSON.stringify(v); }
    var keys = Object.keys(v);
    var ticks = keys.filter(function (k) { return typeof v[k] === 'boolean'; });
    var head = ticks.length === keys.length && keys.length ? ticks.filter(function (k) { return v[k]; }).length + ' of ' + keys.length + ' yes: ' : '';
    return head + keys.map(function (k) { return k + ' ' + plainValue(v[k]); }).join(', ');
  }

  // One cell of a CSV file. A cell that a spreadsheet would run as a formula is made plain text.
  function csvCell(v) {
    v = String(v === null || v === undefined ? '' : v);
    if (/^[=+\-@\t\r]/.test(v)) { v = "'" + v; }
    return /[",\r\n]/.test(v) ? '"' + v.replace(/"/g, '""') + '"' : v;
  }

  function recordsBlock(t) {
    var box = ui.el('div', 'hub-records');
    box.setAttribute('data-records', t.name);
    var closed = t.sharing === 'private' && !t.report;
    box.appendChild(ui.el('p', 'hub-sub', 'Saved records'));

    if (t.sharing === 'private') {
      box.appendChild(ui.el('p', 'dame-muted', t.report
        ? 'Each person sees only his own records in the tool. The people who look after the tool can see and export all of them here, for reports. The tool tells people so.'
        : 'Each person sees only his own records. They are not shown to the people who look after the tool, and are not exported.'));
      var total = t.rows + t.preview_rows;
      var flip = ui.el('button', 'dame-btn hub-small', t.report ? 'Close these records to managers again' : 'Let managers see and export these records');
      flip.type = 'button';
      flip.setAttribute('data-report', t.name);
      if (!t.report && total > 0) {
        box.appendChild(ui.el('p', 'dame-muted', 'This cannot be opened now: ' + total + (total === 1 ? ' record was' : ' records were') + ' saved under the promise that only its owner sees it. A table is opened to managers when it is made: in the questions of "Start from nothing", or in a new version of the tool.'));
      } else {
        flip.addEventListener('click', function () {
          if (!/^Press again/.test(flip.textContent)) { flip.textContent = 'Press again: ' + (t.report ? 'close them' : 'managers will see every record'); return; }
          flip.disabled = true;
          c.act('dame_table_report_set', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_on: !t.report },
            t.report ? 'The records of ' + tableLabel(t) + ' are closed to managers again.' : 'The people who look after the tool can now see and export the records of ' + tableLabel(t) + '. The tool tells people so.');
        });
        box.appendChild(flip);
      }
    }
    if (closed) { return box; }

    var state = { rows: [], total: 0, fields: [], people: {}, sort: '-created_at', preview: false, find: '', open: false };
    var bar = ui.el('div', 'dame-row hub-records-bar');
    var show = ui.el('button', 'dame-btn hub-small', 'Show the saved records');
    show.type = 'button';
    var find = ui.el('input', 'dame-input');
    find.type = 'search';
    find.placeholder = 'Find in what is shown';
    find.setAttribute('aria-label', 'Find in the records shown of ' + tableLabel(t));
    find.hidden = true;
    var which = ui.el('button', 'dame-btn hub-small', 'Show the preview\'s test records');
    which.type = 'button';
    which.hidden = true;
    var exp = ui.el('button', 'dame-btn dame-btn-primary hub-small', 'Export as CSV');
    exp.type = 'button';
    exp.setAttribute('data-export', t.name);
    bar.appendChild(show);
    bar.appendChild(exp);
    box.appendChild(bar);
    box.appendChild(ui.el('p', 'dame-muted', 'Looking at the records and exporting them is written to the audit under your name.'));
    var count = ui.el('p', 'dame-muted');
    count.setAttribute('role', 'status');
    var wrap = ui.el('div', 'hub-grid-wrap');
    var more = ui.el('button', 'dame-btn hub-small', 'Show ' + PAGE + ' more');
    more.type = 'button';
    more.hidden = true;
    // The list opens in a window of its own that takes the whole screen: wide tables need the room.
    var win = null;
    var panel = ui.el('div', 'hub-records-panel');
    var winBar = ui.el('div', 'dame-row hub-records-bar');
    var exp2 = ui.el('button', 'dame-btn dame-btn-primary hub-small', 'Export as CSV');
    exp2.type = 'button';
    winBar.appendChild(find);
    winBar.appendChild(which);
    winBar.appendChild(exp2);
    panel.appendChild(winBar);
    panel.appendChild(count);
    panel.appendChild(wrap);
    panel.appendChild(more);
    function closeWin() {
      if (recordWin) { return; }            // the record on top closes first
      if (win) { win.drop(show); win = null; }
      state.open = false;
    }
    function openWin() {
      if (win) { return; }
      win = ui.dialog({ id: 'records-win', cls: 'hub-focus-full', label: 'Saved records of ' + tableLabel(t), onClose: closeWin, outside: false });
      win.body.appendChild(ui.el('h2', null, 'Saved records of ' + tableLabel(t)));
      win.body.appendChild(panel);
    }

    async function fetch(offset, limit, exporting) {
      return api.rpc('dame_data_rows', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_preview: state.preview,
        p_options: { sort: state.sort, offset: offset, limit: limit, export: !!exporting } });
    }

    function draw() {
      var who = Object.assign({}, names || {}, state.people);
      var needle = state.find.toLowerCase();
      var list = state.rows.filter(function (r) {
        return !needle || state.fields.some(function (f) { return shown(f, r[f.name], who).toLowerCase().indexOf(needle) >= 0; }) ||
          (who[r.owner] || '').toLowerCase().indexOf(needle) >= 0;
      });
      count.textContent = (state.preview ? 'Test records of the preview. ' : '') + (state.total === 0 ? 'No record saved yet.'
        : (needle ? list.length + ' found in the ' : 'Showing ') + state.rows.length + ' of ' + state.total + (state.total === 1 ? ' record' : ' records') +
          (needle ? ' shown' : '') + '. Press a column name to sort, a record to open it.');
      ui.clear(wrap);
      more.hidden = state.rows.length >= state.total;
      if (!state.total) { return; }
      var table = ui.el('table', 'hub-grid hub-records-grid');
      table.setAttribute('aria-label', 'Saved records of ' + tableLabel(t));
      var head = ui.el('tr', 'hub-grid-names');
      var cols = state.fields.map(function (f) { return [f.name, fieldLabel(f) + (f.hidden ? ' (hidden in the tool)' : '')]; })
        .concat([['owner', 'Added by'], ['created_at', 'Added'], ['updated_at', 'Last changed']]);
      cols.forEach(function (col) {
        var th = ui.el('th');
        th.scope = 'col';
        var sortable = col[0] !== 'owner' && !state.fields.some(function (f) { return f.name === col[0] && f.type === 'json'; });
        if (!sortable) { th.textContent = col[1]; head.appendChild(th); return; }
        var b = ui.el('button', 'hub-sortbtn', col[1] + (state.sort === col[0] ? ' ▲' : state.sort === '-' + col[0] ? ' ▼' : ''));
        b.type = 'button';
        b.setAttribute('aria-label', 'Sort by ' + col[1]);
        b.addEventListener('click', function () { state.sort = state.sort === col[0] ? '-' + col[0] : col[0]; load(); });
        th.appendChild(b);
        head.appendChild(th);
      });
      var thead = ui.el('thead');
      thead.appendChild(head);
      table.appendChild(thead);
      var body = ui.el('tbody');
      list.forEach(function (r) {
        var tr = ui.el('tr', 'hub-record');
        tr.tabIndex = 0;
        state.fields.forEach(function (f) {
          var text = shown(f, r[f.name], who);
          var td = ui.el('td', f.type === 'number' ? 'hub-num' : '', text.length > 90 ? text.slice(0, 87) + '...' : text);
          if (text.length > 90) { td.title = text.slice(0, 1000); }
          tr.appendChild(td);
        });
        tr.appendChild(ui.el('td', '', who[r.owner] || 'Someone who left'));
        tr.appendChild(ui.el('td', '', ui.when(r.created_at)));
        tr.appendChild(ui.el('td', '', ui.when(r.updated_at)));
        var open = function () { openRecord(t, state, r, who); };
        tr.addEventListener('click', open);
        tr.addEventListener('keydown', function (ev) { if (ev.key === 'Enter') { open(); } });
        body.appendChild(tr);
      });
      table.appendChild(body);
      wrap.appendChild(table);
    }

    async function load(append) {
      ui.say($('msg'), '');
      try {
        await peopleNames();
        var got = await fetch(append ? state.rows.length : 0, PAGE, false);
        state.total = got.total;
        state.fields = got.fields;
        Object.assign(state.people, got.people);
        state.rows = append ? state.rows.concat(got.rows) : got.rows;
        state.open = true;
        find.hidden = false;
        which.hidden = false;
        openWin();
        draw();
      } catch (err) {
        ui.sayError(win ? win.msg : $('msg'), err);
        if (!win) { $('msg').scrollIntoView({ block: 'nearest' }); }
      }
    }

    show.addEventListener('click', function () { load(false); });
    more.addEventListener('click', function () { load(true); });
    find.addEventListener('input', function () { state.find = find.value.trim(); draw(); });
    which.addEventListener('click', function () {
      state.preview = !state.preview;
      which.textContent = state.preview ? 'Show the real records' : 'Show the preview\'s test records';
      load(false);
    });
    exp2.addEventListener('click', function () { exp.click(); });
    exp.addEventListener('click', async function () {
      exp.disabled = true;
      ui.say($('msg'), '');
      try {
        var who = Object.assign({}, await peopleNames());
        var all = [];
        var fields = [];
        var totalNow = 0;
        // 1,000 records at a time, until all are here. Only the first page is written to the audit, as one export.
        do {
          var got = await fetch(all.length, 1000, true);
          fields = got.fields;
          totalNow = got.total;
          Object.assign(who, got.people);
          all = all.concat(got.rows);
          exp.textContent = 'Reading ' + all.length + ' of ' + totalNow;
        } while (all.length < totalNow && got.rows.length > 0);
        // A "structured data" field that holds a flat set of named values in every record (a checklist kept
        // in one field) is written as one column per named value, so the file can be worked with.
        var cols = [];
        fields.forEach(function (f) {
          var keys = [];
          var spread = f.type === 'json' && all.some(function (r) { return r[f.name] !== null && r[f.name] !== undefined; }) &&
            all.every(function (r) { return r[f.name] === null || r[f.name] === undefined || flat(r[f.name]); });
          if (spread) {
            all.forEach(function (r) { Object.keys(r[f.name] || {}).forEach(function (k) { if (keys.indexOf(k) < 0) { keys.push(k); } }); });
            keys.slice(0, 200).forEach(function (k) { cols.push({ head: fieldLabel(f) + ': ' + k, get: function (r) { return r[f.name] ? plainValue(r[f.name][k]) : ''; } }); });
          } else {
            cols.push({ head: fieldLabel(f), get: function (r) { return f.type === 'json' && r[f.name] !== null && r[f.name] !== undefined ? JSON.stringify(r[f.name]) : shown(f, r[f.name], who); } });
          }
        });
        var lines = [cols.map(function (col) { return csvCell(col.head); }).concat(['Added by', 'Added on', 'Last changed by', 'Last changed on', 'Record number']).join(',')];
        all.forEach(function (r) {
          lines.push(cols.map(function (col) { return csvCell(col.get(r)); })
            .concat([csvCell(who[r.owner] || ''), csvCell(String(r.created_at).slice(0, 19).replace('T', ' ')), csvCell(who[r.updated_by] || ''),
              csvCell(String(r.updated_at).slice(0, 19).replace('T', ' ')), csvCell(r.id)]).join(','));
        });
        var url = URL.createObjectURL(new Blob(['﻿' + lines.join('\r\n')], { type: 'text/csv' }));
        var a = ui.el('a');
        a.href = url;
        a.download = c.tool + '-' + t.name + (state.preview ? '-preview' : '') + '-' + new Date().toISOString().slice(0, 10) + '.csv';
        document.body.appendChild(a);
        a.click();
        a.remove();
        setTimeout(function () { URL.revokeObjectURL(url); }, 10000);
        ui.say($('msg'), all.length + (all.length === 1 ? ' record of ' : ' records of ') + tableLabel(t) + ' exported as CSV: ' + a.download + '. The export is in the audit under your name.', 'ok');
        if (win) { ui.say(win.msg, $('msg').textContent, 'ok'); }
      } catch (err) {
        ui.sayError(win ? win.msg : $('msg'), err);
      }
      exp.textContent = 'Export as CSV';
      exp.disabled = false;
      $('msg').scrollIntoView({ block: 'nearest' });
    });
    return box;
  }

  // One record with every value, who added it and who changed it last. To look at: records are changed in the tool.
  var recordWin = null;
  function openRecord(t, state, r, who) {
    if (recordWin) { recordWin.drop(); recordWin = null; }
    recordWin = ui.dialog({ id: 'record-win', label: 'A record of ' + tableLabel(t), onClose: function () { if (recordWin) { recordWin.drop(); recordWin = null; } } });
    var b = recordWin.body;
    b.appendChild(ui.el('h2', null, 'A record of ' + tableLabel(t)));
    var list = ui.el('ul', 'hub-list hub-facts');
    state.fields.forEach(function (f) {
      if (f.type === 'json' && flat(r[f.name]) && Object.keys(r[f.name]).length) {
        Object.keys(r[f.name]).forEach(function (k) { ui.fact(list, fieldLabel(f) + ': ' + k, plainValue(r[f.name][k]) || '(empty)'); });
        return;
      }
      ui.fact(list, fieldLabel(f), shown(f, r[f.name], who) || '(empty)');
    });
    ui.fact(list, 'Added by', (who[r.owner] || 'Someone who left') + ', ' + ui.when(r.created_at));
    ui.fact(list, 'Last changed by', (who[r.updated_by] || 'Someone who left') + ', ' + ui.when(r.updated_at));
    b.appendChild(list);
    b.appendChild(ui.el('p', 'dame-muted', 'Records are changed and deleted in the tool itself, where its own form and checks apply.'));
    recordWin.close.focus();
  }

  async function showTables() {
    c.setTables(await api.rpc('dame_tables_list', { p_space: c.space, p_tool: c.tool }) || []);
    drawTables();
  }

  // Draws the tables from the list already loaded.
  function drawTables() {
    if (!c) { return; }
    var box = ui.clear($('data-tables'));
    var list = c.tables();
    var many = list.filter(function (t) { return !t.retired_at; }).length > 1;
    list.forEach(function (t) { box.appendChild(tableBlock(t, many)); });
    $('data-empty').hidden = list.length > 0;
    $('data-text').hidden = !list.length;
    $('data-how').hidden = !list.length;
  }

  function dataForm() { /* nothing to wire: every button is made with its table */ }

  window.DameToolSheet = Object.freeze({
    init: function (context) { c = context; },
    showTables: showTables,
    readUsed: readUsed,
    // Does the page people use draw its fields from the site (Dame.fields)? Then a new field shows by itself.
    follows: function () { return !!(used && used.follows); },
    dataForm: dataForm
  });
})();
