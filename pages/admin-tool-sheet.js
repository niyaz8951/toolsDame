/*
 * pages/admin-tool-sheet.js - the Data part of a tool's admin page: each table
 * of the tool drawn like a sheet, to look at. Nothing is made here: tables and
 * columns come from the page a tool is built with (review 2026-11-30, R1).
 * Each column says whether the live page uses it; only what the live page
 * does not use can be removed here.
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
    used = null;
    if (version === null || version === undefined) { drawTables(); return; }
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
  function columnUsed(table, column) {
    if (!tableUsed(table)) { return false; }
    return used.tables[table] === null ? null : !!used.tables[table][column];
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
        rm.title = 'Remove the column ' + x.c.name;
        rm.setAttribute('aria-label', 'Remove the column ' + x.c.name);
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

  function aiChangeText(change) {
    return 'I removed the column ' + change.column + ' from the table ' + change.table + ' of this tool on the DAME site; what was saved in it is gone. Make sure the page does not use it: not in the list of tables (the block with id="dame-tables"), the form, the list or any Dame.table(\'' + change.table + '\') call. Give me the complete index.html again, in one code block, still following every rule of the starter kit.';
  }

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

  function tableBlock(t) {
    var box = ui.el('div', 'hub-block');
    var mode = null;      // the name of the column being removed, or null
    box.setAttribute('data-table', t.name);
    var inUse = tableUsed(t.name);
    var pageWord = used && used.live ? 'the live page' : 'the page in the preview';
    var title = ui.el('h3', null, t.name + ' ');
    var share = ui.el('span', 'hub-pill', SHARING_SHORT[t.sharing] || t.sharing);
    share.title = SHARING_WORDS[t.sharing] || '';
    title.appendChild(share);
    title.appendChild(ui.el('span', 'hub-pill', t.rows + (t.rows === 1 ? ' record' : ' records')));
    title.appendChild(ui.el('span', 'hub-pill', t.preview_rows + ' in the preview'));
    if (used) { title.appendChild(ui.el('span', 'hub-pill' + (inUse ? ' hub-pill-ok' : ''), inUse ? 'Used by ' + pageWord : 'Not used by ' + pageWord)); }
    box.appendChild(title);
    box.appendChild(ui.el('p', 'dame-muted hub-grid-note', 'One column per thing that is saved. The grey lines are made-up examples; saved records are never shown here.'));
    var place = ui.el('div');
    var panel = ui.el('div', 'hub-grid-panel');
    box.appendChild(place);
    box.appendChild(panel);

    function draw() {
      ui.clear(place).appendChild(grid({
        label: t.name, columns: t.columns, standard: showStandard, removing: mode,
        mark: function (col) {
          if (!used) { return null; }
          var u = columnUsed(t.name, col.name);
          return u === null ? null : [u ? 'Used' : 'Not used', u];
        },
        // Only a column the page people use does not need can go: removing one it uses would stop every save.
        canRemove: function (col) { return !!used && columnUsed(t.name, col.name) === false && t.columns.length > 1; },
        onRemove: function (col) { mode = mode === col.name ? null : col.name; draw(); }
      }));
      ui.clear(panel);
      if (lastChange && lastChange.table === t.name && !mode) {
        panel.appendChild(ui.el('p', 'hub-ok', 'The column ' + lastChange.column + ' is removed.'));
        var ask = ui.el('button', 'dame-btn hub-small', 'Copy a note for the AI');
        ask.type = 'button';
        var change = lastChange;
        ask.addEventListener('click', function () { c.copy(aiChangeText(change), ask, 'Copied. Paste it into the AI.'); });
        panel.appendChild(ask);
      }
      if (mode) {
        var name = mode;
        panel.appendChild(ui.el('p', 'hub-warn', 'Remove the column ' + name + ' from ' + t.name + '? ' +
          (t.rows ? 'The ' + t.rows + (t.rows === 1 ? ' record stays' : ' records stay') + '; only what is saved in ' + name + ' is deleted, for good. ' : '') +
          'The page people use does not need this column.'));
        var confirm = ui.el('div', 'dame-row hub-colremove');
        var typed = ui.el('input', 'dame-input hub-grow');
        typed.type = 'text';
        typed.maxLength = 41;
        typed.autocomplete = 'off';
        typed.placeholder = 'To remove, type ' + name;
        typed.setAttribute('aria-label', 'To remove, type ' + name);
        var go = ui.el('button', 'dame-btn hub-small hub-danger', 'Remove the column');
        go.type = 'button';
        go.disabled = true;
        typed.addEventListener('input', function () { go.disabled = typed.value !== name; });
        go.addEventListener('click', async function () {
          go.disabled = true;
          var ok = await gridChange('dame_table_drop_column', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_column: name, p_confirm: typed.value },
            'The column ' + name + ' is removed from ' + t.name + '.', { table: t.name, kind: 'removed', column: name });
          if (!ok) { go.disabled = typed.value !== name; }
        });
        var keep = ui.el('button', 'dame-btn hub-small', 'Keep it');
        keep.type = 'button';
        keep.addEventListener('click', function () { mode = null; draw(); });
        confirm.appendChild(typed);
        confirm.appendChild(go);
        confirm.appendChild(keep);
        panel.appendChild(confirm);
        typed.focus();
      }
    }
    draw();
    box.appendChild(fieldsBlock(t, inUse, pageWord));
    // A whole table goes only when the page people use does not name it.
    if (used && !inUse) {
      box.appendChild(ui.typedDelete(t.name, 'Delete table and its ' + t.rows + (t.rows === 1 ? ' record' : ' records'), function (typed) {
        c.act('dame_table_drop', { p_space: c.space, p_tool: c.tool, p_table: t.name, p_confirm: typed }, 'The table ' + t.name + ' and its rows are deleted.');
      }));
    } else if (used) {
      box.appendChild(ui.el('p', 'dame-muted', 'This table cannot be deleted here: ' + pageWord + ' saves into it. To stop keeping it, upload a page that no longer uses it; then it can be deleted.'));
    }
    return box;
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
    body.appendChild(ui.el('p', 'dame-muted', 'Change how a field is called, its order, whether it must be filled in, or hide it. Nothing saved is touched, and no new page is needed.'));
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
    var rows = t.columns.map(function (col) {
      return { name: col.name, type: col.type, label: col.label || '', help: col.help || '', hidden: !!col.hidden, required: !!col.required,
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
    dataForm: dataForm
  });
})();
