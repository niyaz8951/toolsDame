/*
 * pages/hub.js - fills the hub: the caller's shortcuts and his spaces.
 * Serves: contract 2 (Structure). Must not change: everything from the
 * database is written with textContent; a space's address is built from its
 * id, never stored; the list is what the database returns for this user.
 */
(function () {
  'use strict';

  var api = window.DameApi;
  var ui = window.DameShell;
  if (!ui) { return; }

  function $(id) { return document.getElementById(id); }

  function tile(space) {
    return ui.tile({
      href: api.href('space.html') + '?space=' + encodeURIComponent(space.id),
      name: space.name, icon: space.icon, letter: (space.name.trim().charAt(0) || 'S').toUpperCase(), colour: space.colour,
      text: space.description || null,
      pills: [space.is_admin && 'You are admin', !space.active && 'Switched off']
    });
  }

  function shortcut(t) {
    var a = ui.el('a', 'hub-short');
    a.href = api.href('tool.html') + '?space=' + encodeURIComponent(t.space) + '&tool=' + encodeURIComponent(t.id);
    if (/^#[0-9a-f]{6}$/.test(t.colour || '')) { a.style.setProperty('--dame-accent', t.colour); }
    a.appendChild(ui.icon(ui.el('span', 'hub-short-icon'), t.icon, (t.name.trim().charAt(0) || 'T').toUpperCase()));
    var text = ui.el('span', 'hub-short-text');
    text.appendChild(ui.el('strong', null, t.name));
    text.appendChild(ui.el('span', null, t.space_name));
    a.appendChild(text);
    return a;
  }

  async function start() {
    // All asked at the same moment as the sign-in check, so the page waits once.
    var asked = api.rpc('dame_spaces_list');
    asked.catch(function () {});
    var shorts = api.rpc('dame_shortcuts_list');
    shorts.catch(function () {});
    var me = await ui.guard();
    $('hello').textContent = 'Hello, ' + me.name;
    $('it-card').hidden = !me.is_it;
    $('main').hidden = false;

    var spaces = await asked;
    var box = ui.clear($('spaces'));
    (spaces || []).forEach(function (s) { box.appendChild(tile(s)); });
    $('empty').hidden = (spaces || []).length > 0;

    shorts.then(function (list) {
      var sb = ui.clear($('shorts'));
      (list || []).forEach(function (t) { sb.appendChild(shortcut(t)); });
      $('shorts-empty').hidden = (list || []).length > 0;
    }).catch(function () { $('short-part').hidden = true; });

    // The site book is shown to IT admins only: its card, and its chapters as shortcuts.
    // The hub works without them.
    if (!me.is_it) { return; }
    $('book-card').hidden = false;
    fetch(api.href('book/index.json'), { cache: 'no-cache', credentials: 'omit' }).then(function (res) { return res.ok ? res.json() : null; }).then(function (index) {
      var chips = ui.clear($('book-chapters'));
      ((index && index.chapters) || []).filter(function (c) { return !c.part; }).forEach(function (c, i) {
        var a = ui.el('a', 'hub-chip', (i + 1) + '. ' + c.title);
        a.href = api.href('book.html') + '#' + String(c.file).replace(/\.md$/, '');
        chips.appendChild(a);
      });
    }).catch(function () { /* no shortcuts */ });
  }

  start().catch(function (err) {
    $('main').hidden = false;
    ui.sayError($('msg'), err);
  });
})();
