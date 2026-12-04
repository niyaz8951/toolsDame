/*
 * pages/admin-tool.js - the tool admin page: Build (the builder, versions and their download, usage guide), Access
 * (people, managers, spaces); History is one window (ui.history). The Data part (the tables drawn as sheets) is its own file,
 * pages/admin-tool-sheet.js, loaded just before this one.
 * Serves: contract 6 (Releases), 3 (Access), 7 (Audit), and 5 (Data) through
 * the sheet.
 * Must not change: everything from the database is written with textContent;
 * each change calls one dame_* function and then reloads, so the page shows
 * what the database holds; pasted code and chosen files are only read by
 * kit/v1/pack.js in the helper page, never run here; a version with a problem
 * is not uploaded; the starter kit holds no address, key or user data; the
 * fix request is complete in itself (the points, all the rules, the data
 * rules, the page), because the AI that gets it may never have seen the kit;
 * every uploaded page is sent back to the database for its own check
 * (dame_version_scan) before the version is closed, and a version the
 * database has not checked against today's rules is checked from its stored
 * pages before Make live. What the page shows of the guard only explains:
 * the database decides.
 */
(function () {
  'use strict';

  var api = window.DameApi;
  var ui = window.DameShell;
  var sheet = window.DameToolSheet;   // the Data part, in pages/admin-tool-sheet.js
  if (!ui) { return; }

  var space = '';
  var tool = '';
  var act = null;
  var loadAudit = null;
  var packed = null;
  var LEVELS = [['read', 'Read'], ['contribute', 'Contribute'], ['edit', 'Edit'], ['approve', 'Approve']];

  function $(id) { return document.getElementById(id); }

  function toolUrl(preview) {
    return api.href('tool.html') + '?space=' + encodeURIComponent(space) + '&tool=' + encodeURIComponent(tool) + (preview ? '&preview=1' : '');
  }

  function levelSelect(person) {
    var s = ui.el('select', 'dame-input');
    s.setAttribute('aria-label', 'Level of ' + person.name);
    LEVELS.forEach(function (l) {
      var o = ui.el('option', null, l[1]);
      o.value = l[0];
      s.appendChild(o);
    });
    s.value = person.level;
    s.addEventListener('change', function () {
      act('dame_tool_access_set', { p_space: space, p_tool: tool, p_user: person.id, p_level: s.value },
        person.name + ' now has the level ' + s.value + '.');
    });
    return s;
  }

  function size(bytes) {
    return bytes < 1024 * 1024 ? Math.max(1, Math.round(bytes / 1024)) + ' KB' : (bytes / 1024 / 1024).toFixed(1) + ' MB';
  }

  // What the site's check says of a version, in two words (db/10_guard.sql, core.version_check_state).
  var CHECK_PILL = {
    hold: ['Waits for IT', 'hub-pill hub-pill-warn'], refuse: ['Refused by the check', 'hub-pill hub-pill-bad'],
    cleared: ['Let through by IT', 'hub-pill'], unchecked: ['Not checked yet', 'hub-pill'], old: ['Checked with older rules', 'hub-pill']
  };

  function versionRow(body, v, state) {
    var pills = ui.el('span');
    if (v.version === state.live) { pills.appendChild(ui.el('span', 'hub-pill hub-pill-ok', 'Live')); }
    if (v.version === state.preview) { pills.appendChild(ui.el('span', 'hub-pill', 'Preview')); }
    if (CHECK_PILL[v.check]) { pills.appendChild(ui.el('span', CHECK_PILL[v.check][1], CHECK_PILL[v.check][0])); }
    var does = ui.el('div', 'hub-actions');
    if (v.version !== state.preview && v.version !== state.live) {
      var pre = ui.el('button', 'dame-btn hub-small', 'Preview this');
      pre.type = 'button';
      pre.addEventListener('click', function () {
        pre.disabled = true;
        act('dame_version_preview', { p_space: space, p_tool: tool, p_version: v.version }, 'Version ' + v.version + ' is now the preview. Press Open the preview.');
      });
      does.appendChild(pre);
    }
    if (v.version !== state.live && v.check !== 'hold' && v.check !== 'refuse') {
      var back = state.live !== null && v.version < state.live;
      does.appendChild(ui.confirmButton(back ? 'Roll back to this' : 'Make live', '', function () {
        goLive(v.version, back ? 'Rolled back: version ' + v.version + ' is live again.' : 'Version ' + v.version + ' is live. Everyone with the tool gets it now.');
      }));
    }
    var get = ui.el('button', 'dame-btn hub-small', 'Download');
    get.type = 'button';
    get.setAttribute('aria-label', 'Download the code of version ' + v.version);
    get.addEventListener('click', function () { download(v.version, get); });
    does.appendChild(get);
    ui.addRow(body, [v.version + (v.note ? ': ' + v.note : ''), ui.when(v.at), v.by, pills, does]);
  }

  async function load() {
    // The four questions go out together; the page waits for the slowest, not for the sum.
    var asked = [api.rpc('dame_tool_admin_get', { p_space: space, p_tool: tool }), api.rpc('dame_versions_list', { p_space: space, p_tool: tool }), sheet.showTables(),
      api.rpc('dame_removed_list', { p_space: space, p_tool: tool }).catch(function () { return []; })];
    var got = await Promise.all(asked);
    var t = got[0];
    document.title = t.name + ' admin - DAME';
    ui.titled($('title'), t.icon, t.name + ': admin');
    toolName = t.name;
    toolText = t.description || '';
    $('text').textContent = (t.description ? t.description.replace(/[.!?]?\s*$/, '. ') : '') + 'In ' + t.space_name + '. ' +
      (t.active ? '' : 'This tool is switched off: only its managers and the space admins can open it. ') +
      (t.space_active ? '' : 'The space is switched off by IT.');
    $('open-text').textContent = t.open_to_space
      ? 'Everyone in the space has this tool at the level "' + t.open_level + '". People named here can have a higher level.'
      : 'Only the people named here can open this tool.';
    var state = got[1];
    lastState = state;
    // Which tables and columns the page people use declares: read in the background, the marks appear when it is there.
    sheet.readUsed(state.live, state.preview).catch(function () {});
    // The way back is the page the person came from. A tool's manager need not be a space admin, so the
    // space admin page is offered only to a person who came from it. Otherwise: the tool itself, or,
    // while it is not built yet, the space it sits in.
    var q = '?space=' + encodeURIComponent(space);
    if (t.is_space_admin && ui.cameFrom('admin/space.html')) {
      $('back').href = api.href('admin/space.html') + q;
      $('back').textContent = 'Back to the space admin page';
    } else if (state.live !== null || ui.cameFrom('tool.html')) {
      $('back').href = toolUrl(false);
      $('back').textContent = 'Back to the tool';
    } else {
      $('back').href = api.href('space.html') + q;
      $('back').textContent = 'Back to the space';
    }

    // One line and one or two buttons; the list of versions only once there are two (F-91W review).
    var byNo = {};
    state.versions.forEach(function (v) { byNo[v.version] = v; });
    var waiting = state.preview !== null && state.preview !== state.live;
    // A preview the site's check held back (or refused under newer rules) cannot go live: the guard box says why.
    var blocked = waiting && byNo[state.preview] && (byNo[state.preview].check === 'hold' || byNo[state.preview].check === 'refuse');
    $('ver-state').textContent = state.live === null
      ? (waiting ? 'Uploaded, not live yet. Try it with Open the preview, then press Make live. Until then people see "being prepared".'
        : 'Not built yet: people who have this tool see "being prepared".')
      : 'Live: the page uploaded ' + (byNo[state.live] ? ui.when(byNo[state.live].at) : 'last') + '.' +
        (waiting ? (blocked ? ' A new page is waiting for IT: see below.' : ' A new page is waiting: try it with Open the preview, then press Make live.') : '');
    var liveBtn = ui.clear($('ver-live-btn'));
    if (waiting && !blocked) {
      liveBtn.appendChild(ui.confirmButton('Make live', 'dame-btn-primary', function () {
        goLive(state.preview, 'Version ' + state.preview + ' is live. Everyone with the tool gets it now.');
      }));
    }
    // Undo last change: the version before the live one comes back.
    var before = state.versions.map(function (v) { return v.version; })
      .filter(function (n) { return state.live !== null && n < state.live; }).sort(function (x, y) { return y - x; })[0];
    var undo = ui.clear($('ver-undo'));
    if (before !== undefined) {
      undo.appendChild(ui.confirmButton('Undo last change', '', function () {
        goLive(before, 'Undone: the page before is live again.');
      }));
    }
    $('ver-all').hidden = state.versions.length < 2;
    // The usage guide comes inside the page: before the first upload there is nothing to read or change.
    $('guide-fold').hidden = state.versions.length === 0 && !currentGuide;
    $('ver-all-sum').textContent = 'All versions (' + state.versions.length + ')';
    $('open-live').href = toolUrl(false);
    $('open-live').hidden = state.live === null;
    $('open-preview').href = toolUrl(true);
    $('open-preview').hidden = state.preview === null;
    // Until the tool is live, the information button asks to be pressed: it explains everything about building a tool.
    ui.info(null, state.live === null);
    isLive = state.live !== null;
    // The page people use (or, before the first go-live, the preview): "Improve this tool" works on it.
    builtVersion = state.live !== null ? state.live : state.preview;
    $('ver-download').hidden = builtVersion === null;
    if (!way) { show(); }
    var body = ui.clear($('versions'));
    state.versions.forEach(function (v) { versionRow(body, v, state); });
    guardBox(state, got[3]);

    // Spaces: the tool shown in another space as well. Whoever looks after the tool shares it,
    // names the keepers of the other space and ends the share (pages/shares.js).
    window.DameShares.owner({
      box: ui.clear($('spaces-box')), space: space, tool: t, others: t.spaces || [], run: act,
      msg: function () { return $('msg'); },
      reload: async function (said) {
        await load();
        if (said) { ui.say($('msg'), said, 'ok'); $('msg').scrollIntoView({ block: 'nearest' }); }
      }
    });
    ui.people($('access'), t.access, 'Nobody is named yet.', 'Take away', function (person) {
      act('dame_tool_access_set', { p_space: space, p_tool: tool, p_user: person.id, p_level: null },
        person.name + ' no longer has access by name.');
    }, levelSelect);
    ui.people($('managers'), t.managers, 'No manager. The space admins look after this tool.', '', null);
    await loadAudit();
  }

  // ------------------------------------------------------------------ the guard (db/10_guard.sql)
  // The database checks every page itself and watches what a live tool does to the data. This part
  // only says what it found and offers the next step; every button calls one dame_* function, which
  // decides. The IT buttons are shown to IT only; the database refuses them for anyone else.

  var lastState = null;     // dame_versions_list as last read: each version's check and its pages
  var guardAction = null;   // what the guard's button does now: { kind: clear | unpause | pause, version }
  var pausing = false;      // IT pressed "Pause this tool"

  // Has the database check a version again from its stored pages (it went live before the site
  // checked pages itself, or was checked with older rules). Only the tool's own stored pages are
  // read and sent back to the database, which proves each one is the stored file before checking.
  async function recheck(version) {
    var v = ((lastState && lastState.versions) || []).filter(function (x) { return x.version === version; })[0];
    if (!v) { throw { name: 'DameError', message: 'This version was not found. Reload the page.' }; }
    for (var i = 0; i < v.files.length; i += 1) {
      var bytes = await api.fileBytes(space + '/' + tool + '/' + version + '/' + v.files[i].name);
      await api.rpc('dame_version_scan', { p_space: space, p_tool: tool, p_version: version, p_page: v.files[i].name,
        p_html: new TextDecoder('utf-8').decode(bytes) });
    }
  }

  // Make live (and roll back, and undo): a version not checked against today's rules is checked first.
  async function goLive(version, done) {
    ui.say($('msg'), '');
    try {
      try {
        await api.rpc('dame_version_make_live', { p_space: space, p_tool: tool, p_version: version });
      } catch (err) {
        if (!err || err.code !== 'not_checked') { throw err; }
        ui.say($('msg'), 'The site checks version ' + version + ' first. A moment, please.', '');
        await recheck(version);
        await api.rpc('dame_version_make_live', { p_space: space, p_tool: tool, p_version: version });
      }
      await load();
      ui.say($('msg'), done, 'ok');
    } catch (err) {
      await load().catch(function () {});
      ui.sayError($('msg'), err);
    }
    $('msg').scrollIntoView({ block: 'nearest' });
  }

  async function guardRun(fn, done) {
    ui.say($('msg'), '');
    try {
      await fn();
      pausing = false;
      await load();
      ui.say($('msg'), done, 'ok');
    } catch (err) {
      await load().catch(function () {});
      ui.sayError($('msg'), err);
    }
    $('msg').scrollIntoView({ block: 'nearest' });
  }

  // ------------------------------------------------------------------ download the code (owner, 2026-12-04)
  // A version's stored pages as one zip, so a manager can change them on his own computer and bring
  // the zip back with "I have an HTML page": the same check, preview and Make live as any upload.
  // There is no editing on the site. The store already lets whoever looks after the tool read every
  // version (dame_file_allowed, db/06_releases.sql); this adds no right and no database call. The
  // pages are read as bytes and packed: nothing in them is shown or run on this page. Each page is
  // proved against the fingerprint fixed at upload, so the zip is exactly what was checked.

  var CRC_TABLE = null;
  function crc32(bytes) {
    if (!CRC_TABLE) {
      CRC_TABLE = new Uint32Array(256);
      for (var n = 0; n < 256; n += 1) {
        var c = n;
        for (var k = 0; k < 8; k += 1) { c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; }
        CRC_TABLE[n] = c >>> 0;
      }
    }
    var crc = 0xffffffff;
    for (var i = 0; i < bytes.length; i += 1) { crc = CRC_TABLE[(crc ^ bytes[i]) & 0xff] ^ (crc >>> 8); }
    return (crc ^ 0xffffffff) >>> 0;
  }

  // The browser's own packing; where it has none, the file is stored as it is (a zip allows both).
  async function deflate(bytes) {
    if (typeof CompressionStream !== 'function') { return null; }
    try {
      var stream = new Blob([bytes]).stream().pipeThrough(new CompressionStream('deflate-raw'));
      return new Uint8Array(await new Response(stream).arrayBuffer());
    } catch (e) {
      return null;
    }
  }

  // A plain zip, as a computer's "compress" makes it: files = [{ name, bytes }], all at the top.
  async function zipOf(files) {
    var now = new Date();
    var time = (now.getHours() << 11) | (now.getMinutes() << 5) | (now.getSeconds() >> 1);
    var date = ((now.getFullYear() - 1980) << 9) | ((now.getMonth() + 1) << 5) | now.getDate();
    var parts = [];
    var central = [];
    var at = 0;
    var dirSize = 0;
    for (var i = 0; i < files.length; i += 1) {
      var name = new TextEncoder().encode(files[i].name);
      var raw = files[i].bytes;
      var packedBytes = await deflate(raw);
      var method = packedBytes && packedBytes.length < raw.length ? 8 : 0;
      var data = method === 8 ? packedBytes : raw;
      var crc = crc32(raw);
      var head = new DataView(new ArrayBuffer(30));
      head.setUint32(0, 0x04034b50, true); head.setUint16(4, 20, true); head.setUint16(6, 0x0800, true);
      head.setUint16(8, method, true); head.setUint16(10, time, true); head.setUint16(12, date, true);
      head.setUint32(14, crc, true); head.setUint32(18, data.length, true); head.setUint32(22, raw.length, true);
      head.setUint16(26, name.length, true);
      var cen = new DataView(new ArrayBuffer(46));
      cen.setUint32(0, 0x02014b50, true); cen.setUint16(4, 20, true); cen.setUint16(6, 20, true); cen.setUint16(8, 0x0800, true);
      cen.setUint16(10, method, true); cen.setUint16(12, time, true); cen.setUint16(14, date, true);
      cen.setUint32(16, crc, true); cen.setUint32(20, data.length, true); cen.setUint32(24, raw.length, true);
      cen.setUint16(28, name.length, true); cen.setUint32(42, at, true);
      parts.push(head.buffer, name, data);
      central.push(cen.buffer, name);
      at += 30 + name.length + data.length;
      dirSize += 46 + name.length;
    }
    var end = new DataView(new ArrayBuffer(22));
    end.setUint32(0, 0x06054b50, true); end.setUint16(8, files.length, true); end.setUint16(10, files.length, true);
    end.setUint32(12, dirSize, true); end.setUint32(16, at, true);
    return new Blob(parts.concat(central, [end.buffer]), { type: 'application/zip' });
  }

  async function download(version, button) {
    var v = ((lastState && lastState.versions) || []).filter(function (x) { return x.version === version; })[0];
    if (!v) { ui.say($('msg'), 'This version was not found. Reload the page.', 'warn'); return; }
    var name = tool + '-v' + version + '.zip';
    if (button) { button.disabled = true; }
    ui.say($('msg'), 'Packing version ' + version + '. A moment, please.', '');
    try {
      var files = [];
      for (var i = 0; i < v.files.length; i += 1) {
        var bytes = new Uint8Array(await api.fileBytes(space + '/' + tool + '/' + version + '/' + v.files[i].name));
        var sha = Array.prototype.map.call(new Uint8Array(await crypto.subtle.digest('SHA-256', bytes)),
          function (b) { return ('0' + b.toString(16)).slice(-2); }).join('');
        if (sha !== v.files[i].sha256) {
          throw { name: 'DameError', message: 'The stored page ' + v.files[i].name + ' of version ' + version + ' is not the one that was uploaded. Nothing was downloaded. Tell an IT admin.' };
        }
        files.push({ name: v.files[i].name, bytes: bytes });
      }
      saveFile(name, await zipOf(files), 'application/zip');
      ui.say($('msg'), 'The file ' + name + ' is in your downloads: the ' + (files.length === 1 ? 'page' : files.length + ' pages') +
        ' of version ' + version + '. To change the tool: open the zip, change the page, and bring the zip (or the page) back here with ' +
        '"I have an HTML page". It is checked like any upload, and people keep the tool as it is until you press Make live.', 'ok');
    } catch (err) {
      ui.sayError($('msg'), err);
    }
    if (button) { button.disabled = false; }
    $('msg').scrollIntoView({ block: 'nearest' });
  }

  function when2(iso) { return iso ? ui.when(iso) : ''; }

  // The guard's box: what the site's check found, a pause, deleted records to put back. Plain words only.
  function guardBox(state, removed) {
    var g = state.guard || {};
    var byNo = {};
    state.versions.forEach(function (v) { byNo[v.version] = v; });
    var pv = state.preview !== null && state.preview !== state.live ? byNo[state.preview] : null;
    var lv = state.live !== null ? byNo[state.live] : null;
    var lines = [];
    var found = [];
    var check = null;
    guardAction = null;
    function findings(v) {
      (v.findings || []).forEach(function (f) {
        var line = 'The page ' + (f.page && f.page !== 'index.html' ? f.page + ' ' : '') + f.says + (f.seen ? ' (It says: ' + f.seen + ')' : '');
        if (found.indexOf(line) < 0) { found.push(line); }
      });
    }
    if (g.paused) {
      lines.push((g.paused_by_site ? 'This tool is paused by the site, since ' : 'This tool is paused by IT, since ') + when2(g.paused_at) + ': ' + (g.paused_why || '') +
        ' Nobody can open it or save in it until IT starts it again.' + (state.it ? '' : ' You can still try the preview. If the page before was fine, Undo last change brings it back; IT then starts the tool again.'));
      if (state.it) { guardAction = { kind: 'unpause', label: 'Start the tool again', ask: 'In one sentence, what you looked at and why the tool may run again' }; }
    }
    if (pv && pv.check === 'hold') {
      lines.push('Version ' + pv.version + ' waits for IT before it can go live. The site\'s check found something that hides what the code does:');
      findings(pv);
      if (state.it && pv.mine) {
        lines.push('You uploaded it yourself: another IT admin looks at it and lets it through.');
      } else if (state.it && !guardAction) {
        guardAction = { kind: 'clear', version: pv.version, label: 'Let version ' + pv.version + ' go live', ask: 'In one sentence, what you looked at and why it may go live' };
      } else if (!state.it) {
        lines.push('An IT admin sees it under Health and looks at it. Meanwhile you can try it in the preview, or give the AI the points above and upload its new page.');
      }
    } else if (pv && pv.check === 'refuse') {
      lines.push('Version ' + pv.version + ' breaks a rule the site\'s check gained after it was uploaded. It cannot go live:');
      findings(pv);
    }
    if (lv && (lv.check === 'refuse' || lv.check === 'hold')) {
      lines.push('The page that is live now breaks a rule the site\'s check gained after it went live:');
      findings(lv);
      lines.push(state.it ? 'You decide whether to pause the tool while its manager brings a new page.' : 'IT decides whether to pause it. Give the AI the points above and upload its new page.');
    }
    if (lv && (lv.check === 'unchecked' || lv.check === 'old')) {
      lines.push(lv.check === 'old' ? 'The page that is live now was checked with older rules. Press "Check it now": the site checks it against today\'s rules.'
        : 'The page that is live now went live before the site checked every page itself. Press "Check it now": it takes a moment and changes nothing for the people using it.');
      check = state.live;
    }
    if (pausing && state.it && !g.paused) {
      lines.push('Pausing stops the tool for everyone at once: nobody can open it or save in it until IT starts it again. Nothing saved is lost.');
      guardAction = { kind: 'pause', label: 'Pause now', ask: 'In one sentence, why the tool is paused (the people who use it see this)' };
    }
    var list = ui.clear($('guard-removed'));
    (removed || []).forEach(function (r) {
      var li = ui.el('li');
      li.appendChild(ui.el('span', null, r.name + ' deleted ' + r.count + (r.count === 1 ? ' record' : ' records') + ' of this tool, the last ' + when2(r.last) +
        '. The site keeps deleted records 30 days.'));
      li.appendChild(ui.confirmButton('Put ' + (r.count === 1 ? 'it' : 'them') + ' back', '', function () {
        guardRun(function () { return api.rpc('dame_removed_restore', { p_space: space, p_tool: tool, p_by: r.by }); },
          'The records ' + r.name + ' deleted are back where they were.');
      }));
      list.appendChild(li);
    });
    list.hidden = !(removed || []).length;
    $('guard-text').textContent = lines.join(' ');
    var ul = ui.clear($('guard-found'));
    found.forEach(function (f) { ul.appendChild(ui.el('li', 'hub-warn', f)); });
    ul.hidden = !found.length;
    $('guard-it').hidden = !guardAction;
    if (guardAction) {
      $('guard-go').textContent = guardAction.label;
      $('guard-note-label').textContent = guardAction.ask;
    }
    $('guard-check-row').hidden = check === null;
    $('guard-check').dataset.version = check === null ? '' : String(check);
    $('guard').hidden = !lines.length && !(removed || []).length;
    $('guard-pause').hidden = !state.it || !!g.paused || pausing;
  }

  function guardWire() {
    $('guard-pause').addEventListener('click', function () {
      pausing = true;
      if (lastState) { load().then(function () { $('guard-note').focus(); }).catch(function () {}); }
    });
    $('guard-check').addEventListener('click', function () {
      var v = Number($('guard-check').dataset.version);
      $('guard-check').disabled = true;
      guardRun(function () { return recheck(v); }, 'The site checked the live page against today\'s rules.').then(function () { $('guard-check').disabled = false; });
    });
    $('guard-go').addEventListener('click', function () {
      var a = guardAction;
      var note = $('guard-note').value;
      if (!a) { return; }
      $('guard-go').disabled = true;
      var call = function () {
        return a.kind === 'clear' ? api.rpc('dame_version_clear', { p_space: space, p_tool: tool, p_version: a.version, p_note: note })
          : a.kind === 'unpause' ? api.rpc('dame_tool_unpause', { p_space: space, p_tool: tool, p_note: note })
            : api.rpc('dame_tool_pause', { p_space: space, p_tool: tool, p_why: note });
      };
      guardRun(call, a.kind === 'clear' ? 'Version ' + a.version + ' may go live now. Its manager presses Make live.'
        : a.kind === 'unpause' ? 'The tool runs again. People can open it now.' : 'The tool is paused. Nobody can open it until IT starts it again.')
        .then(function () { $('guard-go').disabled = false; $('guard-note').value = ''; });
    });
  }

  // ------------------------------------------------------------------ the builder
  // Step 1 and 2: the person's description and the starter kit made from it.

  var shelf = [];          // libraries on the shelf, from kit/v1/lib/index.json
  var template = '';       // kit/ai-prompt.md
  var fixTemplate = '';    // kit/ai-fix.md
  var lastNotes = [];
  var lastKeeps = false;   // the checked page keeps or fetches data somewhere
  var MAX_OWN_CSS = 3000;  // the same number as in kit/v1/pack.js
  var MAX_PASTE = 120000;  // a longer page is attached to the AI as a file instead of pasted into the request
  var starter = '';        // kit/starter/index.html, without its repo note
  var toolName = '';
  var isLive = false;
  var builtVersion = null;  // the version "Improve this tool" works on, or null while nothing is built
  var improveTemplate = ''; // kit/ai-improve.md
  var builtPage = '';       // index.html of that version, as text
  var imp = { kind: '', applied: false, sent: false };   // the answers of "Improve this tool"
  var toolText = '';
  var aiMode = 'prompt';
  var lastProblems = [];
  var tables = [];         // this tool's tables, as the database lists them
  var plan = null;         // what the checked page still needs: { create: [], add: [], clash: [] }
  var wanted = [];         // the tables of the checked page, with the columns the person added
  var undeclared = [];     // tables the page's code names but neither the page lists nor the tool has
  var extras = {};         // columns added in the review window: { table: [ { name, type, choices } ] }
  var sourceText = '';     // the page as text, when the check was of one page: added columns are written into it
  var focus = null;        // the review window, while it is open
  var newColumns = [];     // columns added in the review window that the page has no field for yet
  var currentGuide = '';   // the usage guide saved for this tool, as the Usage guide (under Build) shows it
  var pageGuide = '';      // the usage guide the checked page carries (its dame-guide block)

  function draftKey() { return 'dame.brief.' + space + '.' + tool; }

  // The description is kept in this browser only, so a reload does not lose it.
  function saveDraft() {
    try {
      localStorage.setItem(draftKey(), JSON.stringify({ brief: $('brief').value, needs: chosenLibs(), csv: $('need-csv').checked,
        data: $('need-data').checked ? 'yes' : ($('save-no').checked ? 'no' : ''), share: shareAnswer() }));
    } catch (e) { /* not kept; nothing depends on it */ }
  }

  function loadDraft() {
    try {
      var d = JSON.parse(localStorage.getItem(draftKey()) || '{}');
      $('brief').value = String(d.brief || '').slice(0, 4000);
      $('need-data').checked = d.data === 'yes';
      $('save-no').checked = d.data === 'no';
      $('need-csv').checked = !!d.csv;
      var box = $('share-' + String(d.share || '').replace(/[^a-z]/g, ''));
      if (box) { box.checked = true; }
      (d.needs || []).forEach(function (id) {
        var box = document.querySelector('#needs input[value="' + String(id).replace(/[^a-z0-9-]/g, '') + '"]');
        if (box) { box.checked = true; }
      });
    } catch (e) { /* no draft */ }
  }

  // Who sees the saved records, as answered in the guide: team, private or reference.
  function shareAnswer() {
    var on = document.querySelector('input[name=share]:checked');
    return on ? on.value : 'team';
  }
  // The sharing of the table, as the database names it. "report" is a private table whose records
  // the tool's managers may also see and export; people are told so in the tool.
  function share() { return shareAnswer() === 'report' ? 'private' : shareAnswer(); }
  function shareReport() { return shareAnswer() === 'report'; }

  var SHARE_SAID = { team: 'the whole team sees all records', 'private': 'each person sees only his own records', reference: 'everyone reads, the tool\'s managers change',
    report: 'each person sees only his own records; the tool\'s managers can see and export all of them for reports' };

  function chosenLibs() {
    return Array.prototype.map.call(document.querySelectorAll('#needs input[type=checkbox]:checked'), function (b) { return b.value; });
  }

  // The tables tools work with: not the retired ones, and without their retired fields.
  function liveTables() {
    return tables.filter(function (t) { return !t.retired_at; }).map(function (t) {
      return { name: t.name, sharing: t.sharing, report: !!t.report, columns: t.columns.filter(function (c) { return !c.retired; }) };
    });
  }

  // "bids (team): project text, status choice (open, won, lost)"
  function describe(t) {
    return t.name + ' (' + t.sharing + (t.report ? ', managers see all' : '') + '): ' + t.columns.map(function (c) {
      return c.name + ' ' + c.type + (c.choices ? ' (' + c.choices.join(', ') + ')' : '');
    }).join(', ');
  }

  // The tables as a page declares them -> as the database takes them.
  function fromManifest(manifest) {
    return Object.keys(manifest.tables).map(function (name) {
      var t = manifest.tables[name] || {};
      var cols = (t.columns && typeof t.columns === 'object') ? t.columns : {};
      return { name: name, sharing: t.sharing, report: t.sharing === 'private' && t.report === true, columns: Object.keys(cols).map(function (c) {
        var type = cols[c];
        return (type && typeof type === 'object') ? { name: c, type: 'choice', choices: type.choice } : { name: c, type: type };
      }) };
    });
  }

  // ...and back: this tool's own tables as a page declares them.
  function toManifest(list) {
    var out = { dame: 1, tables: {} };
    list.forEach(function (t) {
      var cols = {};
      t.columns.forEach(function (c) { cols[c.name] = c.type === 'choice' ? { choice: c.choices } : c.type; });
      out.tables[t.name] = t.report ? { sharing: t.sharing, report: true, columns: cols } : { sharing: t.sharing, columns: cols };
    });
    return out;
  }

  // What the site tells the AI about keeping data.
  function dataText() {
    return '## Keeping data: tables of this site\n' +
      'Declare every table in the head, right after the kit lines, in exactly this block (the site reads it and makes the tables):\n' +
      '```html\n<script type="application/json" id="dame-tables">\n' +
      '{ "dame": 1, "tables": { "bids": { "sharing": "team", "columns": { "project": "text", "capacity_kw": "number", "due": "date", "status": { "choice": ["open", "won", "lost"] } } } } }\n' +
      '</script>\n```\n' +
      '- Names: a small letter, then small letters, digits or underscore.\n' +
      '- Types: `text` (to 1000 characters), `longtext`, `number`, `bool`, `date` (`2026-12-31`), `{ "choice": ["a", "b"] }`, `person` (an id from `Dame.people()`), `json`.\n' +
      '- Sharing: `team` = everyone with the tool sees all rows; `private` = each person only his own; `reference` = everyone reads, managers change. Asked for here: `' + share() + '` (' + SHARE_SAID[shareAnswer()] + ').\n' +
      (shareReport() ? '- Add `"report": true` to that table, next to `"sharing": "private"`: the tool\'s managers can then see and export everyone\'s records on the site. The tool must tell people so in one plain line near the form: "Only you see your records here. The people who look after this tool can also see and export them."\n'
        : '- `"report": true` next to `"sharing": "private"` would let the tool\'s managers see and export everyone\'s records. Do not add it unless asked: it was not asked for here.\n') +
      '- Every row also has `id`, `owner`, `created_at`, `updated_at`, `updated_by`, set by the site; never send them. An empty field: leave it out or send `null`.\n' +
      '- `const t = Dame.table(\'bids\');` then `await t.list({ where: { status: \'open\' }, sort: \'-due\', limit: 100 })` (at most 1000 rows; exact matches only), `t.get(id)`, `t.add({ project: \'A\' })`, `t.update(id, { status: \'won\' })`, `t.remove(id)`.\n' +
      '- Levels (`me.level`): `read` sees; `contribute` adds and changes his own; `edit` changes anyone\'s; `approve` also deletes. Hide what the level does not allow. Every call can fail: catch it and show `error.message` on the page.\n' +
      (liveTables().length ? '- This tool already has these tables; use them unchanged: ' + liveTables().map(describe).join('; ') + '.\n' : '') + '\n' +
      '## A tool that saves data works like any app\n' +
      'The site refuses a page that only adds rows. So:\n' +
      '- On opening, show the saved records: a `dame-table`, newest first, with a count and a search box; a `dame-empty` line when there are none.\n' +
      '- Each record opens ("Change"): ALL its values go back into the form, every tick box, choice and note as it was left.\n' +
      '- Save on an opened record is `t.update(row.id, values)`, never a second record. "New" empties the form.\n' +
      '- One column per field of the form; a list of tick boxes is one `bool` column per box. What is calculated is shown, not saved.\n' +
      '- After a save, read the list again and say "Saved." Show who added a record and when (`row.owner` with `Dame.people()`, `row.updated_at`).\n' +
      '- Delete is a second button ("Delete", then "Press again to delete"), only for people who may delete.\n' +
      '- Two people may work on one record. When someone else changed it meanwhile, `t.update` fails with `error.code === \'changed\'` and nothing is written: read the list again, show the message, keep what the person typed, and let him save again.\n' +
      '- Take the fields from the site: `const fields = await Dame.fields(\'bids\')` gives `[{ name, type, choices, label, help, hidden, required }]` in order. Build form, list, search and download from it: `label` on screen, `help` under the field, skip `hidden`, check `required` before saving. If the call fails, use the list of tables in the page.\n\n';
  }

  async function text(path) {
    var res = await fetch(api.href(path), { cache: 'no-cache', credentials: 'omit' });
    if (!res.ok) { throw new Error('The site could not load ' + path + '. Reload the page.'); }
    return res.text();
  }

  // The starter page with this tool's name in it. Angle brackets in a name stay text.
  // The page every new tool starts from, with this tool's name.
  function starterPage(withData) {
    var safe = toolName.replace(/[<>&]/g, ' ');
    // The AI always gets the short page: the long tracker made the instructions heavy, and some AIs
    // refuse to write out long files they were handed. How a data tool works is said in words instead.
    return starter.split('{{TOOL}}').join(safe);
  }

  // The starter kit: the prompt template with this tool, the description and the chosen libraries filled in.
  // o (all optional): { brief, data, libs, plain } - the fix request fills these from the checked page.
  function starterKit(o) {
    o = o || {};
    var withData = o.data === undefined ? $('need-data').checked : o.data;
    var libs = o.libs || shelf.filter(function (l) { return chosenLibs().indexOf(l.id) >= 0; });
    var head = ['   `<link rel="stylesheet" href="/_dame/v1/dame.css">`', '   `<script src="/_dame/v1/dame.js"></script>`']
      .concat(libs.map(function (l) { return '   `' + l.line + '`'; })).join('\n');
    var libText = libs.map(function (l) {
      return '## Library: ' + l.name + ' ' + l.version + ' (' + l.use + ')\nThe site provides it; load it with the line above and nothing else.\n' +
        l.how.map(function (h) { return '- ' + h; }).join('\n') + '\n\n';
    }).join('');
    var brief = o.brief || $('brief').value.trim() || '(Describe here what the tool should do: who uses it, what goes in, what comes out.)';
    var page = starterPage(withData);
    if (libs.length) {
      page = page.replace('<script src="/_dame/v1/dame.js"></script>',
        '<script src="/_dame/v1/dame.js"></script>\n' + libs.map(function (l) { return l.line; }).join('\n'));
    }
    // Text files need no library: said in words, beside the libraries.
    var csv = (o.csv === undefined ? $('need-csv').checked : o.csv)
      ? '## Files: CSV and text\nNo library is needed. Read a chosen file with `await file.text()` and split it into lines and fields yourself (mind quoted fields with commas). Save with `Dame.download(\'result.csv\', text)`; start the text with \'\\uFEFF\' so Excel reads accents right.\n\n'
      : '';
    return template
      .split('{{TOOL}}').join(toolName)
      .split('{{BRIEF}}').join(brief)
      .split('{{HEAD}}').join(head)
      .split('{{DATARULE}}').join(withData ? 'To keep data use the tables of this site, as described below.'
        : 'This tool saves nothing: it works with what the person types or the files he chooses, and gives results on screen or as a download. Do not use `Dame.table`.')
      .split('{{DATA}}').join(withData ? dataText() : '')
      .split('{{LIBS}}').join(libText + csv)
      .split('{{STARTER}}').join(page);
  }

  async function copy(textToCopy, button, done, pre) {
    try {
      await navigator.clipboard.writeText(textToCopy);
      var old = button.textContent;
      button.textContent = done;
      setTimeout(function () { button.textContent = old; }, 2500);
    } catch (e) {
      // The browser did not allow copying: show the text so it can be copied by hand.
      pre = pre || $('kit-pre');
      pre.textContent = textToCopy;
      pre.hidden = false;
      ui.say($('msg'), 'The browser did not allow copying. The text is shown below: select all of it and copy it.', 'warn');
    }
  }

  function saveFile(name, content, type) {
    var url = URL.createObjectURL(new Blob([content], { type: type || 'text/markdown' }));
    var a = ui.el('a');
    a.href = url;
    a.download = name;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(function () { URL.revokeObjectURL(url); }, 10000);
  }

  // What to tell the AI when the site refused a page. Complete in itself: the points
  // the site found, how to rebuild (look, data, files), the whole starter kit and the
  // page. Most pages people bring were made outside the site, by an AI that never saw
  // the rules, so "follow the starter kit" alone means nothing to it.
  function pick(textIn, name, keep) {
    var block = new RegExp('<!--' + name + '-->\\r?\\n?([\\s\\S]*?)<!--/' + name + '-->\\r?\\n?', 'g');
    return textIn.replace(block, keep ? '$1' : '');
  }

  function pageFits() { return !!sourceText && sourceText.length <= MAX_PASTE; }

  function fixRequest() {
    var seen = sourceText.toLowerCase();
    // Libraries: those ticked in step 1, and those the page plainly needs (it names Excel files, say).
    var libs = shelf.filter(function (l) {
      return chosenLibs().indexOf(l.id) >= 0 || (l.hints || []).some(function (h) { return seen.indexOf(h) >= 0; });
    });
    var withData = lastKeeps || $('need-data').checked || tables.length > 0;
    var csv = $('need-csv').checked || /\.csv\b|text\/csv/.test(seen);
    var brief = way === 'ai' ? $('brief').value.trim() : '';   // a description left from another try says nothing about a page brought from outside
    var kit = starterKit({
      brief: (brief ? brief + '\n\n' : '') + 'Do exactly what the page in part 4 does today, rebuilt to these rules.',
      data: withData, libs: libs, csv: csv
    });
    var page = pageFits()
      ? 'My own page, for reference: read it to learn what the tool does.\n```html\n' + sourceText.trim() + '\n```'
      : 'The page is too long to paste here, or it has several files. I attach it to this message as a file. If you see no attached file, ask me for it and write nothing else.';
    var out = pick(pick(pick(fixTemplate, 'notes', lastNotes.length > 0), 'data', withData), 'nodata', !withData);
    return out
      .split('{{WHAT}}').join(way === 'ai' ? 'the index.html you gave me' : 'a page I already have')
      .split('{{PROBLEMS}}').join(lastProblems.map(function (p, i) { return (i + 1) + '. ' + p; }).join('\n'))
      .split('{{NOTES}}').join(lastNotes.map(function (n) { return '- ' + n; }).join('\n'))
      .split('{{MAXCSS}}').join(String(MAX_OWN_CSS))
      .split('{{LIBHOW}}').join(libs.map(function (l) { return l.instead || ''; }).filter(Boolean).join(' '))
      .split('{{KIT}}').join(kit.replace(/^(#{1,2}) /gm, '##$1 '))
      .split('{{PAGE}}').join(page);
  }

  function offerFix(yes) {
    $('fix-box').hidden = !yes;
    $('fix-attach').hidden = !yes || pageFits();
  }

  // ------------------------------------------------------------------ check and upload

  function report(lines) {
    var list = ui.clear($('up-report'));
    lines.forEach(function (l) { list.appendChild(ui.el('li', l[1], l[0])); });
    $('report-empty').hidden = lines.length > 0;
  }

  // The one line on top of the result: ok, refused, or nothing yet. When refused, the points fold away.
  function verdict(kind, title, words, count) {
    var v = $('verdict');
    v.hidden = !kind;
    v.className = 'hub-verdict' + (kind === 'ok' ? ' is-ok' : kind === 'bad' ? ' is-bad' : '');
    v.setAttribute('role', kind === 'bad' ? 'alert' : 'status');
    $('verdict-title').textContent = title || '';
    $('verdict-text').textContent = words || '';
    // Refused: the red line and the three steps only; the points are inside the AI instructions.
    var refused = kind === 'bad' && count > 0;
    $('report-more').hidden = refused;
    $('report-more').open = true;
    $('report-sum').hidden = true;
  }

  // ------------------------------------------------------------------ the guide: one step on screen at a time
  var STEPS = ['imp-1', 'imp-field', 'imp-plan', 'imp-how', 'imp-ai', 'step-1', 'step-data', 'step-files', 'step-2', 'step-3', 'step-4', 'step-5'];
  var way = null;          // 'ai' | 'own' | null (the two choices are shown)
  var at = 0;
  var kitDone = false;
  var uploaded = false;

  function steps() {
    if (way === 'ai') { return aiMode === 'off' ? ['step-2', 'step-3', 'step-4', 'step-5'] : ['step-1', 'step-data', 'step-files', 'step-2', 'step-3', 'step-4', 'step-5']; }
    if (way === 'imp') {
      // The site decides how far the change goes: a new field on a tool that draws its fields from
      // the site ends at "Apply"; anything else goes on to the AI and back through the check.
      if (imp.kind === 'new') { return sheet.follows() ? ['imp-1', 'imp-field', 'imp-plan'] : ['imp-1', 'imp-field', 'imp-plan', 'imp-ai', 'step-3', 'step-4', 'step-5']; }
      if (imp.kind === 'how') { return ['imp-1', 'imp-how', 'imp-ai', 'step-3', 'step-4', 'step-5']; }
      return ['imp-1'];
    }
    return ['step-3', 'step-4', 'step-5'];
  }

  // Step "ready for the AI": the answers in one look, each with a way back to change it.
  function recap() {
    var box = ui.clear($('recap'));
    var files = shelf.filter(function (l) { return chosenLibs().indexOf(l.id) >= 0; }).map(function (l) { return l.label || l.use; });
    if ($('need-csv').checked) { files.push('CSV or text files'); }
    var brief = $('brief').value.trim();
    [
      ['What it does', brief.length > 180 ? brief.slice(0, 177) + '...' : brief, 'step-1'],
      ['Keeps records', $('need-data').checked ? 'Yes, in the database: ' + SHARE_SAID[shareAnswer()] : 'No, it only works things out', 'step-data'],
      ['Files', files.length ? files.join(', ') : 'None', 'step-files']
    ].forEach(function (r) {
      box.appendChild(ui.el('dt', null, r[0]));
      box.appendChild(ui.el('dd', null, r[1]));
      var change = ui.el('button', 'dame-btn hub-small', 'Change');
      change.type = 'button';
      change.setAttribute('aria-label', 'Change: ' + r[0]);
      change.addEventListener('click', function () { go(r[2]); });
      var cell = ui.el('dd');
      cell.appendChild(change);
      box.appendChild(cell);
    });
  }

  function show() {
    $('wz-start').hidden = !!way;
    $('wz').hidden = !way;
    $('imp-start').hidden = !!way || builtVersion === null;
    $('wz-start-title').textContent = builtVersion === null ? 'How do you want to start?' : 'Or replace its page';
    if (!way) { return; }
    var list = steps();
    var now = list[at];
    STEPS.forEach(function (id) { $(id).hidden = id !== now; });
    $('wz-where').textContent = 'Step ' + (at + 1) + ' of ' + list.length;
    $('wz-bar').setAttribute('data-at', String(Math.max(1, Math.round((at + 1) / list.length * 6))));
    $('bring-title').textContent = way === 'own' ? 'Bring your page' : 'Bring the AI\'s page';
    $('share-box').hidden = !$('need-data').checked;
    $('kit-skip').hidden = kitDone || aiMode === 'off';
    $('up-form').hidden = uploaded;
    $('guide-found').hidden = !pageGuide || pageGuide === currentGuide;
    $('guide-found').textContent = currentGuide
      ? 'This page carries its own usage guide. The guide written under Usage guide stays; after the upload you can take the page\'s instead.'
      : 'This page carries its own usage guide. It comes with the upload, so people see it behind the information button (i).';
    if (now === 'step-2' && aiMode !== 'off') { recap(); }
    if (now === 'imp-field') { impForm(); }
    if (now === 'imp-plan') { impPlan(); }
    if (now === 'imp-ai') { $('imp-attach').hidden = builtPage.length > 0 && builtPage.length <= MAX_PASTE; }
    var ready = !!packed && !!plan && plan.create.length + plan.add.length + plan.back.length + plan.clash.length === 0;
    var next = $('wz-next');
    next.hidden = now === 'step-3' || now === 'step-5' || (now === 'step-2' && !kitDone && aiMode !== 'off') || (now === 'step-4' && !ready) ||
      (now === 'imp-plan' && (!imp.applied || at === list.length - 1)) || (now === 'imp-ai' && !imp.sent);
    next.textContent = now === 'step-2' || now === 'imp-ai' ? 'I have the AI\'s page. Next' : now === 'step-4' ? 'Next: upload' : 'Next';
    $('wz-back').textContent = at === 0 ? 'Back to the two choices' : 'Back';
    // A refused page has one way on: the AI instructions and the drop zone. "Start again" stays on top.
    $('wz-back').hidden = uploaded || (now === 'imp-plan' && imp.applied) || (now === 'step-4' && !$('fix-box').hidden);
  }

  // ------------------------------------------------------------------ "Improve this tool"
  // The questions are about the work, not about the database. The site then does what it can
  // itself (a new field on a tool that draws its fields from the site: no AI, no upload) and
  // hands only a change in what the tool does to the AI, with the page as it is now.

  function plainName(text) {
    return String(text).trim().toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
  }

  function impForm() {
    var list = liveTables();
    var pick = $('imp-table');
    if (pick.options.length !== list.length) {
      ui.clear(pick);
      list.forEach(function (t) { var o = ui.el('option', null, t.name); o.value = t.name; pick.appendChild(o); });
    }
    $('imp-table-wrap').hidden = list.length < 2;
    var kinds = $('imp-type');
    if (!kinds.options.length) {
      Object.keys(TYPE_WORDS).filter(function (k) { return k !== 'json'; }).forEach(function (k) { var o = ui.el('option', null, TYPE_WORDS[k]); o.value = k; kinds.appendChild(o); });
    }
    $('imp-choices-wrap').hidden = kinds.value !== 'choice';
  }

  // The new field as asked for, or a sentence that says what is missing.
  function impField() {
    var table = liveTables().filter(function (t) { return t.name === $('imp-table').value; })[0];
    var label = $('imp-label').value.trim();
    var id = plainName(label);
    var all = (tables.filter(function (t) { return table && t.name === table.name; })[0] || { columns: [] }).columns;
    var choices = $('imp-type').value === 'choice' ? $('imp-choices').value.split(',').map(function (x) { return x.trim(); }).filter(Boolean) : null;
    var problem = !table ? 'This tool keeps nothing yet, so there is no place for a new field. Go back and choose "Change how the tool works or looks": the AI then builds a tool that keeps records.'
      : label.length < 2 ? 'Say what the new information is called, for example "Project category".'
      : !/^[a-z][a-z0-9_]{1,40}$/.test(id) ? 'Start the name with a letter, for example "Project category".'
      : ['id', 'owner', 'created_at', 'updated_at', 'updated_by'].indexOf(id) >= 0 ? 'The site keeps "' + label + '" by itself for every record. Choose another name.'
      : all.some(function (c) { return c.name === id || c.was === id; }) ? 'This tool already has a field called "' + label + '"' + (all.some(function (c) { return c.name === id && c.retired; }) ? ', taken out earlier. Bring it back under Data instead.' : '. Choose another name, or change that field under Data.')
      : (choices && choices.length < 2) ? 'Write at least two choices, with commas between them.' : '';
    return { problem: problem, table: table && table.name, id: id, label: label, type: $('imp-type').value, choices: choices,
      help: $('imp-help').value.trim(), required: $('imp-req-yes').checked };
  }

  function impPlan() {
    var f = impField();
    var list = ui.clear($('imp-plan-list'));
    var self = sheet.follows();
    list.appendChild(ui.el('li', imp.applied ? 'hub-ok' : '', (imp.applied ? 'Done: the' : 'A') + ' new field "' + f.label + '" (' + (TYPE_WORDS[f.type] || f.type).toLowerCase() +
      (f.choices ? ': ' + f.choices.join(', ') : '') + ') ' + (imp.applied ? 'is' : 'is added') + ' in ' + f.table + (f.required ? '. It must be filled in.' : '. It may stay empty.')));
    list.appendChild(ui.el('li', '', 'Records saved before keep everything they have; the new field is empty in them.'));
    list.appendChild(ui.el('li', '', self ? 'The tool draws its fields from the site, so the new field shows in its form and list by itself.'
      : 'The tool\'s page was built with its own list of fields, so the page must learn the new one: the AI changes the page, and you bring it back here.'));
    $('imp-plan-how').textContent = imp.applied
      ? (self ? 'People see the new field the next time they open the tool. Nothing to upload. To change it later: Data, then press its name.' : 'The field is in the database. Press Next to get the instructions for the AI.')
      : (self ? 'No AI and no upload are needed. Nothing happens before you press Apply.' : 'Nothing happens before you press Apply. Until the new page is live, the tool works as before.');
    $('imp-apply').hidden = imp.applied;
    $('imp-open').hidden = !(imp.applied && self && isLive);
    $('imp-open').href = toolUrl(false);
  }

  async function impApply() {
    var f = impField();
    if (f.problem) { ui.say($('msg'), f.problem, 'warn'); return; }
    $('imp-apply').disabled = true;
    ui.say($('msg'), '');
    try {
      await api.rpc('dame_table_add_column', { p_space: space, p_tool: tool, p_table: f.table, p_column: f.choices ? { name: f.id, type: 'choice', choices: f.choices } : { name: f.id, type: f.type } });
      // Its name on screen, help line and "must be filled in" are settings of the site: set with the others, which stay as they are.
      var fresh = (await api.rpc('dame_tables_list', { p_space: space, p_tool: tool }) || []).filter(function (t) { return t.name === f.table; })[0];
      await api.rpc('dame_table_fields_set', { p_space: space, p_tool: tool, p_table: f.table, p_fields: fresh.columns.filter(function (c) { return !c.retired; }).map(function (c) {
        return c.name === f.id ? { name: c.name, label: f.label, help: f.help, required: f.required, hidden: false }
          : { name: c.name, label: c.label || '', help: c.help || '', required: !!c.required, hidden: !!c.hidden };
      }) });
      imp.applied = true;
      await load();
      show();
      ui.say($('msg'), 'The field "' + f.label + '" is added.' + (sheet.follows() ? ' People see it the next time they open the tool.' : ' Press Next: the page must learn it.'), 'ok');
    } catch (err) {
      await load().catch(function () {});
      ui.sayError($('msg'), err);
    }
    $('imp-apply').disabled = false;
    $('msg').scrollIntoView({ block: 'nearest' });
  }

  // What the AI is asked to change, in words.
  function impChange() {
    if (imp.kind === 'how') { return $('imp-brief').value.trim(); }
    var f = impField();
    return 'Add the field `' + f.id + '` of the table `' + f.table + '` to the tool: in the form, in the list, in the search and in the download. ' +
      'On screen it is called "' + f.label + '". It is ' + (TYPE_WORDS[f.type] || f.type).toLowerCase() + (f.choices ? ' (' + f.choices.join(', ') + ')' : '') +
      (f.required ? ' and must be filled in.' : ' and may stay empty.') + ' The field already exists in the site\'s database: add it to the list of tables in the page (the `dame-tables` block) with the type `' +
      (f.choices ? '{ "choice": [...] }' : f.type) + '`.\n\nWhile you are at it, make the tool draw ALL its fields from the site (`Dame.fields`, part 2), so that the next change of this kind needs no new page.';
  }

  function improveRequest() {
    var seen = builtPage.toLowerCase();
    var libs = shelf.filter(function (l) { return (l.hints || []).some(function (h) { return seen.indexOf(h) >= 0; }); });
    var kit = starterKit({ brief: 'What it does today (part 3), with the change of part 1.', data: liveTables().length > 0 || /dame\s*\.\s*table\s*\(/.test(seen),
      libs: libs, csv: /\.csv\b|text\/csv/.test(seen) });
    var fits = builtPage.length > 0 && builtPage.length <= MAX_PASTE;
    return improveTemplate
      .split('{{CHANGE}}').join(impChange())
      .split('{{KIT}}').join(kit.replace(/^(#{1,2}) /gm, '##$1 '))
      .split('{{PAGE}}').join(fits ? 'My own page, as it runs today:\n```html\n' + builtPage.trim() + '\n```'
        : 'The page is too long to paste here. I attach it to this message as a file. If you see no attached file, ask me for it and write nothing else.');
  }

  async function beginImprove() {
    imp = { kind: '', applied: false, sent: false };
    ['imp-new', 'imp-existing', 'imp-how-pick'].forEach(function (id) { $(id).checked = false; });
    $('imp-label').value = '';
    $('imp-help').value = '';
    $('imp-choices').value = '';
    $('imp-req-no').checked = true;
    $('imp-pre').hidden = true;
    begin('imp');
    // The page as it runs today, for the AI. Read in the background; only its text is used.
    builtPage = '';
    try { builtPage = new TextDecoder().decode(await api.fileBytes(space + '/' + tool + '/' + builtVersion + '/index.html')); }
    catch (e) { builtPage = ''; }
  }

  function go(id) {
    var i = steps().indexOf(id);
    if (i >= 0) { at = i; show(); $('wz').scrollIntoView({ block: 'nearest' }); }
  }

  function begin(which) {
    way = which;
    at = 0;
    uploaded = false;
    ui.say($('msg'), '');
    show();
  }

  function restart() {
    way = null;
    kitDone = false;
    uploaded = false;
    packed = null;
    plan = null;
    $('up-files').value = '';
    $('fix-files').value = '';
    $('picked').hidden = true;
    $('after-upload').hidden = true;
    report([]);
    verdict(null);
    offerFix(false);
    show();
  }

  // The AI can only build what was described: no description, no next step.
  function described() {
    if ($('brief').value.trim().length >= 20) { return true; }
    ui.say($('msg'), 'First say what the tool should do, in a sentence or two. The AI gets exactly those words.', 'warn');
    if (way === 'ai') { go('step-1'); }
    $('brief').focus();
    return false;
  }

  function next() {
    var now = steps()[at];
    ui.say($('msg'), '');
    if (now === 'imp-1') {
      var picked = document.querySelector('input[name=imp]:checked');
      if (!picked) { ui.say($('msg'), 'Choose one of the three answers.', 'warn'); return; }
      if (picked.value === 'existing') {
        // Nothing to ask: these are settings of the site, under Data.
        restart();
        var tab = document.getElementById('part-data');
        if (tab) { tab.click(); }
        ui.say($('msg'), 'Press a column\'s name to change what people see: its name, a help line, must be filled in, hidden or its place.', 'ok');
        return;
      }
      if (picked.value === 'new' && !liveTables().length) {
        ui.say($('msg'), 'This tool keeps nothing yet, so there is no place for a new field. Choose "Change how the tool works or looks" and say what it should keep: the AI then builds a tool that keeps records.', 'warn');
        return;
      }
      if (picked.value === 'how' && aiMode === 'off') {
        ui.say($('msg'), 'IT has switched the AI off on this site. A change in how the tool works needs a new page: bring one with "I have an HTML page".', 'warn');
        return;
      }
      imp.kind = picked.value;
    }
    if (now === 'imp-field') {
      var f = impField();
      if (f.problem) { ui.say($('msg'), f.problem, 'warn'); return; }
    }
    if (now === 'imp-how' && $('imp-brief').value.trim().length < 20) {
      ui.say($('msg'), 'Say in a sentence or two what should change. The AI gets exactly those words.', 'warn');
      $('imp-brief').focus();
      return;
    }
    if (now === 'step-1' && !described()) { return; }
    if (now === 'step-data' && !$('need-data').checked && !$('save-no').checked) {
      ui.say($('msg'), 'Choose one of the two answers: should the tool keep what people enter, or not?', 'warn');
      return;
    }
    at += 1;
    show();
    $('wz').scrollIntoView({ block: 'nearest' });
  }

  function back() {
    ui.say($('msg'), '');
    if (at === 0) { restart(); return; }
    at -= 1;
    show();
  }

  // Compares the tables the checked page needs with the tables the tool has.
  async function planTables() {
    plan = { create: [], add: [], clash: [], back: [] };
    wanted = [];
    if (packed && (packed.manifest || (packed.uses && packed.uses.length))) {
      tables = await api.rpc('dame_tables_list', { p_space: space, p_tool: tool }) || [];
    }
    // The code saves rows in a table the page does not describe and the tool does not have: said as a note after the check.
    undeclared = (packed && packed.uses || []).filter(function (name) {
      return !(packed.manifest && packed.manifest.tables[name]) && !liveTables().some(function (t) { return t.name === name; });
    });
    if (packed && packed.manifest) {
      wanted = fromManifest(packed.manifest);
      wanted.forEach(function (want) {
        // Columns the person added in the review window count like columns of the page.
        (extras[want.name] || []).forEach(function (c) {
          if (!want.columns.some(function (x) { return x.name === c.name; })) { want.columns.push({ name: c.name, type: c.type, choices: c.choices, mine: true }); }
        });
      });
      wanted.forEach(function (want) {
        var have = tables.filter(function (t) { return t.name === want.name; })[0];
        if (!have) { plan.create.push({ name: want.name, sharing: want.sharing, report: !!want.report, columns: want.columns.map(function (c) { return { name: c.name, type: c.type, choices: c.choices }; }) }); return; }
        // Retired since: it comes back with what was saved in it.
        if (have.retired_at) { plan.back.push({ table: want.name }); }
        if (have.sharing !== want.sharing) { plan.clash.push('The table ' + want.name + ' exists as "' + have.sharing + '", the page asks for "' + want.sharing + '".'); }
        want.columns.forEach(function (c) {
          // A page that names a field by the name it had before it was renamed means that field.
          var old = have.columns.filter(function (x) { return x.name === c.name; })[0] || have.columns.filter(function (x) { return x.was === c.name; })[0];
          if (!old) { plan.add.push({ table: want.name, column: { name: c.name, type: c.type, choices: c.choices } }); }
          else if (old.retired && old.type === c.type) { plan.back.push({ table: want.name, column: c.name }); }
          else if (old.type !== c.type) { plan.clash.push('The field ' + want.name + '.' + c.name + ' exists as ' + old.type + ', the page asks for ' + c.type + '.'); }
        });
      });
    }
    var list = ui.clear($('tables-list'));
    plan.create.forEach(function (t) { list.appendChild(ui.el('li', '', 'New list ' + describe(t))); });
    plan.add.forEach(function (a) { list.appendChild(ui.el('li', '', 'New field in ' + a.table + ': ' + a.column.name + ' (' + (TYPE_WORDS[a.column.type] || a.column.type).toLowerCase() + ')')); });
    plan.back.forEach(function (b) { list.appendChild(ui.el('li', '', b.column ? 'Brought back: the field ' + b.column + ' of ' + b.table + ', taken out earlier, with what was saved in it' : 'Brought back: the list ' + b.table + ', taken out earlier, with its records')); });
    plan.clash.forEach(function (c) { list.appendChild(ui.el('li', 'hub-warn', 'Fix this: ' + c + ' A field cannot change its kind. Use another name for it in the page.')); });
    var pending = plan.create.length + plan.add.length + plan.back.length;
    $('tables-need').hidden = pending + plan.clash.length === 0;
    $('tables-create').hidden = pending === 0 || plan.clash.length > 0;
    $('tables-review').hidden = !wanted.length || plan.clash.length > 0;
    $('tables-text').textContent = plan.clash.length ? 'The page and what the tool keeps do not agree:'
      : plan.create.length ? 'This tool saves records in the database. It needs the following lists. The site makes them for you (one for real use, one empty copy for the preview). Read them, then press the button:'
      : 'This page keeps something the database does not have yet. The site adds it for you; nothing saved is touched. Read the list, then press the button:';
    $('up-send').disabled = !packed || pending > 0 || plan.clash.length > 0;
    show();
  }

  // The page's own list of tables with the added columns in it, so that a page that draws
  // its form from that list (as `kit/starter/tracker.html` does) shows the new columns by itself.
  function withExtras(text) {
    var manifest = toManifest(wanted);
    var json = JSON.stringify(manifest, null, 1).replace(/</g, '\\u003c');
    var block = /(<script\b[^>]*\bid=["']dame-tables["'][^>]*>)[\s\S]*?(<\/script>)/i;
    return block.test(text) ? text.replace(block, function (all, a, b) { return a + '\n' + json + '\n' + b; }) : null;
  }

  // ------------------------------------------------------------------ the review window ("focus mode")
  // After the check of a page that saves data: its tables and columns, as read from the page,
  // and a place to add more columns before anything is made in the database.
  var TYPE_WORDS = { text: 'Text (short)', longtext: 'Text (long)', number: 'Number', date: 'Date', bool: 'Yes or no', choice: 'One of a list', person: 'A person', json: 'Structured data' };
  var SHARE_WORDS = { team: 'The whole team: everyone with the tool sees all records', 'private': 'Each person his own: nobody sees another person\'s records', reference: 'Everyone reads, only managers change' };

  function closeFocus() {
    if (focus) { focus.drop(); focus = null; }
  }

  function openFocus() {
    closeFocus();
    if (!wanted.length) { return; }
    // A press outside does not close it: columns typed here would be lost.
    focus = ui.dialog({ id: 'tables-win', label: 'What this tool keeps', closeText: 'Not now', closeId: 'tables-later', outside: false, onClose: closeFocus });
    var box = focus.body;
    box.appendChild(ui.el('h2', null, 'What this tool keeps'));
    box.appendChild(ui.el('p', 'dame-muted', 'Your page saves records in this site\'s database. These are the lists and their fields, as the site read them from your page. Add more fields if you need them. Nothing is made in the database until you press the button at the bottom.'));
    var warn = ui.el('p', 'hub-msg hub-warn');
    warn.hidden = true;
    warn.setAttribute('role', 'alert');

    wanted.forEach(function (want) {
      var have = liveTables().filter(function (t) { return t.name === want.name; })[0];
      var card = ui.el('div', 'hub-focus-table');
      card.setAttribute('data-want', want.name);
      var title = ui.el('h3', null, want.name + ' ');
      title.appendChild(ui.el('span', 'hub-pill' + (have ? ' hub-pill-ok' : ''), have ? 'Already in the database' : 'New list'));
      card.appendChild(title);
      card.appendChild(ui.el('p', 'dame-muted', (SHARE_WORDS[want.sharing] || want.sharing) + '.' + (want.report ? ' The people who look after the tool can also see and export all records; the tool must say so to people.' : '')));
      var list = ui.el('ul', 'hub-list hub-cols');
      want.columns.forEach(function (c) {
        var old = have && have.columns.some(function (x) { return x.name === c.name || x.was === c.name; });
        var li = ui.el('li', 'hub-person');
        var text = ui.el('div', 'hub-grow');
        text.appendChild(ui.el('strong', null, c.name));
        text.appendChild(ui.el('span', null, (TYPE_WORDS[c.type] || c.type) + (c.choices ? ': ' + c.choices.join(', ') : '')));
        li.appendChild(text);
        li.appendChild(ui.el('span', 'hub-pill' + (old ? ' hub-pill-ok' : ''), c.mine ? 'Added by you' : (old ? 'In the database' : 'From your page')));
        if (c.mine) {
          var drop = ui.el('button', 'dame-btn hub-small', 'Remove');
          drop.type = 'button';
          drop.addEventListener('click', function () {
            extras[want.name] = (extras[want.name] || []).filter(function (x) { return x.name !== c.name; });
            planTables().then(openFocus);
          });
          li.appendChild(drop);
        }
        list.appendChild(li);
      });
      card.appendChild(list);

      // One more column: a name, what it holds, and the choices when it is "one of a list".
      var row = ui.el('div', 'hub-colline hub-focus-add');
      var name = ui.el('input', 'dame-input');
      name.type = 'text';
      name.maxLength = 41;
      name.placeholder = 'new field, for example remarks';
      name.setAttribute('aria-label', 'Name of a new field in ' + want.name);
      var type = ui.el('select', 'dame-input');
      type.setAttribute('aria-label', 'What the new field holds');
      Object.keys(TYPE_WORDS).forEach(function (t) { var o = ui.el('option', null, TYPE_WORDS[t]); o.value = t; type.appendChild(o); });
      var choices = ui.el('input', 'dame-input');
      choices.type = 'text';
      choices.placeholder = 'the choices, with commas: low, medium, high';
      choices.setAttribute('aria-label', 'The choices');
      choices.hidden = true;
      type.addEventListener('change', function () { choices.hidden = type.value !== 'choice'; });
      var add = ui.el('button', 'dame-btn', 'Add field');
      add.type = 'button';
      add.addEventListener('click', function () {
        // "Unit Price" becomes unit_price: small letters, digits, underscore.
        var id = name.value.trim().toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
        var list2 = type.value === 'choice' ? choices.value.split(',').map(function (x) { return x.trim(); }).filter(Boolean) : null;
        var problem = !/^[a-z][a-z0-9_]{1,40}$/.test(id) ? 'A field name starts with a letter and has 2 to 41 small letters, digits or underscores, for example unit_price.'
          : ['id', 'owner', 'created_at', 'updated_at', 'updated_by'].indexOf(id) >= 0 ? 'Every list already has ' + id + ' by itself. Choose another name.'
          : want.columns.some(function (x) { return x.name === id; }) ? 'This list already has a field named ' + id + '.'
          : (type.value === 'choice' && (!list2 || list2.length < 2)) ? 'Write at least two choices, with commas between them.' : '';
        warn.hidden = !problem;
        warn.textContent = problem;
        if (problem) { name.focus(); return; }
        (extras[want.name] = extras[want.name] || []).push(list2 ? { name: id, type: 'choice', choices: list2 } : { name: id, type: type.value });
        planTables().then(openFocus);
      });
      row.appendChild(name);
      row.appendChild(type);
      row.appendChild(choices);
      row.appendChild(add);
      card.appendChild(row);
      box.appendChild(card);
    });

    box.appendChild(ui.el('p', 'dame-muted', 'Every list also keeps by itself who added a record and when. A field you add here is made in the database; a page that draws its form from the site shows it by itself, any other page must be told (the site writes that message for you).'));
    box.appendChild(warn);
    var pending = plan.create.length + plan.add.length + plan.back.length;
    var go = ui.el('button', 'dame-btn dame-btn-primary', pending ? 'Create in the database and go on' : 'Nothing new to create. Go on');
    go.type = 'button';
    go.id = 'tables-go';
    go.addEventListener('click', function () {
      if (plan.create.length + plan.add.length + plan.back.length === 0) { closeFocus(); return; }
      go.disabled = true;
      createTables();
    });
    focus.foot.insertBefore(go, focus.close);
    go.focus();
  }

  async function createTables() {
    $('tables-create').disabled = true;
    ui.say($('msg'), '');
    var added = Object.keys(extras).reduce(function (n, t) { return n + extras[t].length; }, 0);
    var names = Object.keys(extras).reduce(function (all, t) { return all.concat(extras[t].map(function (c) { return t + '.' + c.name + ' (' + c.type + ')'; })); }, []);
    try {
      if (added && sourceText) {
        var changed = withExtras(sourceText);
        if (changed) {
          // Check the page again with the longer list; the plan stays the same.
          var packer = $('packer').contentWindow.DamePack;
          var again = await packer.pack(packer.fromCode(changed), { libs: shelf.map(function (l) { return l.id; }) });
          if (!again.problems.length) { packed = again; sourceText = changed; }
        }
      }
      for (var i = 0; i < plan.create.length; i += 1) {
        var t = plan.create[i];
        await api.rpc('dame_table_create', t.report ? { p_space: space, p_tool: tool, p_name: t.name, p_sharing: t.sharing, p_columns: t.columns, p_report: true }
          : { p_space: space, p_tool: tool, p_name: t.name, p_sharing: t.sharing, p_columns: t.columns });
      }
      // What was retired comes back first: tables, then fields.
      var backs = plan.back.filter(function (b) { return !b.column; }).concat(plan.back.filter(function (b) { return !!b.column; }));
      for (var b = 0; b < backs.length; b += 1) {
        await api.rpc(backs[b].column ? 'dame_table_restore_column' : 'dame_table_restore',
          backs[b].column ? { p_space: space, p_tool: tool, p_table: backs[b].table, p_column: backs[b].column } : { p_space: space, p_tool: tool, p_table: backs[b].table });
      }
      for (var k = 0; k < plan.add.length; k += 1) {
        await api.rpc('dame_table_add_column', { p_space: space, p_tool: tool, p_table: plan.add[k].table, p_column: plan.add[k].column });
      }
      extras = {};
      await planTables();
      await sheet.showTables();
      closeFocus();
      // A page that does not draw itself from the list has no field for an added column yet.
      var selfDrawn = (sourceText.match(/dame-tables/g) || []).length >= 2;
      newColumns = added && !selfDrawn ? names : [];
      $('cols-copy').hidden = !newColumns.length;
      $('cols-text').hidden = !newColumns.length;
      ui.say($('msg'), 'The tables are made in the database. Press "Next: upload".' + (added ? (selfDrawn ? ' Your page draws its form from the list, so it shows the added columns by itself.' : ' The columns you added exist in the database now; your page has no field for them yet (see below).') : ''), 'ok');
    } catch (err) {
      await planTables().catch(function () {});
      ui.sayError($('msg'), err);
      $('msg').scrollIntoView({ block: 'nearest' });
    }
    $('tables-create').disabled = false;
  }

  // Checks what was pasted or chosen. Nothing is sent anywhere by this.
  async function check(getMap) {
    packed = null;
    plan = null;
    extras = {};
    sourceText = '';
    newColumns = [];
    $('cols-copy').hidden = true;
    $('cols-text').hidden = true;
    closeFocus();
    lastProblems = [];
    lastNotes = [];
    lastKeeps = false;
    $('after-upload').hidden = true;
    $('tables-need').hidden = true;
    $('up-send').disabled = true;
    offerFix(false);
    pageGuide = '';
    uploaded = false;
    if (!way) { way = 'own'; }
    go('step-4');
    verdict('', 'Reading your page.', '', 0);
    report([['Reading.', '']]);
    try {
      // The code is read in the hidden helper page pack.html, not in this page.
      var packer = $('packer').contentWindow.DamePack;
      if (!packer) { throw new Error('The file reader is still loading. Try again in a moment.'); }
      var map = await getMap(packer);
      var htmls = Object.keys(map).filter(function (n) { return /\.html?$/i.test(n); });
      if (htmls.length === 1 && !map['dame.json']) { sourceText = new TextDecoder().decode(map[htmls[0]]); }
      var result = await packer.pack(map, { libs: shelf.map(function (l) { return l.id; }) });
      var lines = [];
      result.problems.forEach(function (p) { lines.push(['Fix this: ' + p, 'hub-warn']); });
      result.notes.forEach(function (n) { lines.push(['Note: ' + n, '']); });
      if (!result.problems.length) {
        packed = result;
        pageGuide = result.guide || '';
        await planTables();
        var waits = plan.create.length + plan.add.length + plan.back.length + plan.clash.length > 0;
        undeclared.forEach(function (name) {
          lines.push(['Note: the page saves rows in a table named "' + name + '", but does not list that table and its columns, and this tool has no such table. Saving there will not work. If it should, ask the AI to add the list of tables (the block with id="dame-tables") and give the complete index.html again.', '']);
        });
        lines.unshift(['The check passed: ' + result.pages.map(function (p) { return p.name; }).join(', ') + ' (' + size(result.total) + '). ' + (waits ? 'One thing left before the upload: what it keeps, below.' : 'Press "Next: upload".'), 'hub-ok']);
        // The guard holds it back for IT: it may be uploaded and tried, not made live before IT looked.
        (result.held || []).forEach(function (h) {
          lines.push(['IT looks first: ' + h + ' You can upload it and try it in the preview; it goes live after an IT admin has looked. Or give the AI this point and bring its new page.', 'hub-warn']);
        });
        // A page that saves into a table it does not list passes the rules, but saving there cannot work: said in the headline, not only in a note.
        verdict('ok', undeclared.length ? 'Your page fits the site, with one warning.' : (result.held || []).length ? 'Your page fits the site. IT looks at it before it goes live.' : 'Your page fits the site.',
          undeclared.length ? 'It saves into "' + undeclared.join('", "') + '", which it does not list: saving there will not work. Read the note below before you upload.'
            : waits ? 'One thing left: what it keeps, below.' : 'Press "Next: upload".' + (pageGuide ? ' Its usage guide comes with it.' : ''), 0);
      } else {
        lastProblems = result.problems;
        lastNotes = result.notes;
        lastKeeps = !!result.keeps;
        verdict('bad', way === 'own' ? 'This page is not compatible with this site yet.' : 'The AI\'s page does not fit this site yet.',
          aiMode === 'off' ? 'Nothing was uploaded. Correct the points below in your page and bring it again.'
            : 'Nothing was uploaded. The AI puts it right in one go: do the three steps below.', result.problems.length + result.notes.length);
        offerFix(aiMode !== 'off');
      }
      report(lines);
    } catch (err) {
      verdict('bad', 'The page could not be read.', 'Nothing was uploaded. Choose the file again, or paste its code.', 0);
      report([['Fix this: ' + ((err && err.message) || 'The code could not be read.'), 'hub-warn']]);
    }
    show();
    // A page that saves data: show its tables and columns before anything is made.
    // It opens every time, also when the tables already exist, so the columns can be seen and more can be added.
    if (packed && plan && plan.clash.length === 0 && wanted.length) { openFocus(); }
  }

  async function send() {
    if (!packed) { return; }
    var pages = packed.pages;
    $('up-send').disabled = true;
    ui.say($('msg'), '');
    try {
      // What the page declares it uses goes with the version: retiring a field and rolling back rely on it.
      var uses = {};
      // A table the code names but the tool never had is left out: that page was let through with a note, and still is.
      (packed.uses || []).forEach(function (name) { if (tables.some(function (t) { return t.name === name; })) { uses[name] = null; } });
      if (packed.manifest) {
        fromManifest(packed.manifest).forEach(function (t) { uses[t.name] = t.columns.map(function (c) { return c.name; }); });
      }
      var version = await api.rpc('dame_version_begin', {
        p_space: space, p_tool: tool, p_note: $('up-note').value, p_tables: uses,
        p_files: pages.map(function (p) { return { name: p.name, size: p.size, sha256: p.sha256 }; })
      });
      for (var i = 0; i < pages.length; i += 1) {
        report([['Uploading page ' + (i + 1) + ' of ' + pages.length + ': ' + pages[i].name, '']]);
        await api.fileSend(space + '/' + tool + '/' + version + '/' + pages[i].name, new Blob([pages[i].bytes], { type: 'text/html' }));
      }
      // The database checks every page itself, from the page's own text (db/10_guard.sql). It proves the
      // text is the stored file first. A page it refuses stops the upload; one it holds waits for IT.
      var held = [];
      for (var c = 0; c < pages.length; c += 1) {
        report([['The site checks page ' + (c + 1) + ' of ' + pages.length + ': ' + pages[c].name, '']]);
        var scan = await api.rpc('dame_version_scan', { p_space: space, p_tool: tool, p_version: version, p_page: pages[c].name,
          p_html: new TextDecoder('utf-8').decode(pages[c].bytes) }).catch(function (err) {
          // A database from before the guard (db/upgrade-9-guard.sql not run yet) has no such function and asks for no check.
          if (err && err.status === 404) { return { verdict: 'pass', findings: [] }; }
          throw err;
        });
        (scan.findings || []).forEach(function (f) {
          if (f.verdict === 'hold' && held.indexOf(f.says) < 0) { held.push(f.says); }
        });
      }
      await api.rpc('dame_version_seal', { p_space: space, p_tool: tool, p_version: version });
      var guideSaid = await takeGuide(false);
      packed = null;
      $('tables-need').hidden = true;
      $('up-files').value = '';
      $('up-note').value = '';
      report([]);
      uploaded = true;
      show();
      await load();
      ui.say($('msg'), held.length ? 'Version ' + version + ' is uploaded and is the preview. Before it can go live, IT looks at it: see the note under Build.'
        : 'Version ' + version + ' is uploaded and is the preview. Open the preview, try it, then press Make live.', 'ok');
      // The next two things to do, right where the person is.
      $('after-text').textContent = 'Version ' + version + ' is uploaded. Only admins and managers see it until it goes live.' +
        (held.length ? ' Before it can go live, IT looks at it, because the page ' + held.join(' The page ') : '') + guideSaid;
      $('after-preview').href = toolUrl(true);
      ui.clear($('after-live'));
      if (!held.length) {
        $('after-live').appendChild(ui.confirmButton('Make live', '', function () {
          restart();
          goLive(version, 'Version ' + version + ' is live. Everyone with the tool gets it now.');
        }));
      }
      $('after-upload').hidden = false;
    } catch (err) {
      report([['The upload stopped. Nothing went live. Press Back and check the page again to retry.', 'hub-warn']]);
      go('step-4');
      $('up-files').value = '';
      packed = null;
      ui.sayError($('msg'), err);
    }
    $('msg').scrollIntoView({ block: 'nearest' });
  }

  // The page's own usage guide (its dame-guide block) becomes the tool's guide. A guide a manager wrote
  // by hand is not overwritten without his press: then the site only offers it.
  async function takeGuide(force) {
    var text = pageGuide;
    if (!text || text === currentGuide) { return ''; }
    if (currentGuide && !force) {
      $('guide-take').hidden = false;
      return ' The page carries its own usage guide; yours stays until you press "Use the page\'s guide" under Usage guide.';
    }
    try {
      await api.rpc('dame_tool_help_set', { p_space: space, p_tool: tool, p_text: text });
      currentGuide = text;
      $('help-text').value = text;
      $('help-by').textContent = 'Taken from the page of the last upload.';
      $('guide-take').hidden = true;
      return ' Its usage guide comes with it: people see it behind the information button (i).';
    } catch (e) {
      return ' The usage guide could not be saved: ' + ((e && e.message) || 'try again under Usage guide.');
    }
  }

  // 'loading' is the page's own data, already on its way: the kit files are fetched at the same time.
  async function builder(me, loading) {
    aiMode = me.ai_mode;
    var loaded = await Promise.all([text('kit/ai-prompt.md'), text('kit/starter/index.html'), text('kit/v1/lib/index.json'), loading, text('kit/ai-fix.md'), text('kit/ai-improve.md')]);
    fixTemplate = loaded[4];
    improveTemplate = loaded[5];
    template = loaded[0];
    starter = loaded[1].replace(/<!--[\s\S]*?-->\s*/, '');
    shelf = JSON.parse(loaded[2]).libraries;

    // One tile per library on the shelf: what a person recognises (Excel files), not the library's name.
    shelf.forEach(function (l) {
      var label = ui.el('label', 'hub-option');
      var box = ui.el('input');
      box.type = 'checkbox';
      box.value = l.id;
      box.addEventListener('change', saveDraft);
      label.appendChild(box);
      var words = ui.el('span');
      words.appendChild(ui.el('strong', null, l.label || ('It must ' + l.use)));
      words.appendChild(document.createTextNode(' ' + (l.says || '')));
      label.appendChild(words);
      $('needs').appendChild(label);
    });
    $('need-csv').addEventListener('change', saveDraft);
    Array.prototype.forEach.call(document.querySelectorAll('input[name=share]'), function (r) { r.addEventListener('change', saveDraft); });
    loadDraft();
    $('brief').addEventListener('input', saveDraft);
    $('go-imp').addEventListener('click', function () { beginImprove(); });
    $('imp-type').addEventListener('change', function () { $('imp-choices-wrap').hidden = $('imp-type').value !== 'choice'; });
    $('imp-apply').addEventListener('click', impApply);
    $('imp-save').addEventListener('click', function () {
      imp.sent = true;
      show();
      saveFile('dame-ai-instructions-' + tool + '.md', improveRequest());
      ui.say($('msg'), 'The file dame-ai-instructions-' + tool + '.md is in your downloads. Drop it into the AI and send it.', 'ok');
    });
    $('imp-copy').addEventListener('click', function () { imp.sent = true; show(); copy(improveRequest(), $('imp-copy'), 'Copied. Paste it into the AI.', $('imp-pre')); });
    $('imp-show').addEventListener('click', function () {
      $('imp-pre').textContent = improveRequest();
      $('imp-pre').hidden = !$('imp-pre').hidden;
    });
    $('imp-page').addEventListener('click', function () { saveFile(tool + '-index.html', builtPage); });
    $('ver-download').addEventListener('click', function () { download(builtVersion, $('ver-download')); });
    $('go-ai').addEventListener('click', function () { begin('ai'); });
    $('go-own').addEventListener('click', function () { begin('own'); });
    $('wz-next').addEventListener('click', next);
    $('wz-back').addEventListener('click', back);
    $('wz-restart').addEventListener('click', restart);
    $('kit-skip').addEventListener('click', function () { if (described()) { kitDone = true; next(); } });
    $('save-no').addEventListener('change', function () { saveDraft(); show(); });
    $('need-data').addEventListener('change', function () {
      if (!document.querySelector('input[name=share]:checked')) { $('share-team').checked = true; }
      saveDraft();
      show();
    });

    if (aiMode === 'off') {
      $('kit-text').textContent = 'IT has switched the AI off on this site. Press Next and start from the starter page, then change it by hand, or ask a colleague who builds tools.';
      $('kit-text').hidden = false;
      $('kit-how-box').hidden = true;
      $('recap').hidden = true;
      $('kit-show').hidden = true;
    }
    $('kit-copy').addEventListener('click', function () { if (described()) { kitDone = true; show(); copy(starterKit(), $('kit-copy'), 'Copied. Paste it into the AI.'); } });
    $('kit-save').addEventListener('click', function () {
      if (!described()) { return; }
      kitDone = true;
      show();
      saveFile('dame-ai-instructions-' + tool + '.md', starterKit());
      ui.say($('msg'), 'The file dame-ai-instructions-' + tool + '.md is in your downloads. Drop it into the AI and send it.', 'ok');
    });

    $('tables-create').addEventListener('click', openFocus);
    $('tables-review').addEventListener('click', openFocus);
    $('cols-copy').addEventListener('click', function () {
      copy('I added these columns to the tool\'s tables on the DAME site: ' + newColumns.join(', ') + '. Add them to the list of tables in the page (the block with id="dame-tables"), give each a field in the form and a column in the list, and give me the complete index.html again, in one code block, still following every rule of the starter kit.',
        $('cols-copy'), 'Copied. Paste it into the AI.');
    });
    sheet.dataForm();
    $('kit-show').addEventListener('click', function () {
      if (!described()) { return; }
      $('kit-pre').textContent = starterKit();
      $('kit-pre').hidden = !$('kit-pre').hidden;
      kitDone = true;
      show();
    });

    $('up-files').addEventListener('change', function () {
      var files = $('up-files').files;
      if (files.length) { check(function (packer) { return packer.collect(files); }); }
    });
    $('fix-save').addEventListener('click', function () {
      saveFile('dame-ai-instructions-' + tool + '.md', fixRequest());
      ui.say($('msg'), 'The file dame-ai-instructions-' + tool + '.md is in your downloads. Drop it into the AI and send it' + (pageFits() ? '.' : ', with your HTML file.'), 'ok');
    });
    // Step 3 of the refusal: the AI's new page is brought right here and checked at once.
    $('fix-files').addEventListener('change', function () {
      var files = $('fix-files').files;
      if (files.length) { check(function (packer) { return packer.collect(files); }); }
    });
    var fixPick = $('fix-pick');
    ['dragenter', 'dragover'].forEach(function (n) { fixPick.addEventListener(n, function (ev) { ev.preventDefault(); fixPick.classList.add('is-over'); }); });
    ['dragleave', 'drop'].forEach(function (n) { fixPick.addEventListener(n, function (ev) { ev.preventDefault(); fixPick.classList.remove('is-over'); }); });
    fixPick.addEventListener('drop', function (ev) {
      var files = ev.dataTransfer && ev.dataTransfer.files;
      if (files && files.length) { check(function (packer) { return packer.collect(files); }); }
    });
    $('up-send').addEventListener('click', send);

    // Choosing a file: the name is shown, and a file can be dropped on the area.
    var pick = $('pick');
    $('up-files').addEventListener('change', function () {
      var files = $('up-files').files;
      $('picked').textContent = files.length === 1 ? 'Chosen: ' + files[0].name : files.length + ' files chosen';
      $('picked').hidden = files.length === 0;
    });
    ['dragenter', 'dragover'].forEach(function (n) { pick.addEventListener(n, function (ev) { ev.preventDefault(); pick.classList.add('is-over'); }); });
    ['dragleave', 'drop'].forEach(function (n) { pick.addEventListener(n, function (ev) { ev.preventDefault(); pick.classList.remove('is-over'); }); });
    pick.addEventListener('drop', function (ev) {
      var files = ev.dataTransfer && ev.dataTransfer.files;
      if (!files || !files.length) { return; }
      $('picked').textContent = files.length === 1 ? 'Chosen: ' + files[0].name : files.length + ' files chosen';
      $('picked').hidden = false;
      check(function (packer) { return packer.collect(files); });
    });

    // The usage guide behind the information button of the tool.
    async function guide() {
      try { return await api.rpc('dame_tool_help_get', { p_space: space, p_tool: tool }); }
      catch (e) { return null; }
    }
    var first = await guide();
    if (first !== null) {
      currentGuide = first.text || '';
      if (currentGuide) { $('guide-fold').hidden = false; }
      $('help-text').value = first.text;
      $('help-by').textContent = first.text ? 'Last written by ' + (first.by || 'a manager') + ', ' + ui.when(first.at) + '.' : 'No guide written yet: people get the site\'s own short text.';
    }
    $('help-fill').addEventListener('click', async function () {
      var h = await guide() || { name: toolName, description: toolText, tables: liveTables(), level: '' };
      h.level = '';
      $('help-text').value = ui.toolGuide(h).replace(/\*\*/g, '');
      $('help-text').focus();
    });
    $('guide-take').addEventListener('click', function () {
      takeGuide(true).then(function (said) { ui.say($('msg'), said.trim(), 'ok'); });
    });
    $('help-save').addEventListener('click', function () {
      currentGuide = $('help-text').value.trim();
      act('dame_tool_help_set', { p_space: space, p_tool: tool, p_text: $('help-text').value },
        $('help-text').value.trim() ? 'The guide is saved. People see it behind the information button of the tool.' : 'The guide is empty: people get the site\'s own short text.');
    });
    $('help-see').addEventListener('click', function () {
      ui.info(function () {
        var text = $('help-text').value.trim();
        ui.info(null, !isLive);
        return Promise.resolve({ title: 'How to use ' + toolName, text: text ? text + '\n\n' + ui.toolFacts({ tables: liveTables(), level: 'contribute' }) : ui.toolGuide({ description: toolText, tables: liveTables(), level: 'contribute' }), note: 'This is how people will see it.' });
      }, !isLive);
      ui.openInfo();
    });
    show();
  }

  async function start() {
    var me = await ui.guard();
    space = ui.param('space');
    tool = ui.param('tool');
    $('main').hidden = false;
    if (!space || !tool) {
      ui.say($('msg'), 'This address names no tool. Go back to the hub and open the tool from its space.', 'warn');
      return;
    }
    act = ui.runner($('msg'), load);
    guardWire();
    sheet.init({
      space: space, tool: tool, act: act, load: load, copy: copy, typeWords: TYPE_WORDS,
      tables: function () { return tables; },
      setTables: function (list) { tables = list; }
    });
    // History: one window, read when it opens.
    loadAudit = ui.history(function (limit, before) {
      return api.rpc('dame_audit_scope_list', { p_space: space, p_tool: tool, p_limit: limit, p_before: before });
    });
    $('access-picker').appendChild(ui.picker('Find a person to give access', 'Give access', function (person) {
      act('dame_tool_access_set', { p_space: space, p_tool: tool, p_user: person.id, p_level: $('new-level').value },
        person.name + ' now has the level ' + $('new-level').value + '.');
    }));
    await builder(me, load());
    $('body').hidden = false;
    // Arrived straight from "Create tool" on the space admin page: say so once.
    try {
      if (sessionStorage.getItem('dame.made') === space + '/' + tool) {
        ui.say($('msg'), 'The tool is created. Now build it: choose below how you want to make its page. The site guides you one step at a time; the information button (i) explains everything. Its name, look and managers are on the space admin page, on its tile.', 'ok');
      }
      sessionStorage.removeItem('dame.made');
    } catch (e) { /* no greeting */ }
  }

  start().catch(function (err) {
    $('main').hidden = false;
    ui.sayError($('msg'), err);
  });
})();
