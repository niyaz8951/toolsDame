/*
 * pages/admin-space.js - the space admin page: tools, people (with admins), health (with the room
 * of the space as one bar); name and look, asking IT for more room, and history are windows.
 * Serves: contract 2 (Structure), 3 (Access), 7 (Audit).
 * Must not change: everything from the database is written with textContent;
 * each button calls one dame_* function and then reloads, so the page shows
 * what the database holds; deleting a tool needs its name typed in full.
 * Tools: the page shows "Add a tool" and one tile per tool; a tool is
 * changed, shared with another space or deleted only inside the window its
 * tile opens. A shared tool stays one tool with one database; the page only
 * asks the database to show its tile in the other space too.
 */
(function () {
  'use strict';

  var api = window.DameApi;
  var ui = window.DameShell;
  if (!ui) { return; }

  var space = '';
  var act = null;
  var hadLook = false;
  var loadAudit = null;
  var isIt = false;       // an IT admin acting as admin of this space: he sets the room himself
  var lookWin = null;     // the "Name and look" window
  var askWin = null;      // the "Ask IT for more" window
  var LEVELS = [['read', 'Read: see the records'], ['contribute', 'Contribute: add records, change own'],
    ['edit', 'Edit: change anyone\'s records'], ['approve', 'Approve: also delete']];

  function $(id) { return document.getElementById(id); }

  function field(label, input) {
    var l = ui.el('label', 'hub-field', label);
    l.appendChild(input);
    return l;
  }

  function input(type, value, max) {
    var i = ui.el('input', 'dame-input');
    i.type = type;
    i.value = value;
    if (max) { i.maxLength = max; }
    i.autocomplete = 'off';
    return i;
  }

  function levelSelect(value) {
    var s = ui.el('select', 'dame-input');
    LEVELS.forEach(function (l) {
      var o = ui.el('option', null, l[1]);
      o.value = l[0];
      s.appendChild(o);
    });
    s.value = value;
    return s;
  }

  var tools = [];
  var others = [];        // the other spaces, to share a tool with
  var SHARE = { read: 'can read', contribute: 'can read and add records' };
  var spaceIcon = null;   // the icon chooser of the space's own tile
  var win = null;   // the open tool window, or null

  // A tool is one tile, in its own colour. Pressing it opens its window.
  function toolTile(t) {
    return ui.tile({
      name: t.name, icon: t.icon, letter: (t.name.trim().charAt(0) || 'T').toUpperCase(), colour: t.colour,
      off: !t.active, data: { tool: t.id },
      text: t.open_to_space ? 'Open to the space' : (t.people + (t.people === 1 ? ' person' : ' people') + ' named'),
      pills: [!t.active && 'Switched off', (t.shares || []).length && 'Shared with ' + (t.shares.length === 1 ? t.shares[0].name : t.shares.length + ' spaces')],
      onClick: function () { openTool(t.id); }
    });
  }

  // The window of one tool. Everything that changes a tool is here and nowhere else on the page.
  // After each action the page is read again and the window is drawn again from the database.
  function closeTool() {
    if (!win) { return; }
    var id = win.id;
    win.drop('#tools [data-tool="' + id + '"]');
    win = null;
  }

  async function inTool(name, args, done) {
    var w = win;
    ui.say(w.msg, '');
    try {
      await api.rpc(name, args);
      await load();
      if (win === w) { ui.say(w.msg, done, 'ok'); }
    } catch (err) {
      await load().catch(function () {});
      if (win === w) { ui.sayError(w.msg, err); }
    }
    if (win === w) { w.msg.scrollIntoView({ block: 'nearest' }); }
  }

  function drawTool(t) {
    var body = ui.clear(win.body);
    var title = ui.el('h2', null, t.name + ' ');
    title.appendChild(ui.el('span', 'hub-pill' + (t.active ? ' hub-pill-ok' : ''), t.active ? 'On' : 'Switched off'));
    body.appendChild(title);
    var open = t.open_to_space ? 'Open to everyone in the space (' + t.open_level + ').' : 'Only people named on its access list.';
    body.appendChild(ui.el('p', 'dame-muted', (t.description ? t.description.replace(/[.!?]?\s*$/, '. ') : '') + open + ' ' +
      t.people + (t.people === 1 ? ' person' : ' people') + ' named.'));
    body.appendChild(ui.el('p', 'dame-hint', '"Build and access" is where you make the tool\'s page, see what it saves, and say who may use it.'));

    body.appendChild(ui.el('p', 'hub-sub', 'Name and look'));
    var form = ui.el('form', 'hub-edit');
    form.method = 'post';
    form.noValidate = true;
    var name = input('text', t.name, 80);
    var icon = input('text', '', 8);
    var pick = ui.iconPicker(icon);
    pick.set(t.icon);
    var colour = input('color', /^#[0-9a-f]{6}$/.test(t.colour) ? t.colour : '#0b63ce');
    var desc = input('text', t.description, 400);
    form.appendChild(field('Name', name));
    form.appendChild(field('What it is for', desc));
    form.appendChild(field('Icon on the tile: pick a picture, or type one or two letters', icon));
    form.appendChild(pick.node);
    form.appendChild(field('Colour of the tile', colour));
    var check = ui.el('label', 'hub-check');
    var openBox = ui.el('input');
    openBox.type = 'checkbox';
    openBox.checked = t.open_to_space;
    check.appendChild(openBox);
    check.appendChild(document.createTextNode(' Open to everyone in this space'));
    form.appendChild(check);
    var level = levelSelect(t.open_level);
    var levelField = field('Level for everyone in the space', level);
    levelField.hidden = !openBox.checked;
    openBox.addEventListener('change', function () { levelField.hidden = !openBox.checked; });
    form.appendChild(levelField);
    var save = ui.el('button', 'dame-btn hub-small', 'Save changes');
    save.type = 'submit';
    form.appendChild(save);
    form.addEventListener('submit', function (ev) {
      ev.preventDefault();
      inTool('dame_tool_update', { p_space: space, p_tool: t.id, p_name: name.value, p_description: desc.value,
        p_icon: pick.get(), p_colour: colour.value, p_open_to_space: openBox.checked, p_open_level: level.value },
        t.id + ' is changed.');
    });
    body.appendChild(form);

    body.appendChild(ui.el('p', 'hub-sub', 'Managers'));
    var list = ui.el('ul', 'hub-list');
    ui.people(list, t.managers, 'No manager yet. You look after it yourself.', 'Remove', function (person) {
      inTool('dame_tool_manager_remove', { p_space: space, p_tool: t.id, p_user: person.id }, person.name + ' no longer manages ' + t.name + '.');
    });
    body.appendChild(list);
    body.appendChild(ui.picker('Find a person to manage ' + t.name, 'Name as manager', function (person) {
      inTool('dame_tool_manager_add', { p_space: space, p_tool: t.id, p_user: person.id }, person.name + ' now manages ' + t.name + '.');
    }));

    drawShares(body, t);

    body.appendChild(ui.el('p', 'hub-sub', t.active ? 'Switch off' : 'Switch on'));
    body.appendChild(ui.el('p', 'dame-hint', t.active ? 'Nothing is deleted. Only you and its managers can open the tool until it is switched on again.'
      : 'The people who have this tool can open it again.'));
    var row = ui.el('div', 'dame-row');
    row.appendChild(t.active
      ? ui.confirmButton('Switch off', '', function () { inTool('dame_tool_set_active', { p_space: space, p_tool: t.id, p_active: false }, t.name + ' is switched off. Only you and its managers can open it.'); })
      : ui.confirmButton('Switch on', '', function () { inTool('dame_tool_set_active', { p_space: space, p_tool: t.id, p_active: true }, t.name + ' is switched on.'); }));
    body.appendChild(row);

    body.appendChild(ui.el('p', 'hub-sub', 'Delete'));
    body.appendChild(ui.el('p', 'dame-hint', 'Deletes the tool, its pages and everything it saved, for good. To be sure, type its name.'));
    // The person types the name he sees; the database still asks for the id, which the page sends.
    body.appendChild(ui.typedDelete(t.name, 'Delete tool', async function () {
      var w = win;
      try {
        await api.rpc('dame_tool_delete', { p_space: space, p_tool: t.id, p_confirm: t.id });
        closeTool();
        await load();
        ui.say($('msg'), t.name + ' is deleted, with everything it saved.', 'ok');
        $('msg').scrollIntoView({ block: 'nearest' });
      } catch (err) {
        await load().catch(function () {});
        if (win === w) { ui.sayError(w.msg, err); }
      }
    }));

    win.link.href = api.href('admin/tool.html') + '?space=' + encodeURIComponent(space) + '&tool=' + encodeURIComponent(t.id);
  }

  // Sharing: the tool's tile also shows in another space. One tool, one database.
  // The same part is on the tool's own admin page, under Access (pages/shares.js).
  function drawShares(body, t) {
    body.appendChild(ui.el('p', 'hub-sub', 'Share with another space'));
    var box = ui.el('div');
    box.id = 'spaces-box';
    body.appendChild(box);
    window.DameShares.owner({
      box: box, space: space, tool: t, others: others, run: inTool,
      msg: function () { return win.msg; },
      reload: async function (said) {
        var w = win;
        await load();
        if (said && win === w) { ui.say(w.msg, said, 'ok'); w.msg.scrollIntoView({ block: 'nearest' }); }
      }
    });
  }

  // Tools of other spaces shown in this one: the admin here can only take the tile out.
  function drawSharedIn(list) {
    var box = ui.clear($('shared-in'));
    list.forEach(function (t) {
      var li = ui.el('li', 'hub-person');
      li.setAttribute('data-shared-in', t.space + '/' + t.id);
      var who = ui.el('span', 'hub-grow', t.name + (t.active === false ? ' (switched off)' : ''));
      var picked = t.mode === 'picked';
      who.appendChild(ui.el('span', null, 'From ' + t.space_name + '. ' + (picked
        ? 'Only the people you pick have it; each ' + (SHARE[t.level] || t.level) + ' at most.'
        : 'Everyone here ' + (SHARE[t.level] || t.level) + '.')));
      li.appendChild(who);
      if (picked) {
        var pick = ui.el('button', 'dame-btn hub-small', 'Who has it');
        pick.type = 'button';
        pick.setAttribute('data-keep', t.space + '/' + t.id);
        pick.addEventListener('click', function () {
          window.DameShares.keeper({ space: t.space, tool: t.id, 'with': space, back: pick });
        });
        li.appendChild(pick);
      }
      li.appendChild(ui.confirmButton('Take out of this space', '', function () {
        act('dame_tool_share_end', { p_space: t.space, p_tool: t.id, p_with: space },
          t.name + ' is no longer shown in this space. The tool itself is untouched.');
      }));
      box.appendChild(li);
    });
    $('shared-in-block').hidden = !list.length;
  }

  function openTool(id, said) {
    var t = tools.filter(function (x) { return x.id === id; })[0];
    if (!t) { return; }
    win = ui.dialog({ id: 'tool-win', label: 'Tool ' + t.name, small: true, closeText: 'Done', onClose: closeTool });
    win.id = id;
    win.link = ui.el('a', 'dame-btn dame-btn-primary', 'Build and access');
    win.link.id = 'tool-win-build';
    win.foot.insertBefore(win.link, win.close);
    drawTool(t);
    if (said) { ui.say(win.msg, said, 'ok'); }
    win.link.focus();
  }

  // The "Add a tool" window.
  function showNewTool(on) {
    $('tool-new').hidden = !on;
    ui.say($('tl-msg'), '');
    if (on) { $('tl-name').focus(); } else { $('tool-add').focus(); }
  }

  async function load() {
    var s = await api.rpc('dame_space_admin_get', { p_space: space });
    document.title = s.name + ' admin - DAME';
    $('title').textContent = s.name + ': admin';
    var editing = !$('look-win').hidden;
    if (!editing) { $('sp-name').value = s.name; $('sp-desc').value = s.description; }
    // The tile's icon and colour.
    var look = await api.rpc('dame_space_look_get', { p_space: space });
    $('sp-look').hidden = false;
    if (!editing) {
      spaceIcon.set(look.icon || '');
      $('sp-colour').value = /^#[0-9a-f]{6}$/.test(look.colour) ? look.colour : '#0078b8';
    }
    hadLook = true;

    tools = s.tools;
    others = s.spaces || [];
    drawSharedIn(s.shared_in || []);
    var box = ui.clear($('tools'));
    tools.forEach(function (t) { box.appendChild(toolTile(t)); });
    $('tools-empty').hidden = tools.length > 0;
    // An open window shows what the database holds now; a tool that is gone closes its window.
    if (win) {
      var open = tools.filter(function (x) { return x.id === win.id; })[0];
      if (open) { drawTool(open); } else { closeTool(); }
    }

    ui.people($('members'), s.members, 'Nobody yet. Find a person below.', 'Remove', function (person) {
      act('dame_space_member_remove', { p_space: space, p_user: person.id }, person.name + ' is removed from the space.');
    });
    ui.people($('admins'), s.admins, 'No admin.', 'Remove', function (person) {
      act('dame_space_admin_remove', { p_space: space, p_user: person.id }, person.name + ' is no longer an admin.');
    });
    await loadQuota();
    await loadAudit();
  }

  // ---- the database quota of the space: what is used, the limits, asking IT for more.
  function num(n) { return Number(n || 0).toLocaleString('en'); }

  function limitsText(o) {
    return num(o.rows) + ' records in the space, ' + num(o.tools) + ' tools in the space, ' +
      num(o.tables) + ' lists of records in a tool, ' + num(o.columns) + ' fields in a list';
  }

  // The room of the space is one bar inside Health (F-91W review): how many records are used of
  // how many, one sentence when it needs a look, IT's last answer, and "Ask IT for more".
  var lastQuota = null;
  async function loadQuota() {
    var q = await api.rpc('dame_quota_get', { p_space: space });
    lastQuota = q;
    $('q-body').hidden = false;
    var used = Number(q.rows_used);
    var max = Number(q.max_rows);
    var share = max > 0 ? used / max : 1;
    $('q-line').textContent = num(used) + ' of ' + num(max) + ' records used in this space';
    $('q-bar').firstElementChild.style.width = (Math.min(1, share) * 100).toFixed(1) + '%';
    $('q-bar').classList.toggle('is-warn', share >= 0.8);
    $('q-bar').setAttribute('role', 'progressbar');
    $('q-bar').setAttribute('aria-label', 'Records used');
    $('q-bar').setAttribute('aria-valuemin', '0');
    $('q-bar').setAttribute('aria-valuemax', '100');
    $('q-bar').setAttribute('aria-valuenow', String(Math.round(Math.min(1, share) * 100)));
    var answer = (q.answers || [])[0];
    var said = answer ? ' IT ' + (answer.status === 'granted' ? 'granted' : 'declined') + ' your last request on ' + ui.when(answer.answered_at) +
      (answer.answer ? ': ' + answer.answer : '.') : '';
    if (used >= max) {
      ui.say($('q-state'), 'The space is full. Nobody can save anything new in its tools until records are deleted or IT gives more.' + said, 'warn');
    } else if (share >= 0.8) {
      ui.say($('q-state'), 'Only ' + num(max - used) + ' records are left. Ask IT for more now, before the tools stop taking new ones.' + said, 'warn');
    } else if (said) {
      ui.say($('q-state'), said.trim(), answer.status === 'granted' ? 'ok' : '');
    } else {
      ui.say($('q-state'), '');
    }
    $('q-body').closest('section').dataset.badge = used >= max ? '!' : '';

    var r = q.request;
    $('q-open').hidden = !r;
    // IT does not ask itself: it sets the room in the space's window on its own page.
    $('q-ask-open').hidden = !!r || isIt;
    $('q-it').hidden = !isIt;
    if (r) {
      $('q-open-text').textContent = 'Your request waits for IT: ' + r.asked_by.name + ' asked on ' + ui.when(r.asked_at) + ' for ' + limitsText(r) + '. Reason: ' + r.reason;
      var box = ui.clear($('q-open-act'));
      box.appendChild(ui.confirmButton('Take the request back', '', function () {
        act('dame_quota_request_cancel', { p_space: space }, 'The request is taken back.');
      }));
      if (askWin) { askWin.hide(); }
    }
  }

  // The boxes of "Ask IT for more" start at what the space has now.
  function fillAsk() {
    var q = lastQuota;
    if (!q) { return; }
    $('qr-rows').value = q.max_rows;
    $('qr-tables').value = q.max_tables;
    $('qr-columns').value = q.max_columns;
    $('qr-tools').value = q.max_tools;
    $('qr-reason').value = '';
    ui.say($('ask-msg'), '');
  }

  // An id needs three characters: a short name like "DX" or "QA" gets a plain ending.
  function slug(text) { return ui.slug(text, 'tool'); }

  // "Add a tool" asks only for a name (F-91W review, owner 2026-11-30). The id is made from
  // the name; one that is taken or was used before gets -2, -3 ... added, as the database
  // never reuses an id. The tile shows the name's first letter in a colour picked from the
  // name; both are changed later on the tile. Everyone in the space gets it at "contribute"
  // (owner's choice "A"); Access on the tool's page changes that.
  var TILE_COLOURS = ['#0b63ce', '#0f8a6c', '#7a4fd6', '#c2410c', '#0e7490', '#b4236b', '#4d7c0f', '#475569'];
  function colourFor(name) {
    var h = 0;
    for (var i = 0; i < name.length; i += 1) { h = (h * 31 + name.charCodeAt(i)) % 9973; }
    return TILE_COLOURS[h % TILE_COLOURS.length];
  }
  function baseId(name) {
    var id = slug(name);
    if (!/^[a-z0-9]/.test(id)) { id = 'tool'; }
    return id.length < 3 ? id + '-tool' : id;
  }
  async function createTool(name) {
    if (!name) {
      var e = new Error('Type a name for the tool, for example Bid tracker.');
      throw e;
    }
    var base = baseId(name);
    for (var n = 1; n <= 20; n += 1) {
      var ending = n === 1 ? '' : '-' + n;
      var id = base.slice(0, 30 - ending.length).replace(/-+$/, '') + ending;
      try {
        await api.rpc('dame_tool_create', { p_space: space, p_id: id, p_name: name, p_description: '',
          p_icon: '', p_colour: colourFor(name), p_open_to_space: true, p_open_level: 'contribute' });
        return id;
      } catch (err) {
        if (!/taken or was used before/.test(String(err && err.message))) { throw err; }
      }
    }
    throw new Error('This name was used for many tools before. Choose another name.');
  }

  async function start() {
    var me = await ui.guard();
    isIt = !!me.is_it;
    space = ui.param('space');
    $('main').hidden = false;
    if (!space) {
      ui.say($('msg'), 'This address names no space. Go back to the hub and press a tile.', 'warn');
      return;
    }
    $('back').href = api.href('space.html') + '?space=' + encodeURIComponent(space);
    // Opened from the IT admin page: the way back is the IT admin page.
    if (ui.cameFrom('admin/it.html')) {
      $('back').href = api.href('admin/it.html') + '#spaces';
      $('back').textContent = 'Back to IT admin';
    }
    spaceIcon = ui.iconPicker($('sp-icon'));
    $('sp-icons').appendChild(spaceIcon.node);
    act = ui.runner($('msg'), load);
    // The space at a glance: read beside everything else, it holds nothing up.
    if (window.DameHealth) { window.DameHealth.space($('health'), $('health-again'), space); }
    // History: one window, read when it opens.
    loadAudit = ui.history(function (limit, before) {
      return api.rpc('dame_audit_scope_list', { p_space: space, p_tool: null, p_limit: limit, p_before: before });
    });
    lookWin = ui.pageWindow('look-win', { open: 'look-open', cancel: 'look-cancel', focus: 'sp-name', onOpen: function () { ui.say($('look-msg'), ''); } });
    askWin = ui.pageWindow('ask-win', { open: 'q-ask-open', cancel: 'ask-cancel', focus: 'qr-rows', onOpen: fillAsk });

    $('member-picker').appendChild(ui.picker('Find a person to add to this space', 'Add to space', function (person) {
      act('dame_space_member_add', { p_space: space, p_user: person.id }, person.name + ' is added to the space.');
    }));
    $('admin-picker').appendChild(ui.picker('Find a person to name as admin', 'Name as admin', function (person) {
      act('dame_space_admin_add', { p_space: space, p_user: person.id }, person.name + ' is now an admin.');
    }));

    $('form-quota').addEventListener('submit', async function (ev) {
      ev.preventDefault();
      var want = { rows: Number($('qr-rows').value), tables: Number($('qr-tables').value), columns: Number($('qr-columns').value),
        tools: Number($('qr-tools').value) };
      if (![want.rows, want.tables, want.columns, want.tools].every(function (n) { return Number.isInteger(n) && n > 0; })) {
        ui.say($('ask-msg'), 'Write whole numbers in all the boxes. Leave a number as it is if you do not need more of it.', 'warn');
        return;
      }
      $('ask-send').disabled = true;
      ui.say($('ask-msg'), '');
      try {
        await api.rpc('dame_quota_request', { p_space: space, p_rows: want.rows, p_tables: want.tables, p_columns: want.columns, p_reason: $('qr-reason').value, p_tools: want.tools });
        askWin.hide();
        await load();
        ui.say($('msg'), 'The request is sent to IT. The answer shows under Health.', 'ok');
        $('msg').scrollIntoView({ block: 'nearest' });
      } catch (err) {
        ui.sayError($('ask-msg'), err);
      }
      $('ask-send').disabled = false;
    });

    $('form-space').addEventListener('submit', async function (ev) {
      ev.preventDefault();
      var name = $('sp-name').value;
      var desc = $('sp-desc').value;
      $('look-save').disabled = true;
      ui.say($('look-msg'), '');
      try {
        // Name and text first, then the tile's icon and colour; the page reloads once, after both.
        await api.rpc('dame_space_update', { p_space: space, p_name: name, p_description: desc });
        if (hadLook) { await api.rpc('dame_space_look_set', { p_space: space, p_icon: spaceIcon.get(), p_colour: $('sp-colour').value }); }
        lookWin.hide();
        await load();
        ui.say($('msg'), 'Saved. The tile on the hub has the new name and look.', 'ok');
      } catch (err) {
        ui.sayError($('look-msg'), err);
      }
      $('look-save').disabled = false;
    });

    $('tool-add').addEventListener('click', function () { showNewTool(true); });
    $('tl-cancel').addEventListener('click', function () { showNewTool(false); });
    $('tool-new').addEventListener('mousedown', function (ev) { if (ev.target === $('tool-new')) { showNewTool(false); } });
    document.addEventListener('keydown', function (ev) { if (ev.key === 'Escape' && !$('tool-new').hidden) { showNewTool(false); } });
    $('form-tool').addEventListener('submit', async function (ev) {
      ev.preventDefault();
      var form = ev.currentTarget;
      var msg = $('tl-msg');
      var name = $('tl-name').value.trim();
      $('tl-create').disabled = true;
      ui.say(msg, '');
      try {
        var id = await createTool(name);
        form.reset();
        showNewTool(false);
        // A new tool goes straight to its own admin page, where it is built. Its window (name, look,
        // managers, switch off, delete) is for a tool that exists: it opens from the tile.
        // The one word left for that page is the tool's id, in this tab only, read once.
        try { sessionStorage.setItem('dame.made', space + '/' + id); } catch (e) { /* the page opens without its greeting */ }
        location.assign(api.href('admin/tool.html') + '?space=' + encodeURIComponent(space) + '&tool=' + encodeURIComponent(id));
        return;
      } catch (err) {
        // The database's sentence at the tools limit names the earlier "Quota part"; the room is under Health now.
        if (err && err.message) { err.message = err.message.replace('on the Quota part of this page', 'under Health on this page'); }
        ui.sayError(msg, err);
        msg.scrollIntoView({ block: 'nearest' });
      }
      $('tl-create').disabled = false;
    });

    await load();
    $('body').hidden = false;
  }

  start().catch(function (err) {
    $('main').hidden = false;
    ui.sayError($('msg'), err);
  });
})();
