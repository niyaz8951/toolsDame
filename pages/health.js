/*
 * pages/health.js - health at a glance, drawn on the IT admin page (the whole
 * site) and on a space's admin page (that space).
 * Serves: contract 3 (Access: the database decides who gets the numbers) and
 * the owner's "site health at a glance". Loaded by admin/it.html and
 * admin/space.html before their own page script.
 * Must not change: this file only reads (dame_health_site, dame_health_space)
 * and draws; everything from the database is written with textContent. What
 * deserves a look is decided here, in plain words, from the numbers: each line
 * says what is so and what to do, and leads to the place where it is done.
 */
(function () {
  'use strict';

  var api = window.DameApi;
  var ui = window.DameShell;
  if (!ui) { return; }

  var DAY = 24 * 60 * 60 * 1000;
  function days(iso) { return iso ? Math.floor((Date.now() - new Date(iso).getTime()) / DAY) : 0; }
  function num(n) { return Number(n || 0).toLocaleString('en-GB'); }
  function many(n, one, more) { return num(n) + ' ' + (Number(n) === 1 ? one : more); }
  function toolHref(space, tool, part) { return api.href('admin/tool.html') + '?space=' + encodeURIComponent(space) + '&tool=' + encodeURIComponent(tool) + (part ? '#' + part : ''); }
  function spaceHref(space, part) { return api.href('admin/space.html') + '?space=' + encodeURIComponent(space) + (part ? '#' + part : ''); }

  // What deserves a look in one space. level: 'bad' (people are stopped), 'warn' (act soon), 'note' (good to know).
  function looks(h, forIt) {
    var out = [];
    var used = h.max_rows ? h.rows_used / h.max_rows : 0;
    if (!h.active) { out.push({ level: 'note', text: 'The space is switched off: only its admins and IT can open it.', href: forIt ? api.href('admin/it.html') + '#spaces' : '' }); }
    if (!h.admins) { out.push({ level: 'warn', text: 'No admin is named for this space. IT looks after it until one is named.', href: spaceHref(h.space, 'people') }); }
    if (used >= 1) {
      out.push({ level: 'bad', text: 'All ' + num(h.max_rows) + ' records of this space are used: nothing new can be saved. Delete records that are not needed, or ask IT for more.', href: spaceHref(h.space, 'health') });
    } else if (used >= 0.8) {
      out.push({ level: 'warn', text: Math.round(used * 100) + '% of the space\'s records are used (' + num(h.rows_used) + ' of ' + num(h.max_rows) + '). Ask IT for more before it is full.', href: spaceHref(h.space, 'health') });
    }
    if (h.tools.length >= h.max_tools) { out.push({ level: 'note', text: 'The space has its ' + num(h.max_tools) + ' tools: one more needs more room from IT.', href: spaceHref(h.space, 'health') }); }
    if (h.request_open) {
      out.push(forIt ? { level: 'warn', text: 'The space asks for more room. Answer it on its tile under Spaces.', href: api.href('admin/it.html') + '#spaces' }
        : { level: 'note', text: 'Your request for more room waits for IT.', href: spaceHref(h.space, 'health') });
    }
    h.tools.forEach(function (t) {
      var built = t.live !== null && t.live !== undefined;
      if (!t.active) { out.push({ level: 'note', text: t.name + ' is switched off: people do not see it.', href: spaceHref(h.space, 'tools') }); }
      if (!built && days(t.created_at) >= 7) {
        out.push({ level: 'note', text: t.name + ' was made ' + days(t.created_at) + ' days ago and is not built yet. People see "being prepared".', href: toolHref(h.space, t.id, 'build') });
      }
      if (t.preview !== null && t.preview !== undefined && (!built || t.preview > t.live) && days(t.preview_at) >= 7) {
        out.push({ level: 'note', text: t.name + ': version ' + t.preview + ' was uploaded ' + days(t.preview_at) + ' days ago and is not live. Try it and make it live, or leave it.', href: toolHref(h.space, t.id, 'build') });
      }
      if (built && t.recorded === false) {
        out.push({ level: 'note', text: t.name + ' was uploaded before the site recorded which fields a page uses. Upload its page once more (the same file will do) to be able to take fields out.', href: toolHref(h.space, t.id, 'build') });
      }
      if (t.retired > 0) {
        out.push({ level: 'note', text: t.name + ' keeps ' + many(t.retired, 'field or list taken out', 'fields or lists taken out') + '. Bring them back or delete them for good, under Data.', href: toolHref(h.space, t.id, 'data') });
      }
      if (built && t.tables > 0 && !t.records && days(t.live_at) >= 30) {
        out.push({ level: 'note', text: t.name + ' is live for ' + days(t.live_at) + ' days and nobody has saved anything in it.', href: toolHref(h.space, t.id) });
      }
    });
    return out;
  }

  function worst(list) {
    return list.some(function (l) { return l.level === 'bad'; }) ? 'bad' : list.some(function (l) { return l.level === 'warn'; }) ? 'warn' : list.length ? 'note' : 'ok';
  }

  function verdict(box, list, checkedAt) {
    var state = worst(list);
    var v = ui.el('div', 'hub-verdict' + (state === 'ok' || state === 'note' ? ' is-ok' : state === 'bad' ? ' is-bad' : ' is-warn'));
    v.setAttribute('role', 'status');
    var act = list.filter(function (l) { return l.level !== 'note'; }).length;
    v.appendChild(ui.el('strong', null, state === 'ok' ? 'All is well.' : state === 'note' ? 'All is well. ' + many(list.length, 'thing is', 'things are') + ' good to know.'
      : state === 'bad' ? 'Something stops people from working.' : many(act, 'thing needs', 'things need') + ' a look.'));
    v.appendChild(ui.el('span', null, 'Checked ' + ui.when(checkedAt) + '. These are counts and states; no saved record is read for this page.'));
    box.appendChild(v);
  }

  function stat(row, value, label) {
    var s = ui.el('div', 'dame-stat');
    s.appendChild(ui.el('b', null, value));
    s.appendChild(ui.el('span', null, label));
    row.appendChild(s);
  }

  function lookList(box, list, title) {
    if (!list.length) { return; }
    box.appendChild(ui.el('h3', null, title));
    var ul = ui.el('ul', 'hub-list hub-report hub-health-looks');
    list.forEach(function (l) {
      var li = ui.el('li', l.level === 'bad' ? 'hub-warn' : l.level === 'warn' ? 'hub-health-warn' : '');
      li.appendChild(ui.el('span', null, (l.where ? l.where + ': ' : '') + l.text));
      if (l.href) {
        var a = ui.el('a', 'dame-btn hub-small', 'Open');
        a.href = l.href;
        a.setAttribute('aria-label', 'Open: ' + l.text.slice(0, 80));
        li.appendChild(a);
      }
      ul.appendChild(li);
    });
    box.appendChild(ul);
  }

  function toolState(t) {
    var built = t.live !== null && t.live !== undefined;
    return !t.active ? ['Switched off', ''] : built ? ['Live, version ' + t.live, 'ok'] : ['Not built yet', ''];
  }

  // ---- one space
  function drawSpace(box, h) {
    ui.clear(box);
    var list = looks(h, false);
    verdict(box, list, h.checked_at);
    var row = ui.el('div', 'dame-stats');
    var live = h.tools.filter(function (t) { return t.active && t.live !== null && t.live !== undefined; }).length;
    stat(row, live + ' of ' + h.tools.length, 'tools live');
    // The records of the space are the bar above this box (the room of the space); not said twice.
    stat(row, num(h.members + h.admins), 'people, ' + many(h.admins, 'admin', 'admins') + ' among them');
    stat(row, h.last_change ? ui.when(h.last_change) : 'never', 'last change in this space');
    box.appendChild(row);
    lookList(box, list.filter(function (l) { return l.level !== 'note'; }), 'To look at');
    lookList(box, list.filter(function (l) { return l.level === 'note'; }), 'Good to know');
    box.appendChild(ui.el('h3', null, 'The tools'));
    if (!h.tools.length) { box.appendChild(ui.el('p', 'dame-empty', 'No tool yet. Add one under Tools.')); return; }
    var wrap = ui.el('div', 'hub-scroll');
    var table = ui.el('table', 'dame-table');
    var head = ui.el('tr');
    ['Tool', 'State', 'Records', 'Last saved', 'Live since', ''].forEach(function (x) { head.appendChild(ui.el('th', null, x)); });
    var thead = ui.el('thead');
    thead.appendChild(head);
    table.appendChild(thead);
    var body = ui.el('tbody');
    table.appendChild(body);   // in place before the rows: each cell takes its label from the table's head
    h.tools.forEach(function (t) {
      var st = toolState(t);
      var pill = ui.el('span', 'hub-pill' + (st[1] ? ' hub-pill-ok' : ''), st[0]);
      var open = ui.el('a', 'dame-btn hub-small', 'Open');
      open.href = toolHref(h.space, t.id);
      open.setAttribute('aria-label', 'Open the admin page of ' + t.name);
      ui.addRow(body, [t.name + (t.shared_with ? ' (shared with ' + many(t.shared_with, 'space', 'spaces') + ')' : ''), pill,
        t.tables ? num(t.records) : 'keeps nothing', t.last_saved ? ui.when(t.last_saved) : '', t.live_at ? ui.when(t.live_at) : '', open]);
    });
    wrap.appendChild(table);
    box.appendChild(wrap);
  }

  // ---- the whole site
  function drawSite(box, s) {
    ui.clear(box);
    var list = [];
    var here = api.href('admin/it.html');
    if (s.security.length) {
      list.push({ level: 'bad', text: 'The security check found ' + many(s.security.length, 'problem', 'problems') + ': ' +
        s.security.slice(0, 3).map(function (c) { return c.problem + ' (' + c.object + ')'; }).join('; ') + '. Nothing should be used until this is put right; send these lines to whoever looks after the database.', href: '' });
    }
    if (s.people.pending) { list.push({ level: 'warn', text: many(s.people.pending, 'person waits', 'people wait') + ' for approval.', href: here + '#people' }); }
    if (s.requests_open) { list.push({ level: 'warn', text: many(s.requests_open, 'space asks', 'spaces ask') + ' for more room. Answer on its tile under Spaces.', href: here + '#spaces' }); }
    if (s.people.temp_expired) { list.push({ level: 'note', text: many(s.people.temp_expired, 'temporary password is', 'temporary passwords are') + ' older than 7 days and no longer work. Reset them when the person asks.', href: here + '#people' }); }
    if (s.people.it_admins < 2) { list.push({ level: 'note', text: 'There is one IT admin. Name a second, so that the site is not without one when he is away.', href: here + '#people' }); }
    s.spaces.forEach(function (h) {
      looks(h, true).forEach(function (l) { l.where = h.name; list.push(l); });
    });
    verdict(box, list, s.checked_at);

    var tools = 0, live = 0, records = 0;
    s.spaces.forEach(function (h) {
      tools += h.tools.length;
      live += h.tools.filter(function (t) { return t.active && t.live !== null && t.live !== undefined; }).length;
      records += Number(h.rows_used || 0);
    });
    var row = ui.el('div', 'dame-stats');
    stat(row, num(s.people.active), 'people; ' + num(s.people.signed_in_7d) + ' signed in this week');
    stat(row, num(s.spaces.length), s.spaces.length === 1 ? 'space' : 'spaces');
    stat(row, live + ' of ' + tools, 'tools live');
    stat(row, num(records), 'records saved');
    stat(row, s.security.length ? String(s.security.length) : 'Clean', 'security check');
    stat(row, num(s.audit.last_7d), 'changes this week; ' + num(s.audit.live_7d) + ' go-lives, ' + num(s.audit.exports_7d) + ' exports');
    box.appendChild(row);

    lookList(box, list.filter(function (l) { return l.level !== 'note'; }), 'To look at');
    lookList(box, list.filter(function (l) { return l.level === 'note'; }), 'Good to know');

    box.appendChild(ui.el('h3', null, 'The spaces'));
    if (!s.spaces.length) { box.appendChild(ui.el('p', 'dame-empty', 'No space yet. Add one under Spaces.')); return; }
    var wrap = ui.el('div', 'hub-scroll');
    var table = ui.el('table', 'dame-table');
    var head = ui.el('tr');
    ['Space', 'State', 'Tools live', 'Records', 'People', 'Last change', ''].forEach(function (x) { head.appendChild(ui.el('th', null, x)); });
    var thead = ui.el('thead');
    thead.appendChild(head);
    table.appendChild(thead);
    var body = ui.el('tbody');
    table.appendChild(body);   // in place before the rows: each cell takes its label from the table's head
    s.spaces.forEach(function (h) {
      var mine = looks(h, true);
      var state = worst(mine);
      var act = mine.filter(function (l) { return l.level !== 'note'; }).length;
      var pill = ui.el('span', 'hub-pill' + (state === 'ok' || state === 'note' ? ' hub-pill-ok' : ''),
        !h.active ? 'Switched off' : state === 'bad' ? 'People are stopped' : state === 'warn' ? many(act, 'thing', 'things') + ' to look at' : 'All well');
      var open = ui.el('a', 'dame-btn hub-small', 'Open');
      open.href = spaceHref(h.space, 'health');
      open.setAttribute('aria-label', 'Open the health of ' + h.name);
      var liveHere = h.tools.filter(function (t) { return t.active && t.live !== null && t.live !== undefined; }).length;
      ui.addRow(body, [h.name, pill, liveHere + ' of ' + h.tools.length, num(h.rows_used) + ' of ' + num(h.max_rows),
        num(h.members + h.admins), h.last_change ? ui.when(h.last_change) : '', open]);
    });
    wrap.appendChild(table);
    box.appendChild(wrap);
  }

  // Fetches and draws; a failure is said in the box, the rest of the page goes on.
  async function show(box, again, fetch, draw) {
    async function run() {
      if (again) { again.disabled = true; }
      try {
        draw(box, await fetch());
      } catch (err) {
        ui.clear(box);
        var p = ui.el('p', 'hub-msg hub-warn', (err && err.code === 'server')
          ? 'Health is not switched on in this database. IT pastes db/check.sql: if it says no, the database is older than the site.'
          : ((err && err.message) || 'Health could not be read. Press Check again.'));
        box.appendChild(p);
      }
      if (again) { again.disabled = false; }
    }
    if (again) { again.addEventListener('click', run); }
    await run();
  }

  window.DameHealth = Object.freeze({
    site: function (box, again) { return show(box, again, function () { return api.rpc('dame_health_site', {}); }, drawSite); },
    space: function (box, again, space) { return show(box, again, function () { return api.rpc('dame_health_space', { p_space: space }); }, drawSpace); }
  });
})();
