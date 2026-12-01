/*
 * pages/hub.js - fills the hub: the caller's shortcuts and his spaces. Right after the sign-in,
 * a member with one space and nothing to look after goes straight to that space's tools
 * (F-91W review); the hub stays one press away ("Back to the hub").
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
    var landed = false;
    try { landed = sessionStorage.getItem('dame.land') === '1'; sessionStorage.removeItem('dame.land'); } catch (e) { landed = false; }
    $('hello').textContent = 'Hello, ' + me.name;
    $('it-card').hidden = !me.is_it;

    var spaces = await asked;
    // One space, not its admin, not IT: the hub would only show one tile to press. Only on arrival
    // from the sign-in, so that "Back to the hub" still opens the hub.
    if (landed && !me.is_it && (spaces || []).length === 1 && !spaces[0].is_admin && spaces[0].active !== false) {
      ui.replacePage(api.href('space.html') + '?space=' + encodeURIComponent(spaces[0].id));
      return;
    }
    $('main').hidden = false;
    var box = ui.clear($('spaces'));
    (spaces || []).forEach(function (s) { box.appendChild(tile(s)); });
    $('empty').hidden = (spaces || []).length > 0;

    shorts.then(function (list) {
      var sb = ui.clear($('shorts'));
      (list || []).forEach(function (t) { sb.appendChild(shortcut(t)); });
      $('shorts-empty').hidden = (list || []).length > 0;
    }).catch(function () { $('short-part').hidden = true; });
  }

  start().catch(function (err) {
    $('main').hidden = false;
    ui.sayError($('msg'), err);
  });
})();
