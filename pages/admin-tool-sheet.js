/*
 * pages/admin-tool-sheet.js - the Data part of a tool's admin page: each table
 * of the tool drawn like a sheet, to look at. Nothing is made here: tables and
 * columns come from the page a tool is built with (review 2026-11-30, R1).
 * Each column says whether the live page uses it; only what the live page
 * does not use can be retired here (kept, hidden from tools, brought back at
 * will); only what is retired can be deleted for good (review step R3).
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

  var TYPES = [['text', 'Text (short)'], ['longtext', 'Text (long)'], ['number', 'Number'], ['date', 'Date'],
    ['bool', 'Yes or no'], ['choice', 'One of a list'], ['person', 'A person'], ['json', 'Structured data (json)']];

  // ---- each table drawn like a sheet: a column per field, two made-up example rows.
  // Saved rows are never read here: the grid is built from the column list alone.

  var SHARING_WORDS = { team: 'Team: everyone with the tool sees all rows', private: 'Private: each person sees only his own rows',
    reference: 'Reference: everyone reads, only managers change' };
  var SHARING_SHORT = { team: 'The whole team', 'private': 'Each person his own', reference: 'Everyone reads, managers change' };
  var STANDARD = [['id', 'Number of the row'], ['owner', 'Who added it'], ['created_at', 'When it was added'],
    ['updated_at', 'When it was last changed'], ['updated_by', 'Who changed it last']];
  var showStandard = false;   // the five columns the site fills, hidden until asked for
  var lastChange = null;      // { table, kind: 'removed', column } after a column was removed from the grid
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

  function letter(i) {
    var s = '';
    for (i += 1; i > 0; i = Math.floor((i - 1) / 26)) { s = String.fromCharCode(65 + (i - 1) % 26) + s; }
    return s;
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

  // The grid itself. o.columns: the table's own columns; o.onRemove(c) and o.onAdd(): buttons in the head (optional).
  function grid(o) {
    var wrap = ui.el('div', 'hub-grid-wrap');
    var table = ui.el('table', 'hub-grid');
    var cols = o.columns.map(function (c) { return { c: c, own: true }; });
    if (o.standard) { STANDARD.forEach(function (s) { cols.push({ c: { name: s[0], type: s[1] }, own: false }); }); }
    table.setAttribute('aria-label', o.label);

    var head = ui.el('thead');
    var letters = ui.el('tr', 'hub-grid-letters');
    letters.appendChild(ui.el('th', 'hub-grid-corner'));
    cols.forEach(function (x, i) { letters.appendChild(ui.el('th', x.own ? '' : 'is-site', letter(i))); });
    head.appendChild(letters);

    var names = ui.el('tr', 'hub-grid-names');
    names.appendChild(ui.el('th', 'hub-grid-corner'));
    cols.forEach(function (x) {
      var th = ui.el('th', x.own ? '' : 'is-site');
      th.scope = 'col';
      var top = ui.el('div', 'hub-grid-name');
      top.appendChild(ui.el('span', null, x.c.name));
      if (x.own && o.onRemove && (!o.canRemove || o.canRemove(x.c))) {
        var rm = ui.el('button', 'hub-grid-x', '×');
        rm.type = 'button';
        rm.title = 'Retire the field ' + x.c.name;
        rm.setAttribute('aria-label', 'Retire the field ' + x.c.name);
        if (o.removing === x.c.name) { rm.classList.add('is-on'); }
        rm.addEventListener('click', function () { o.onRemove(x.c); });
        top.appendChild(rm);
      }
      th.appendChild(top);
      var kind = x.own ? (c.typeWords[x.c.type] || x.c.type) : 'Filled by the site';
      var sub = ui.el('div', 'hub-grid-type', kind);
      if (x.c.type === 'choice' && x.c.choices) {
        sub.textContent = 'One of: ' + x.c.choices.join(', ');
        sub.title = sub.textContent;
      }
      if (!x.own) { sub.title = x.c.type; }
      th.appendChild(sub);
      if (x.own && o.mark) {
        var m = o.mark(x.c);
        if (m) { th.appendChild(ui.el('div', 'hub-grid-used' + (m[1] ? ' is-used' : ''), m[0])); }
      }
      names.appendChild(th);
    });
    head.appendChild(names);
    table.appendChild(head);

    var body = ui.el('tbody');
    [0, 1].forEach(function (row) {
      var tr = ui.el('tr');
      tr.appendChild(ui.el('th', 'hub-grid-corner', String(row + 1)));
      cols.forEach(function (x) {
        var v = x.own ? example(x.c, row)
          : x.c.name === 'id' ? (row ? 'e7d2...' : 'a41f...')
          : /_at$/.test(x.c.name) ? plainDay(0) : 'You';
        tr.appendChild(ui.el('td', x.own ? '' : 'is-site', v));
      });
      body.appendChild(tr);
    });
    table.appendChild(body);
    wrap.appendChild(table);
    return wrap;
  }

  function live(t) { return t.columns.filter(function (col) { return !col.retired; }); }
  function retired(t) { return t.columns.filter(function (col) { return !!col.retired; }); }

  // One change from a grid; on success the page reloads and the table shows what to tell the AI.
  async function gridChange(name, args, done, change) {
    ui.say($('msg'), '');
    try {
      await api.rpc(name, args);
    } catch (err) {
      ui.sayError($('msg'), err);
      $('msg').scrollIntoView({ block: 'nearest' });
      return false;
    }
    lastChange = change;
    await c.load().catch(function () {});
    ui.say($('msg'), done, 'ok');
    $('msg').scrollIntoView({ block: 'nearest' });
    return true;
  }

  // A retired table: its name, since when, and the two ways on: bring it back, or delete it for good.
  function retiredTable(t) {
    var box = ui.el('div', 'hub-block hub-retired');
    box.setAttribute('data-table', t.name);
    var title = ui.el('h3', null, t.name + ' ');
    title.appendChild(ui.el('span', 'hub-pill', 'Retired ' + ui.when(t.retired_at)));
    title.appendChild(ui.el('span', 'hub-pill', t.rows + (t.rows === 1 ? ' record kept' : ' records kept')));
    box.appendChild(title);
    box.appendChild(ui.el('p', 'dame-muted', 'Tools cannot read or save in this table. Its records are kept until you delete it for good. A version that needs it brings it back by itself when it is made live.'));
    box.appendChild(recordsBlock(t));
    var back = ui.el('button', 'dame-btn hub-small', 'Bring back');
    back.type = 'button';
    back.addEventListener('click', function () {
      back.disabled = true;
      c.act('dame_table_restore', { p_space: c.space, p_tool: c.tool, p_table: t.name }, 'The table ' + t.name + ' is back, with its records.');
    });
    box.appendChild(back);
    box.appendChild(ui.typedDelete(t.name, 'Delete for good, with its ' + t.rows + (t.rows === 1 ? ' record' : ' records'), function (typed) {
      c.act('dame_table_drop', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_confirm: typed }, 'The table ' + t.name + ' and its rows are deleted.');
    }));
    return box;
  }

  function tableBlock(t) {
    if (t.retired_at) { return retiredTable(t); }
    var box = ui.el('div', 'hub-block');
    var mode = null;      // the name of the column about to be retired, or null
    box.setAttribute('data-table', t.name);
    var inUse = tableUsed(t.name);
    var pageWord = used && used.live ? 'the live page' : 'the page in the preview';
    var cols = live(t);
    var title = ui.el('h3', null, t.name + ' ');
    var share = ui.el('span', 'hub-pill', SHARING_SHORT[t.sharing] || t.sharing);
    share.title = SHARING_WORDS[t.sharing] || '';
    title.appendChild(share);
    title.appendChild(ui.el('span', 'hub-pill', t.rows + (t.rows === 1 ? ' record' : ' records')));
    title.appendChild(ui.el('span', 'hub-pill', t.preview_rows + ' in the preview'));
    if (used) { title.appendChild(ui.el('span', 'hub-pill' + (inUse ? ' hub-pill-ok' : ''), inUse ? 'Used by ' + pageWord : 'Not used by ' + pageWord)); }
    box.appendChild(title);
    box.appendChild(ui.el('p', 'dame-muted hub-grid-note', 'The fields: one column per thing that is saved. The two grey lines are made-up examples; the saved records are under "Saved records" below.'));
    var place = ui.el('div');
    var panel = ui.el('div', 'hub-grid-panel');
    box.appendChild(place);
    box.appendChild(panel);

    function draw() {
      ui.clear(place).appendChild(grid({
        label: t.name, columns: cols, standard: showStandard, removing: mode,
        mark: function (col) {
          if (!used) { return null; }
          var u = columnUsed(t.name, col.name, col.was);
          // A page that draws its fields from the site shows a field also when its own list does not name it.
          if (u === false && used.follows) { return ['Shown by the tool', true]; }
          return u === null ? null : [u ? 'Used' : 'Not used', u];
        },
        // Only a field the page people use does not need can be retired. The site checks it again.
        canRemove: function (col) { return !!used && columnUsed(t.name, col.name, col.was) === false && cols.length > 1; },
        onRemove: function (col) { mode = mode === col.name ? null : col.name; draw(); }
      }));
      ui.clear(panel);
      if (mode) {
        var name = mode;
        panel.appendChild(ui.el('p', 'hub-msg', 'Retire the field ' + name + '? Tools stop showing it. What was saved in it is kept, and you can bring it back at any time.'));
        var confirm = ui.el('div', 'dame-row hub-colremove');
        var go = ui.el('button', 'dame-btn dame-btn-primary hub-small', 'Retire the field');
        go.type = 'button';
        go.addEventListener('click', async function () {
          go.disabled = true;
          var ok = await gridChange('dame_table_retire_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: name },
            'The field ' + name + ' is retired. Its values are kept.', null);
          if (!ok) { go.disabled = false; }
        });
        var keep = ui.el('button', 'dame-btn hub-small', 'Keep it');
        keep.type = 'button';
        keep.addEventListener('click', function () { mode = null; draw(); });
        confirm.appendChild(go);
        confirm.appendChild(keep);
        panel.appendChild(confirm);
        go.focus();
      }
    }
    draw();

    // Retired fields: kept, hidden from tools, until brought back or deleted for good.
    var gone = retired(t);
    if (gone.length) {
      var list = ui.el('div', 'hub-retired');
      list.setAttribute('data-retired', t.name);
      list.appendChild(ui.el('p', 'hub-sub', 'Retired fields'));
      list.appendChild(ui.el('p', 'dame-muted', 'Tools do not see these. What was saved in them is kept until you delete them for good. A version that needs one brings it back by itself when it is made live.'));
      gone.forEach(function (col) {
        var line = ui.el('div', 'hub-retired-line');
        line.setAttribute('data-column', col.name);
        var text = ui.el('p', null, col.name + ' ');
        text.appendChild(ui.el('span', 'dame-muted', (c.typeWords[col.type] || col.type) + ', retired ' + ui.when(col.retired)));
        line.appendChild(text);
        var back = ui.el('button', 'dame-btn hub-small', 'Bring back');
        back.type = 'button';
        back.setAttribute('aria-label', 'Bring back the field ' + col.name);
        back.addEventListener('click', function () {
          back.disabled = true;
          gridChange('dame_table_restore_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: col.name },
            'The field ' + col.name + ' is back, with its values.', null).then(function (ok) { if (!ok) { back.disabled = false; } });
        });
        line.appendChild(back);
        line.appendChild(ui.typedDelete(col.name, 'Delete for good', function (typed) {
          gridChange('dame_table_drop_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: col.name, p_confirm: typed },
            'The field ' + col.name + ' and what was saved in it are deleted.', null);
        }));
        list.appendChild(line);
      });
      box.appendChild(list);
    }

    box.appendChild(recordsBlock(t));
    box.appendChild(fieldsBlock(t, inUse, pageWord));
    // A whole table is retired only when the page people use does not name it.
    if (used && !inUse) {
      var rt = ui.el('button', 'dame-btn hub-small', 'Retire this table');
      rt.type = 'button';
      rt.setAttribute('data-retire', t.name);
      rt.addEventListener('click', function () {
        if (rt.textContent === 'Retire this table') { rt.textContent = 'Press again to retire ' + t.name; return; }
        rt.disabled = true;
        c.act('dame_table_retire', { p_space: c.space, p_tool: c.tool, p_table: t.name }, 'The table ' + t.name + ' is retired. Its records are kept.');
      });
      box.appendChild(rt);
    } else if (used) {
      box.appendChild(ui.el('p', 'dame-muted', 'This table cannot be retired now: ' + pageWord + ' saves into it. Make a version live that no longer uses it; then it can be retired.'));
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
            t.report ? 'The records of ' + t.name + ' are closed to managers again.' : 'The people who look after the tool can now see and export the records of ' + t.name + '. The tool tells people so.');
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
    find.setAttribute('aria-label', 'Find in the records shown of ' + t.name);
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
      win = ui.dialog({ id: 'records-win', cls: 'hub-focus-full', label: 'Saved records of ' + t.name, onClose: closeWin, outside: false });
      win.body.appendChild(ui.el('h2', null, 'Saved records of ' + t.name));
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
      table.setAttribute('aria-label', 'Saved records of ' + t.name);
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
        ui.say($('msg'), all.length + (all.length === 1 ? ' record of ' : ' records of ') + t.name + ' exported as CSV: ' + a.download + '. The export is in the audit under your name.', 'ok');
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
    recordWin = ui.dialog({ id: 'record-win', label: 'A record of ' + t.name, onClose: function () { if (recordWin) { recordWin.drop(); recordWin = null; } } });
    var b = recordWin.body;
    b.appendChild(ui.el('h2', null, 'A record of ' + t.name));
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

  // ---- Fields: how each column is called and shown. Settings on the site: no new page is needed
  // for a tool that draws its fields from the site (Dame.fields). The database checks "required".
  function plainLabel(name) {
    var text = name.replace(/_/g, ' ');
    return text.charAt(0).toUpperCase() + text.slice(1);
  }

  function fieldsBlock(t, inUse, pageWord) {
    var fold = ui.el('details', 'hub-more hub-fields');
    fold.setAttribute('data-fields', t.name);
    if (openFields[t.name]) { fold.open = true; }
    fold.addEventListener('toggle', function () { openFields[t.name] = fold.open; });
    var sum = ui.el('summary', 'dame-btn hub-small', 'Fields: names, order, required, hidden');
    fold.appendChild(sum);
    var body = ui.el('div', 'hub-more-body');
    body.appendChild(ui.el('p', 'dame-muted', 'Change how a field is called, its order, whether it must be filled in, or hide it. Nothing saved is touched, and no new page is needed. The kind of a field (text, number, date) cannot be changed: add a new field with "Improve this tool" and hide the old one.'));
    if (used && inUse && !used.follows) {
      body.appendChild(ui.el('p', 'hub-msg hub-warn', 'The page of this tool was built before field settings existed: it shows its own names and order. "Must be filled in" is checked by the site all the same. To make the page follow these settings, give the AI the note below with your page, and upload its answer under Build.'));
      var ask = ui.el('button', 'dame-btn hub-small', 'Copy the note for the AI');
      ask.type = 'button';
      ask.addEventListener('click', function () {
        c.copy('Change the index.html of this DAME tool so that it draws its fields from the site. At the start, after Dame.ready(), call `const fields = await Dame.fields(\'' + t.name + '\')`. It gives `[{ name, type, choices, label, help, hidden, required }]` in the order to show. Build the form, the columns of the list, the search and the download from that list: use `label` as the name on screen, show `help` under the field, leave out fields with `hidden: true`, and mark and check `required` ones before saving. Keep everything else as it is. Give me the complete index.html again, in one code block, still following every rule of the starter kit.',
          ask, 'Copied. Paste it into the AI.');
      });
      body.appendChild(ask);
    }
    var rows = live(t).map(function (col) {
      return { name: col.name, type: col.type, was: col.was || '', label: col.label || '', help: col.help || '', hidden: !!col.hidden, required: !!col.required,
        choices: col.choices ? col.choices.join(', ') : null };
    });
    var list = ui.el('div', 'hub-fieldlist');
    body.appendChild(list);

    function draw() {
      ui.clear(list);
      rows.forEach(function (r, i) {
        var line = ui.el('div', 'hub-fieldline');
        line.setAttribute('data-field', r.name);
        var move = ui.el('div', 'hub-fieldmove');
        [['Up', -1], ['Down', 1]].forEach(function (m) {
          var b = ui.el('button', 'dame-btn hub-small', m[0]);
          b.type = 'button';
          b.disabled = i + m[1] < 0 || i + m[1] >= rows.length;
          b.setAttribute('aria-label', 'Move ' + r.name + ' ' + m[0].toLowerCase());
          b.addEventListener('click', function () {
            rows.splice(i + m[1], 0, rows.splice(i, 1)[0]);
            draw();
          });
          move.appendChild(b);
        });
        line.appendChild(move);
        var main = ui.el('div', 'hub-grow');
        var head = ui.el('p', 'hub-sub', r.name + ' ');
        head.appendChild(ui.el('span', 'dame-muted', c.typeWords[r.type] || r.type));
        main.appendChild(head);
        main.appendChild(renameBox(t, r));
        var two = ui.el('div', 'hub-two');
        var label = ui.textField(two, 'Name on screen', { max: 60, value: r.label });
        label.placeholder = plainLabel(r.name);
        label.addEventListener('input', function () { r.label = label.value; });
        var help = ui.textField(two, 'Line of help under it (optional)', { max: 200, value: r.help });
        help.addEventListener('input', function () { r.help = help.value; });
        main.appendChild(two);
        if (r.choices !== null) {
          var ch = ui.textField(main, 'The choices, with commas', { max: 3000, value: r.choices });
          ch.addEventListener('input', function () { r.choices = ch.value; });
        }
        var ticks = ui.el('div', 'dame-row');
        [['required', 'Must be filled in'], ['hidden', 'Hidden']].forEach(function (k) {
          var lab = ui.el('label', 'hub-check');
          var box = ui.el('input');
          box.type = 'checkbox';
          box.checked = r[k[0]];
          box.addEventListener('change', function () {
            r[k[0]] = box.checked;
            // Hidden and required exclude each other: nobody could fill in a hidden field.
            if (box.checked) { r[k[0] === 'required' ? 'hidden' : 'required'] = false; draw(); }
          });
          lab.appendChild(box);
          lab.appendChild(document.createTextNode(' ' + k[1]));
          ticks.appendChild(lab);
        });
        main.appendChild(ticks);
        line.appendChild(main);
        list.appendChild(line);
      });
    }
    draw();
    var save = ui.el('button', 'dame-btn dame-btn-primary', 'Save the fields of ' + t.name);
    save.type = 'button';
    save.addEventListener('click', function () {
      openFields[t.name] = true;
      c.act('dame_table_fields_set', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_fields: rows.map(function (r) {
        var f = { name: r.name, label: r.label, help: r.help, hidden: r.hidden, required: r.required };
        if (r.choices !== null) { f.choices = r.choices.split(',').map(function (x) { return x.trim(); }).filter(Boolean); }
        return f;
      }) }, 'The fields of ' + t.name + ' are saved.' + (used && inUse && !used.follows ? ' "Must be filled in" works at once; names and order show once the page follows the settings.' : ' People see the change the next time they open the tool.'));
    });
    body.appendChild(save);
    fold.appendChild(body);
    return fold;
  }
  var openFields = {};   // which Fields folds are open, kept across a reload of the list

  // Renaming a field in the database (R4): its values stay, and it keeps answering to the old name,
  // so the page people use goes on working. The old name is given up once no live page uses it.
  function renameBox(t, r) {
    var box = ui.el('div', 'hub-rename');
    var row = ui.el('div', 'dame-row');
    var open = ui.el('button', 'dame-btn hub-small', 'Rename in the database');
    open.type = 'button';
    open.setAttribute('aria-label', 'Rename the field ' + r.name + ' in the database');
    row.appendChild(open);
    box.appendChild(row);
    if (r.was) {
      var old = ui.el('p', 'dame-muted', 'Was called ' + r.was + ' and still answers to that name, so a page written before the change keeps working.');
      box.appendChild(old);
      var drop = ui.el('button', 'dame-btn hub-small', 'Give up the old name ' + r.was);
      drop.type = 'button';
      drop.addEventListener('click', function () {
        if (!/^Press again/.test(drop.textContent)) { drop.textContent = 'Press again to give up ' + r.was; return; }
        drop.disabled = true;
        openFields[t.name] = true;
        c.act('dame_table_old_name_drop', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: r.name }, 'The field answers only to ' + r.name + ' now.');
      });
      row.appendChild(drop);
    }
    var form = ui.el('div', 'hub-rename-form');
    form.hidden = true;
    form.appendChild(ui.el('p', 'dame-muted', 'This changes the field\'s name in the database, not only on screen. Every saved value stays. The field keeps answering to ' + (r.was || r.name) + ' as well, so the tool goes on working. To change only what people read, use "Name on screen" below.'));
    var input = ui.textField(form, 'New name (small letters, digits, underscore)', { max: 41 });
    var go = ui.el('button', 'dame-btn dame-btn-primary hub-small', 'Rename');
    go.type = 'button';
    go.addEventListener('click', function () {
      // "Due Date" becomes due_date.
      var id = input.value.trim().toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
      if (!/^[a-z][a-z0-9_]{1,40}$/.test(id)) {
        ui.say($('msg'), 'A field name starts with a letter and has 2 to 41 small letters, digits or underscores, for example due_date.', 'warn');
        input.focus();
        return;
      }
      go.disabled = true;
      openFields[t.name] = true;
      c.act('dame_table_rename_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: r.name, p_new: id },
        'The field ' + r.name + ' is now ' + id + '. Every value is kept, and it still answers to ' + (r.was || r.name) + '.').then(function () { go.disabled = false; });
    });
    form.appendChild(go);
    box.appendChild(form);
    open.addEventListener('click', function () { form.hidden = !form.hidden; if (!form.hidden) { input.focus(); } });
    return box;
  }

  async function showTables() {
    c.setTables(await api.rpc('dame_tables_list', { p_space: c.space, p_tool: c.tool }) || []);
    drawTables();
  }

  // Draws the tables from the list already loaded (also when the five site columns are shown or hidden).
  function drawTables() {
    if (!c) { return; }
    var box = ui.clear($('data-tables'));
    var list = c.tables();
    list.forEach(function (t) { box.appendChild(tableBlock(t)); });
    $('data-empty').hidden = list.length > 0;
    $('data-text').hidden = !list.length;
    $('data-how').hidden = !list.length;
    $('grid-site').hidden = !list.length;
    $('grid-site').textContent = showStandard ? 'Hide the five columns the site fills' : 'Show the five columns the site fills';
  }

  function dataForm() {
    $('grid-site').addEventListener('click', function () {
      showStandard = !showStandard;
      lastChange = null;
      drawTables();
    });
  }

  window.DameToolSheet = Object.freeze({
    init: function (context) { c = context; },
    showTables: showTables,
    readUsed: readUsed,
    // Does the page people use draw its fields from the site (Dame.fields)? Then a new field shows by itself.
    follows: function () { return !!(used && used.follows); },
    dataForm: dataForm
  });
})();
