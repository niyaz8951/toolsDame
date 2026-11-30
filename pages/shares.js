/*
 * pages/shares.js - a tool shown in another space as well: the part of the
 * tool's own side (share, level, who gets it, keepers, end) and the window
 * "Who has this tool" of the other side (a keeper picks people of his space).
 * Serves: contract 3 (Access: one model; the database decides who may share,
 * who is keeper and how high a keeper can go) and 7 (Audit).
 * Loaded by admin/tool.html, admin/space.html and space.html before their
 * own page script.
 * Must not change: this file only shows and asks; every rule is in the
 * database (dame_tool_share_set, dame_tool_share_end, dame_share_keeper_set,
 * dame_share_get, dame_share_person_set). Everything from the database is
 * written with textContent. A keeper never gets a way to the tool's pages,
 * fields, records export or settings from here.
 */
(function () {
  'use strict';

  var api = window.DameApi;
  var ui = window.DameShell;
  if (!ui) { return; }

  var CAN = { read: 'can read', contribute: 'can read and add records' };
  var LEVELS = [['read', 'Read: they see the records'], ['contribute', 'Contribute: they also add records and change their own']];
  var open = {};   // '<space>/<tool>/<with>' -> true: the keepers of that share are unfolded

  function field(label, input) {
    var l = ui.el('label', 'hub-field', label);
    l.appendChild(input);
    return l;
  }
  function select(id, options, value) {
    var s = ui.el('select', 'dame-input');
    if (id) { s.id = id; }
    options.forEach(function (o) {
      var op = ui.el('option', null, o[1]);
      op.value = o[0];
      s.appendChild(op);
    });
    if (value !== undefined) { s.value = value; }
    return s;
  }
  // A database older than the keepers delivery does not know these calls.
  function old(err) { return err && err.status === 404; }
  var OLD = 'Picking people and keepers is not switched on in this database. IT pastes db/check.sql: if it says no, the database is older than the site.';

  // ------------------------------------------------------------------ the tool's own side
  // o.box: where to draw. o.space, o.tool { id, name, shares }. o.others: the other spaces [{ id, name }].
  // o.run(name, args, done): runs one action, reloads and redraws. o.msg(): where to say something.
  // o.reload(): after the "who has it" window closes.
  function owner(o) {
    var t = o.tool;
    var shares = t.shares || [];
    var box = o.box;
    box.appendChild(ui.el('p', 'dame-hint', 'Give ' + t.name + ' to another space as well. Its tile shows there and its people work on the same records as here. ' +
      'Nobody there can change the tool. Records they add count in this space\'s quota.'));
    var list = ui.el('ul', 'hub-list');
    list.id = 'share-list';
    if (!shares.length) { list.appendChild(ui.el('li', 'dame-muted', 'Not shared. Only this space has it.')); }
    shares.forEach(function (h) {
      var key = o.space + '/' + t.id + '/' + h.space;
      var picked = h.mode === 'picked';
      var li = ui.el('li', 'hub-person');
      li.setAttribute('data-share', h.space);
      var who = ui.el('span', 'hub-grow', h.name + (h.active === false ? ' (switched off)' : ''));
      who.appendChild(ui.el('span', null, picked
        ? 'Only people picked by their side. Each ' + (CAN[h.level] || h.level) + ' at most. ' + Number(h.picked || 0) + ' picked.'
        : 'Everyone there ' + (CAN[h.level] || h.level)));
      li.appendChild(who);
      var other = h.level === 'read' ? 'contribute' : 'read';
      var change = ui.el('button', 'dame-btn hub-small', other === 'read' ? 'Make it read only' : 'Let them add records');
      change.type = 'button';
      change.addEventListener('click', function () {
        o.run('dame_tool_share_set', { p_space: o.space, p_tool: t.id, p_with: h.space, p_level: other },
          (picked ? 'The people picked in ' : 'Everyone in ') + h.name + ' now ' + CAN[other] + (picked ? ' at most' : '') + ' in ' + t.name + '.');
      });
      li.appendChild(change);
      if (picked) {
        var more = ui.el('button', 'dame-btn hub-small', open[key] ? 'Hide keepers' : 'Keepers and people');
        more.type = 'button';
        more.setAttribute('data-keepers', h.space);
        more.setAttribute('aria-expanded', String(!!open[key]));
        more.addEventListener('click', function () {
          open[key] = !open[key];
          ui.clear(box);
          owner(o);
        });
        li.appendChild(more);
        var all = ui.confirmButton('Open to everyone there', '', function () {
          open[key] = false;
          o.run('dame_tool_share_set', { p_space: o.space, p_tool: t.id, p_with: h.space, p_level: h.level, p_mode: 'all' },
            'Everyone in ' + h.name + ' now ' + CAN[h.level] + ' in ' + t.name + '. The keepers and their picks are cleared.');
        });
        all.setAttribute('data-open-all', h.space);
        li.appendChild(all);
      } else {
        var narrow = ui.el('button', 'dame-btn hub-small', 'Only picked people');
        narrow.type = 'button';
        narrow.setAttribute('data-pick-only', h.space);
        narrow.addEventListener('click', async function () {
          narrow.disabled = true;
          try {
            await api.rpc('dame_tool_share_set', { p_space: o.space, p_tool: t.id, p_with: h.space, p_level: h.level, p_mode: 'picked' });
            open[key] = true;
            await o.reload('Only people picked in ' + h.name + ' have ' + t.name + ' now. Its space admins pick them; you can name more keepers below.');
          } catch (err) {
            narrow.disabled = false;
            if (old(err)) { ui.say(o.msg(), OLD, 'warn'); } else { ui.sayError(o.msg(), err); }
          }
        });
        li.appendChild(narrow);
      }
      li.appendChild(ui.confirmButton('End share', '', function () {
        open[key] = false;
        o.run('dame_tool_share_end', { p_space: o.space, p_tool: t.id, p_with: h.space },
          t.name + ' is no longer shown in ' + h.name + '. Nothing was deleted.');
      }));
      list.appendChild(li);
      if (picked && open[key]) { list.appendChild(keepersOf(o, h)); }
    });
    box.appendChild(list);

    var taken = {};
    shares.forEach(function (h) { taken[h.space] = true; });
    var others = o.others || [];
    var free = others.filter(function (x) { return !taken[x.id]; });
    if (!free.length) {
      box.appendChild(ui.el('p', 'dame-hint', others.length ? 'It is shared with every other space.' : 'There is no other space yet. IT creates spaces.'));
      return;
    }
    var form = ui.el('form', 'hub-edit');
    form.method = 'post';
    form.noValidate = true;
    form.id = 'share-form';
    form.appendChild(ui.el('p', 'hub-sub', shares.length ? 'Share with one more space' : 'Share with a space'));
    var pickSpace = select('share-space', [['', 'Choose a space']].concat(free.map(function (x) { return [x.id, x.name]; })));
    var pickLevel = select('share-level', LEVELS);
    var pickWho = select('share-who', [['all', 'Everyone in that space'], ['picked', 'Only people picked by their side']]);
    form.appendChild(field('Show this tool in', pickSpace));
    form.appendChild(field('The most they may do', pickLevel));
    form.appendChild(field('Who gets it', pickWho));
    form.appendChild(ui.el('p', 'dame-hint', '"Picked by their side": the admins of that space choose who there gets the tool, up to the level above. You can name more people of that space as keepers to do the same. A keeper only hands out the tool; he cannot change it.'));
    var go = ui.el('button', 'dame-btn hub-small', 'Share');
    go.type = 'submit';
    go.id = 'share-go';
    form.appendChild(go);
    form.addEventListener('submit', async function (ev) {
      ev.preventDefault();
      if (!pickSpace.value) { ui.say(o.msg(), 'Choose the space to share with first.', 'warn'); return; }
      var name = pickSpace.options[pickSpace.selectedIndex].textContent;
      var args = { p_space: o.space, p_tool: t.id, p_with: pickSpace.value, p_level: pickLevel.value };
      if (pickWho.value === 'all') {
        o.run('dame_tool_share_set', args, t.name + ' now also shows in ' + name + '. Everyone there ' + CAN[pickLevel.value] + '.');
        return;
      }
      args.p_mode = 'picked';
      go.disabled = true;
      try {
        await api.rpc('dame_tool_share_set', args);
        open[o.space + '/' + t.id + '/' + args.p_with] = true;
        await o.reload(t.name + ' is shared with ' + name + ' for picked people only. Its space admins pick who gets it; you can name more keepers below.');
      } catch (err) {
        go.disabled = false;
        if (old(err)) { ui.say(o.msg(), OLD, 'warn'); } else { ui.sayError(o.msg(), err); }
      }
    });
    box.appendChild(form);
  }

  // Under a share for picked people: its keepers, a way to name one, and who was picked.
  function keepersOf(o, h) {
    var t = o.tool;
    var li = ui.el('li', 'hub-share-more');
    li.setAttribute('data-share-more', h.space);
    li.appendChild(ui.el('p', 'hub-sub', 'Who picks the people in ' + h.name));
    li.appendChild(ui.el('p', 'dame-hint', 'The admins of ' + h.name + ' always can. Name more people of ' + h.name + ' here if someone else should do it. ' +
      'A keeper gives the tool to people of ' + h.name + ' and takes it away, never above "' + h.level + '". He cannot change the tool, see its settings or export its records.'));
    var list = ui.el('ul', 'hub-list');
    ui.people(list, h.keepers || [], 'No keeper named. The admins of ' + h.name + ' pick.', 'Take away', function (person) {
      o.run('dame_share_keeper_set', { p_space: o.space, p_tool: t.id, p_with: h.space, p_user: person.id, p_on: false },
        person.name + ' is no longer a keeper of ' + t.name + ' in ' + h.name + '. The people already picked keep the tool.');
    });
    li.appendChild(list);
    li.appendChild(ui.picker('Find a person of ' + h.name + ' to name as keeper', 'Name as keeper', function (person) {
      o.run('dame_share_keeper_set', { p_space: o.space, p_tool: t.id, p_with: h.space, p_user: person.id, p_on: true },
        person.name + ' now hands out ' + t.name + ' in ' + h.name + '.');
    }));
    var see = ui.el('button', 'dame-btn hub-small', 'See who was picked (' + Number(h.picked || 0) + ')');
    see.type = 'button';
    see.setAttribute('data-picked', h.space);
    see.addEventListener('click', function () {
      keeper({ space: o.space, tool: t.id, 'with': h.space, back: see, onClose: function () { o.reload(''); } });
    });
    li.appendChild(see);
    return li;
  }

  // ------------------------------------------------------------------ "Who has this tool"
  // o.space, o.tool: the tool at its own address. o.with: the space it is shown in.
  // o.back: the button to give the focus back to. o.onClose(): after closing.
  function keeper(o) {
    var w = ui.dialog({ id: 'keep-win', label: 'Who has this tool', closeText: 'Done', onClose: function () {
      w.drop(o.back);
      if (o.onClose) { o.onClose(); }
    } });
    var args = { p_space: o.space, p_tool: o.tool, p_with: o['with'] };
    var filter = '';

    async function act(person, level, done) {
      ui.say(w.msg, '');
      try {
        await api.rpc('dame_share_person_set', { p_space: o.space, p_tool: o.tool, p_with: o['with'], p_user: person.id, p_level: level });
        await load();
        ui.say(w.msg, done, 'ok');
      } catch (err) {
        await load().catch(function () {});
        ui.sayError(w.msg, err);
      }
    }

    function draw(d) {
      var body = ui.clear(w.body);
      var top = d.level === 'contribute';
      body.appendChild(ui.el('h2', null, 'Who has ' + d.name + ' in ' + d.with_name));
      body.appendChild(ui.el('p', 'dame-muted', d.name + ' belongs to the space ' + d.space_name + '. ' + d.with_name + ' may use it: each person ' + (CAN[d.level] || d.level) + ' at most. ' +
        (d.mode !== 'picked' ? 'Everyone in ' + d.with_name + ' has it; nobody needs to be picked.'
          : d.keeper ? 'You choose who in ' + d.with_name + ' gets it. You cannot change the tool itself: its people in ' + d.space_name + ' do that.'
            : 'The keepers in ' + d.with_name + ' choose who there gets it. You can take a person out.')));
      if (d.mode !== 'picked') { return; }

      var names = (d.admins || []).concat(d.keepers || []).map(function (p) { return p.name; });
      body.appendChild(ui.el('p', 'dame-hint', 'Have it without being picked, as admin or keeper: ' + (names.length ? names.join(', ') : 'nobody') + '.'));

      body.appendChild(ui.el('p', 'hub-sub', 'Picked'));
      var list = ui.el('ul', 'hub-list');
      list.id = 'keep-people';
      ui.people(list, d.people || [], 'Nobody is picked yet.', 'Take away', function (person) {
        act(person, null, person.name + ' no longer has ' + d.name + '.');
      }, function (person) {
        if (!top || !d.keeper) { return ui.el('span', 'dame-muted', CAN[person.level] || person.level); }
        var s = select('', [['read', 'Read'], ['contribute', 'Contribute']], person.level);
        s.setAttribute('aria-label', 'Level of ' + person.name);
        s.addEventListener('change', function () { act(person, s.value, person.name + ' now ' + CAN[s.value] + '.'); });
        return s;
      });
      body.appendChild(list);
      if (!d.keeper) { return; }

      body.appendChild(ui.el('p', 'hub-sub', 'Give it to someone in ' + d.with_name));
      var level = select('keep-level', top ? LEVELS : [LEVELS[0]]);
      body.appendChild(field('Level', level));
      if (!top) { body.appendChild(ui.el('p', 'dame-hint', d.space_name + ' allows "read" here. Ask the people who look after the tool if your people should add records too.')); }
      var find = ui.el('input', 'dame-input');
      find.type = 'search';
      find.id = 'keep-find';
      find.maxLength = 80;
      find.placeholder = 'Type a name to narrow the list';
      find.value = filter;
      body.appendChild(field('People of ' + d.with_name, find));
      var members = ui.el('ul', 'hub-list');
      members.id = 'keep-members';
      body.appendChild(members);
      var has = {};
      (d.people || []).forEach(function (p) { has[p.id] = true; });
      (d.admins || []).concat(d.keepers || []).forEach(function (p) { has[p.id] = true; });
      function fill() {
        ui.clear(members);
        var q = find.value.trim().toLowerCase();
        var free = (d.members || []).filter(function (p) {
          return !has[p.id] && (!q || (p.name || '').toLowerCase().indexOf(q) >= 0 || (p.email || '').toLowerCase().indexOf(q) >= 0);
        });
        if (!free.length) {
          members.appendChild(ui.el('li', 'dame-muted', q ? 'Nobody with this name is left to pick.' : 'Everyone in ' + d.with_name + ' has it already. The space admin adds people to the space.'));
          return;
        }
        free.slice(0, 30).forEach(function (p) {
          var li = ui.el('li', 'hub-person');
          var who = ui.el('span', 'hub-grow', p.name);
          who.appendChild(ui.el('span', null, p.email));
          var btn = ui.el('button', 'dame-btn hub-small', 'Give');
          btn.type = 'button';
          btn.addEventListener('click', function () {
            filter = '';
            act(p, level.value, p.name + ' now ' + CAN[level.value] + ' in ' + d.name + '.');
          });
          li.appendChild(who);
          li.appendChild(btn);
          members.appendChild(li);
        });
        if (free.length > 30) { members.appendChild(ui.el('li', 'dame-muted', (free.length - 30) + ' more. Type a name to find them.')); }
      }
      find.addEventListener('input', function () { filter = find.value; fill(); });
      fill();
    }

    async function load() { draw(await api.rpc('dame_share_get', args)); }
    w.body.appendChild(ui.el('p', 'dame-muted', 'Loading.'));
    load().catch(function (err) {
      ui.clear(w.body);
      if (old(err)) { ui.say(w.msg, OLD, 'warn'); } else { ui.sayError(w.msg, err); }
    });
    w.close.focus();
    return w;
  }

  window.DameShares = { owner: owner, keeper: keeper, CAN: CAN };
})();
