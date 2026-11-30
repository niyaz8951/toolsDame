/*
 * pages/space.js - one space: the tools the caller may open, as tiles.
 * Serves: contract 2 (Structure) and 3 (Access).
 * Must not change: everything from the database is written with textContent;
 * a tool's address is built from the two ids, never stored; a colour is used
 * only when it has the exact form #rrggbb.
 */
(function () {
  'use strict';

  var api = window.DameApi;
  var ui = window.DameShell;
  if (!ui) { return; }

  var LEVEL = { read: 'You can read', contribute: 'You can add', edit: 'You can edit', approve: 'You can approve' };

  var pinned = {};   // '<space>/<tool>' -> true: the person's shortcuts
  var here = '';     // the space this page shows

  function $(id) { return document.getElementById(id); }

  // One tile. space is the tool's own space: for a tool shared by another
  // space (t.space_name is set) the tile opens the same tool, with the same
  // rows, at its own address.
  function tile(space, t) {
    var key = space + '/' + t.id;
    var shared = !!t.space_name;
    var a = ui.tile({
      href: api.href('tool.html') + '?space=' + encodeURIComponent(space) + '&tool=' + encodeURIComponent(t.id),
      name: t.name, icon: t.icon, letter: (t.name.trim().charAt(0) || 'T').toUpperCase(), colour: t.colour, off: !shared && !t.active,
      text: t.description || '',
      pillBox: true,
      pills: [shared && 'Shared by ' + t.space_name, t.is_manager ? 'You manage it' : (LEVEL[t.level] || ''), !shared && !t.active && 'Switched off']
    });
    // The tile and, under it, the button that puts the tool on the person's hub.
    var wrap = ui.el('div', 'hub-tile-wrap');
    var pin = ui.el('button', 'dame-btn hub-small hub-pin');
    pin.type = 'button';
    pin.setAttribute('data-pin', shared ? key : t.id);
    function show() {
      var on = !!pinned[key];
      pin.textContent = on ? 'On your hub' : 'Pin to hub';
      pin.setAttribute('aria-pressed', String(on));
      pin.title = on ? 'Press to take it off your hub' : 'Press to put a shortcut on your hub';
    }
    pin.addEventListener('click', async function () {
      pin.disabled = true;
      try {
        await api.rpc('dame_shortcut_set', { p_space: space, p_tool: t.id, p_on: !pinned[key] });
        pinned[key] = !pinned[key];
        ui.say($('msg'), pinned[key] ? t.name + ' is on your hub now.' : t.name + ' is off your hub.', 'ok');
      } catch (err) { ui.sayError($('msg'), err); }
      pin.disabled = false;
      show();
    });
    show();
    wrap.appendChild(a);
    wrap.appendChild(pin);
    // A keeper of a shared tool picks who in this space gets it. Nothing else: the tool is not his.
    if (shared && t.keeper && here) {
      var keep = ui.el('button', 'dame-btn hub-small hub-keep', 'Who has it');
      keep.type = 'button';
      keep.setAttribute('data-keep', key);
      keep.title = 'Choose who in this space gets this tool';
      keep.addEventListener('click', function () {
        window.DameShares.keeper({ space: space, tool: t.id, 'with': here, back: keep });
      });
      wrap.appendChild(keep);
    }
    return wrap;
  }

  async function start() {
    var id = ui.param('space');
    // Asked at the same moment as the sign-in check, so the page waits once, not twice.
    var asked = id ? api.rpc('dame_space_get', { p_space: id }) : null;
    if (asked) { asked.catch(function () {}); }
    var shorts = api.rpc('dame_shortcuts_list');
    shorts.catch(function () {});
    await ui.guard();
    $('main').hidden = false;
    if (!id) {
      ui.say($('msg'), 'This address names no space. Go back to the hub and press a tile.', 'warn');
      return;
    }
    var space = await asked;
    here = space.id;
    document.title = space.name + ' - DAME';
    $('title').textContent = space.name;
    $('text').textContent = space.description;
    if (!space.active) { ui.say($('msg'), 'This space is switched off by IT. Only its admins can open it.', 'warn'); }

    try { (await shorts || []).forEach(function (s) { pinned[s.space + '/' + s.id] = true; }); } catch (err) { /* no pins shown */ }
    var box = ui.clear($('tools'));
    space.tools.forEach(function (t) { box.appendChild(tile(space.id, t)); });
    // Tools of other spaces shown here as well: the same tool, the same rows.
    var shared = space.shared || [];
    shared.forEach(function (t) { box.appendChild(tile(t.space, t)); });
    $('empty').hidden = space.tools.length + shared.length > 0;
    $('admin-link').href = api.href('admin/space.html') + '?space=' + encodeURIComponent(space.id);
    $('admin-card').hidden = !space.is_admin;
  }

  start().catch(function (err) {
    $('main').hidden = false;
    ui.sayError($('msg'), err);
  });
})();
