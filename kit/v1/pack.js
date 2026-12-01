/*
 * kit/v1/pack.js - turns the files a person chose (or one zip) into the pages
 * of a version: every page one self-contained HTML file, checked.
 * Serves: contract 6 (Releases: upload > check) and "Site rules every tool
 * follows" 3 (nothing from outside).
 * Must not change: the files are only READ here, with the browser's inert
 * parser: nothing in them is ever run or loaded by this page. A problem stops
 * the upload and is said in plain words with what to do. A page with a design
 * of its own (colours, fonts, a long style sheet, pop-up boxes) or data kept
 * outside the site's tables (browser storage, a call to a server) is a problem,
 * not a note: one look, one place for data. These checks help the person; they
 * protect nothing. The sealed frame does, whatever is uploaded.
 * GUARD below is the same rule list as core.guard_rules() in db/10_guard.sql,
 * which checks every page again in the database before it can go live
 * (tests/guard-rules.mjs proves the two lists are the same). Here it only
 * tells the person early; the database's check is the one that counts.
 */
(function () {
  'use strict';

  var MAX_PAGE = 20 * 1024 * 1024;
  var MAX_VERSION = 200 * 1024 * 1024;
  var MAX_UNPACKED = 250 * 1024 * 1024;
  var MAX_FILES = 500;
  var MAX_OWN_CSS = 3000;   // characters of a page's own styles: enough for layout, too little for a design
  var PAGE = /^[a-z0-9][a-z0-9._-]{0,59}\.html$/;
  var KIT_CSS = '/_dame/v1/dame.css';
  var KIT_JS = '/_dame/v1/dame.js';
  var LIB = /^\/_dame\/v1\/lib\/([a-z0-9-]{2,30})\.js$/;
  var TYPES = {
    png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp',
    svg: 'image/svg+xml', ico: 'image/x-icon', avif: 'image/avif',
    woff: 'font/woff', woff2: 'font/woff2', ttf: 'font/ttf', otf: 'font/otf',
    mp3: 'audio/mpeg', wav: 'audio/wav', ogg: 'audio/ogg', mp4: 'video/mp4', webm: 'video/webm'
  };

  // The guard's rules: [id, verdict, ignore capitals, pattern, what it says]. A copy of
  // core.guard_rules() (db/10_guard.sql), word for word: change both or neither.
  var GUARD_VERSION = 1;
  var GUARD = [
    ['password', 'refuse', true, '<input[^>]*type\\s*=\\s*["\']?password',
     'asks for a password. A tool never asks for a password: people sign in on the site\'s start page only. Remove the field.'],
    ['network', 'refuse', false, '(^|[^A-Za-z0-9_$])(fetch|XMLHttpRequest|WebSocket|EventSource|RTCPeerConnection|webkitRTCPeerConnection|sendBeacon)\\s*\\(',
     'calls a server or another computer (fetch, XMLHttpRequest, WebSocket, EventSource, WebRTC or a beacon). A tool has no network: data is read and saved only with Dame.table.'],
    ['worker', 'refuse', false, '(^|[^A-Za-z0-9_$])(Worker|SharedWorker|importScripts)\\s*\\(|serviceWorker\\s*\\.',
     'starts a background worker. Tools have none: do long work in small steps with "await Dame.pause();" between them.'],
    ['import', 'refuse', false, '(^|[^A-Za-z0-9_$.])import\\s*\\(',
     'loads more code while it runs (import). Everything a tool runs is in its page.'],
    ['storage', 'refuse', false, '(^|[^A-Za-z0-9_$])(localStorage|sessionStorage|indexedDB)\\s*[.\\[]|document\\s*\\.\\s*cookie',
     'keeps data in the browser (localStorage, sessionStorage, indexedDB or cookies). What must be kept goes into a table of the site, with Dame.table.'],
    ['frame', 'refuse', true, '<(iframe|frame|frameset|object|embed|portal|applet)[\\s>/]',
     'holds a frame or a plug-in (iframe, object, embed). A tool cannot show other pages inside itself.'],
    ['base', 'refuse', true, '<base[\\s>/]|<meta[^>]*http-equiv',
     'tries to change where the page points to or the rules it runs under (<base> or <meta http-equiv>). Remove that line.'],
    ['outside-script', 'refuse', true, '<script[^>]*\\ssrc\\s*=(?!\\s*["\']?/_dame/v1/(dame\\.js|lib/[a-z0-9-]{2,30}\\.js)["\'\\s>])',
     'loads a script from somewhere else. Only the site\'s kit and the libraries on the site\'s shelf are loaded; everything else is inside the page.'],
    ['outside-link', 'refuse', true, '<link[^>]*\\shref\\s*=(?!\\s*["\']?/_dame/v1/dame\\.css["\'\\s>])',
     'links a file from somewhere else (<link>). Only the site\'s own style sheet is linked; remove the other <link> lines.'],
    ['escape', 'refuse', false, '(^|[^A-Za-z0-9_$.])(parent|top|opener)\\s*\\.\\s*(location|document|postMessage|frames|window|DameApi|localStorage)|window\\s*\\.\\s*(parent|top|opener|frameElement)([^A-Za-z0-9_$]|$)|document\\s*\\.\\s*domain',
     'reaches for the page around the tool (parent, top, opener or document.domain). A tool talks to the site only through Dame.'],
    ['eval', 'hold', false, '(^|[^A-Za-z0-9_$.])eval\\s*\\(',
     'turns text into code while it runs (eval). That hides what the tool does, so IT must look at it first. Write the code out instead.'],
    ['function-maker', 'hold', false, '(^|[^A-Za-z0-9_$.])Function\\s*\\(',
     'turns text into code while it runs (new Function). That hides what the tool does, so IT must look at it first. Write the code out instead.'],
    ['string-timer', 'hold', false, 'set(Timeout|Interval)\\s*\\(\\s*["\'`]',
     'gives a timer text to run instead of a function (setTimeout("...")). That hides what the tool does, so IT must look at it first. Give the timer a function.'],
    ['char-codes', 'hold', false, 'fromCharCode\\s*\\(\\s*[0-9]+(\\s*,\\s*[0-9]+){7,}',
     'writes text as a list of character numbers (String.fromCharCode). That hides what it says, so IT must look at it first. Write the text itself.'],
    ['escaped-text', 'hold', false, '(\\\\x[0-9A-Fa-f]{2}){12,}|(\\\\u[0-9A-Fa-f]{4}){12,}',
     'writes long text as escape codes (\\x.. or \\u..). That hides what it says, so IT must look at it first. Write the text itself.'],
    ['long-blob', 'hold', false, '["\'`][A-Za-z0-9+/]{200}([A-Za-z0-9+/]{200}){4,}',
     'carries a long block of encoded text inside its code. That can hide code, so IT must look at it first. Put pictures in the page as pictures, and leave other blocks out.'],
    ['script-maker', 'hold', true, 'createElement\\s*\\(\\s*["\'`]script|document\\s*\\.\\s*write(ln)?\\s*\\(',
     'writes new code into its own page while it runs (createElement("script") or document.write). That hides what the tool does, so IT must look at it first.'],
    ['hidden-characters', 'hold', false, '[‪-‮⁦-⁩]',
     'contains invisible characters that change the order in which text is shown. They can make code read differently from what it does, so IT must look at it first. Remove them.']
  ].map(function (r) { return { id: r[0], verdict: r[1], re: new RegExp(r[3], r[2] ? 'i' : ''), pattern: r[3], nocase: r[2], says: r[4] }; });

  // The packed page against the guard's rules, as the database will check it.
  function guard(html) {
    var t = String(html).replace(/data:[A-Za-z0-9.+\/-]{1,80};base64,[A-Za-z0-9+\/=]+/g, 'data:,');
    var found = [];
    var verdict = 'pass';
    GUARD.forEach(function (r) {
      var m = r.re.exec(t);
      if (!m) { return; }
      found.push({ rule: r.id, verdict: r.verdict, says: r.says, seen: t.substr(m.index, 60).replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim() });
      if (r.verdict === 'refuse') { verdict = 'refuse'; } else if (verdict === 'pass') { verdict = 'hold'; }
    });
    return { verdict: verdict, rules: GUARD_VERSION, findings: found };
  }

  // A problem the packer already names in its own words: the guard does not say it twice.
  var SAID = { password: /asks for a password/, network: /calls a server/, worker: /background worker/,
    storage: /keeps data in the browser/, frame: /holds a <(iframe|frame|object|embed)>/ };

  function text(bytes) { return new TextDecoder('utf-8').decode(bytes); }

  function hex(buffer) {
    return Array.prototype.map.call(new Uint8Array(buffer), function (b) { return ('0' + b.toString(16)).slice(-2); }).join('');
  }

  function base64(bytes) {
    var out = '';
    for (var i = 0; i < bytes.length; i += 32768) {
      out += String.fromCharCode.apply(null, bytes.subarray(i, i + 32768));
    }
    return btoa(out);
  }

  // ------------------------------------------------------------------ zip

  async function inflate(bytes, limit) {
    var stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate-raw'));
    var reader = stream.getReader();
    var chunks = [];
    var total = 0;
    for (;;) {
      var step = await reader.read();
      if (step.done) { break; }
      total += step.value.length;
      if (total > limit) { throw new Error('The zip unpacks to more than 250 MB.'); }
      chunks.push(step.value);
    }
    var out = new Uint8Array(total);
    var at = 0;
    chunks.forEach(function (c) { out.set(c, at); at += c.length; });
    return out;
  }

  // Reads a plain zip (stored or deflated entries, no password, under 4 GB).
  async function unzip(buffer) {
    var bytes = new Uint8Array(buffer);
    var view = new DataView(buffer);
    var end = -1;
    for (var i = bytes.length - 22; i >= Math.max(0, bytes.length - 65557); i -= 1) {
      if (view.getUint32(i, true) === 0x06054b50) { end = i; break; }
    }
    if (end < 0) { throw new Error('This zip cannot be read. Make the zip again, or choose the files themselves.'); }
    var count = view.getUint16(end + 10, true);
    var at = view.getUint32(end + 16, true);
    if (count > MAX_FILES) { throw new Error('The zip holds more than ' + MAX_FILES + ' files.'); }
    var files = [];
    var total = 0;
    for (var n = 0; n < count; n += 1) {
      if (at + 46 > bytes.length || view.getUint32(at, true) !== 0x02014b50) { throw new Error('This zip is damaged. Make it again.'); }
      var flags = view.getUint16(at + 8, true);
      var method = view.getUint16(at + 10, true);
      var packed = view.getUint32(at + 20, true);
      var size = view.getUint32(at + 24, true);
      var nameLen = view.getUint16(at + 28, true);
      var extraLen = view.getUint16(at + 30, true);
      var commentLen = view.getUint16(at + 32, true);
      var local = view.getUint32(at + 42, true);
      var name = text(bytes.subarray(at + 46, at + 46 + nameLen));
      at += 46 + nameLen + extraLen + commentLen;
      if (name.slice(-1) === '/') { continue; }
      if (flags & 1) { throw new Error('The zip is protected by a password. Make it again without one.'); }
      if (method !== 0 && method !== 8) { throw new Error('The zip uses a packing this site cannot read. Make it with the normal "compress" of your computer.'); }
      if (local + 30 > bytes.length || view.getUint32(local, true) !== 0x04034b50) { throw new Error('This zip is damaged. Make it again.'); }
      var start = local + 30 + view.getUint16(local + 26, true) + view.getUint16(local + 28, true);
      var raw = bytes.subarray(start, start + packed);
      var data = method === 0 ? raw.slice() : await inflate(raw, MAX_UNPACKED - total);
      if (method === 0 && data.length !== size) { throw new Error('This zip is damaged. Make it again.'); }
      total += data.length;
      if (total > MAX_UNPACKED) { throw new Error('The zip unpacks to more than 250 MB.'); }
      files.push({ path: name, bytes: data });
    }
    return files;
  }

  // ------------------------------------------------------------------ files

  // From what the person chose to a map path -> bytes, without a wrapping folder.
  async function collect(fileList) {
    var chosen = Array.prototype.slice.call(fileList);
    var files = [];
    // One file that is an AI's answer rather than a page (saved as .txt or .md, or an .html that starts
    // with words or ``` marks): only its code is kept, as with pasted code. Added 2026-11-30, when the
    // paste box left the Build page.
    if (chosen.length === 1 && /\.(txt|md|html?)$/i.test(chosen[0].name)) {
      var text = new TextDecoder().decode(new Uint8Array(await chosen[0].arrayBuffer())).replace(/^\uFEFF/, '');
      if (/\.(txt|md)$/i.test(chosen[0].name) || (!/^\s*</.test(text) && /```|<html\b|<!doctype/i.test(text))) { return fromCode(text); }
    }
    if (chosen.length === 1 && /\.zip$/i.test(chosen[0].name)) {
      files = await unzip(await chosen[0].arrayBuffer());
    } else {
      if (chosen.some(function (f) { return /\.zip$/i.test(f.name); })) {
        throw new Error('Choose either one zip, or the files themselves, not both.');
      }
      if (chosen.length > MAX_FILES) { throw new Error('More than ' + MAX_FILES + ' files were chosen.'); }
      for (var i = 0; i < chosen.length; i += 1) {
        files.push({ path: chosen[i].webkitRelativePath || chosen[i].name, bytes: new Uint8Array(await chosen[i].arrayBuffer()) });
      }
    }
    files = files.filter(function (f) {
      var parts = f.path.replace(/\\/g, '/').split('/');
      f.path = parts.join('/');
      return parts.every(function (p) { return p && p.charAt(0) !== '.' && p !== '__MACOSX'; });
    });
    // If everything sits in one folder, that folder is dropped.
    while (files.length && files.every(function (f) { return f.path.indexOf('/') > 0 && f.path.split('/')[0] === files[0].path.split('/')[0]; })) {
      files.forEach(function (f) { f.path = f.path.slice(f.path.indexOf('/') + 1); });
    }
    var map = {};
    files.forEach(function (f) { map[f.path] = f.bytes; });
    // One page whatever it is called: "My Tool v2.HTML" or "tool.htm" is the tool's index.html.
    var htmls = Object.keys(map).filter(function (p) { return /\.html?$/i.test(p) && p.indexOf('/') < 0; });
    if (htmls.length === 1 && htmls[0] !== 'index.html') {
      map['index.html'] = map[htmls[0]];
      delete map[htmls[0]];
    }
    return map;
  }

  function outside(ref) { return /^([a-z][a-z0-9+.-]*:|\/\/)/i.test(ref) && !/^data:/i.test(ref); }

  // A reference inside a page or style sheet -> the path of the chosen file.
  function resolve(fromPath, ref) {
    ref = ref.split('#')[0].split('?')[0];
    try { ref = decodeURIComponent(ref); } catch (e) { /* keep as typed */ }
    var parts = fromPath.split('/').slice(0, -1);
    if (ref.charAt(0) === '/') { parts = []; }
    ref.split('/').forEach(function (p) {
      if (p === '..') { parts.pop(); } else if (p && p !== '.') { parts.push(p); }
    });
    return parts.join('/');
  }

  function dataUri(path, bytes) {
    var ext = path.split('.').pop().toLowerCase();
    return TYPES[ext] ? 'data:' + TYPES[ext] + ';base64,' + base64(bytes) : '';
  }

  // ------------------------------------------------------------------ pack

  // The code a person pasted, as the one page index.html. An AI often wraps
  // its answer in ``` marks and adds a sentence before or after: only the code is kept.
  function fromCode(pasted) {
    var code = String(pasted || '');
    var blocks = [];
    code.replace(/```[a-zA-Z]*[ \t]*\r?\n([\s\S]*?)```/g, function (all, inner) { blocks.push(inner); return all; });
    var pages = blocks.filter(function (b) { return /<(!doctype|html|head|body|main|div|script)\b/i.test(b); });
    // An answer given in parts ("CONTINUES" ... "continue"): the blocks are put together again, from the
    // one that starts the page to the one that ends it.
    var first = -1;
    blocks.forEach(function (b, i) { if (first < 0 && /<!doctype|<html\b/i.test(b) && !/<\/html\s*>/i.test(b)) { first = i; } });
    if (first >= 0 && blocks.slice(first + 1).some(function (b) { return /<\/html\s*>/i.test(b); })) {
      var joined = '';
      for (var n = first; n < blocks.length; n += 1) {
        joined += blocks[n];
        if (/<\/html\s*>/i.test(blocks[n])) { break; }
      }
      code = joined.replace(/^[ \t]*CONTINUES[ \t]*\r?\n?/gm, '');
    } else if (pages.length) { code = pages.sort(function (a, b) { return b.length - a.length; })[0]; }
    if (!/<[a-z!][\s\S]*>/i.test(code)) {
      throw new Error('This does not look like the code of a page. Paste everything the AI gave for index.html, from <!doctype html> to </html>.');
    }
    var start = code.search(/<!doctype|<html/i);
    if (start > 0) { code = code.slice(start); }
    return { 'index.html': new TextEncoder().encode(code.trim() + '\n') };
  }

  // options.libs: the ids of the libraries on the shelf (kit/v1/lib/index.json).
  async function pack(map, options) {
    var libs = (options && options.libs) || [];
    var problems = [];
    var notes = [];
    var pages = [];
    var paths = Object.keys(map);

    function problem(t) { if (problems.indexOf(t) < 0) { problems.push(t); } }
    // A file as the page names it; if the folders were lost when choosing, the one file with that name.
    function locate(target) {
      if (map[target]) { return target; }
      var base = target.split('/').pop();
      var same = paths.filter(function (p) { return p.split('/').pop() === base; });
      return same.length === 1 ? same[0] : target;
    }
    function note(t) { if (notes.indexOf(t) < 0) { notes.push(t); } }

    // url(...) inside styles: a chosen file is put inside; an outside address is a problem.
    var colours = {};
    var ownCss = {};
    function lint(css, where) {
      ownCss[where] = (ownCss[where] || 0) + css.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\s+/g, ' ').length;
      var theme = css.match(/--dame-(?!accent\b)[a-z0-9-]+\s*:/i);
      if (theme) { problem(where + ' changes the site\'s theme (' + theme[0].replace(/\s*:$/, '') + '). A tool may set only --dame-accent: remove that line.'); }
      if (/@font-face/i.test(css)) { problem(where + ' brings its own font (@font-face). Tools use the site\'s font: remove it.'); }
      css.replace(/font-family\s*:\s*([^;}]*)/gi, function (all, value) {
        if (!/^\s*(inherit|initial|unset|var\(|ui-monospace|monospace)/i.test(value)) {
          problem(where + ' sets its own font (font-family: ' + value.trim().slice(0, 40) + '). Tools use the site\'s font: remove that line. For numbers and codes use the class dame-mono.');
        }
        return all;
      });
      var own = css.replace(/--dame-accent\s*:[^;}]*/gi, '').match(/#[0-9a-f]{3,8}\b|\brgba?\(|\bhsla?\(/gi);
      if (own) { colours[where] = (colours[where] || 0) + own.length; }
    }

    function styles(css, from, where) {
      lint(css, where);
      if (/@import/i.test(css)) { problem(where + ' uses @import. Put all styles in the style sheets you upload and remove @import.'); }
      return css.replace(/url\(\s*(['"]?)([^'")]+)\1\s*\)/gi, function (all, q, ref) {
        ref = ref.trim();
        if (/^data:/i.test(ref) || ref.charAt(0) === '#') { return all; }
        if (outside(ref)) { problem(where + ' loads ' + ref + ' from outside the site. Add that file to the upload and point to it by its name.'); return 'url("")'; }
        var target = locate(resolve(from, ref));
        var uri = map[target] ? dataUri(target, map[target]) : '';
        if (!uri) { problem(where + ' points to ' + ref + ', which is not among the chosen files (or is not a picture or font). Add it or remove the line.'); return 'url("")'; }
        return 'url("' + uri + '")';
      }).replace(/<\/style/gi, '<\\/style');
    }

    function scan(js, where) {
      allJs += '\n' + js;
      js.replace(/\bDame\s*\.\s*table\s*\(\s*(['"])([a-z][a-z0-9_]{1,40})\1/g, function (all, q, name) { uses[name] = true; return all; });
      if (/\bDame\s*\.\s*table\s*\(/.test(js)) { keeps = true; }
      // Addresses that only name a format (the SVG and XML names of w3.org) are not calls.
      var m = (js.match(/https?:\/\/[^\s'"`)<>]{4,80}/g) || []).filter(function (a) { return !/^https?:\/\/(www\.)?w3\.org\//i.test(a); })[0];
      if (m) { note(where + ' mentions the outside address ' + m + '. Outside calls are blocked on this site; the tool must work without it.'); }
      if (/\b(localStorage|sessionStorage|indexedDB)\b/.test(js) || /\bdocument\s*\.\s*cookie\b/.test(js)) {
        keeps = true;
        problem(where + ' keeps data in the browser (localStorage, sessionStorage, indexedDB or cookies). Inside a tool that stops the script at once. Remove it; what must be kept goes into a table of this site, declared in the page and used with Dame.table.');
      }
      if (/\b(fetch|XMLHttpRequest|WebSocket|EventSource)\s*\(/.test(js)) {
        keeps = true;
        problem(where + ' calls a server (fetch, XMLHttpRequest, WebSocket or EventSource). A tool has no network. Remove the call; data is read and saved only in the tables of this site, with Dame.table.');
      }
      if (/\bnew\s+(Shared)?Worker\s*\(|\bimportScripts\s*\(/.test(js)) { problem(where + ' starts a background worker. Tools have none: do long work in small steps and write "await Dame.pause();" between them so the screen stays alive.'); }
      if (/(^|[^.\w])(alert|confirm|prompt)\s*\(/.test(js)) { problem(where + ' uses a pop-up box (alert, confirm or prompt). Remove it: show a message with Dame.toast or a dame-note, ask for a value with a field, and ask "are you sure" with a second button on the page.'); }
    }

    var inlineTables = '';
    var guide = '';         // the usage guide the page carries: <script type="text/plain" id="dame-guide">
    var allJs = '';         // every script of the version, read together for the data-tool rule below
    var uses = {};          // table names the code asks for: Dame.table('name')
    var keeps = false;      // the page keeps or fetches data somewhere: storage, a server, or the site's tables
    var held = [];          // what the guard holds back for IT: the page may be uploaded, not made live before IT looked
    var pageNames = paths.filter(function (p) { return /\.html?$/i.test(p) && p.indexOf('/') < 0; });
    paths.filter(function (p) { return /\.html?$/i.test(p) && p.indexOf('/') >= 0; }).forEach(function (p) {
      problem('The page ' + p + ' is inside a folder. Put every page next to index.html.');
    });
    if (pageNames.indexOf('index.html') < 0) { problem('There is no page named index.html. A tool starts at index.html (small letters).'); }

    for (var i = 0; i < pageNames.length; i += 1) {
      var name = pageNames[i];
      if (!PAGE.test(name)) {
        problem('Rename the page ' + name + ': small letters, digits, dot, dash or underscore, ending in .html.');
        continue;
      }
      // The parser is inert (nothing in the page runs here), but the browser still reports each
      // inline handler (onclick="...") against this page's policy. They are renamed for the reading
      // and named back in the packed page, where the sealed frame allows the tool's own inline code.
      var source = text(map[name]).replace(/<[a-zA-Z][^>]*>/g, function (tag) { return tag.replace(/(\s)on([a-z]+\s*=)/gi, '$1data-dame-on-$2'); });
      var doc = new DOMParser().parseFromString(source, 'text/html');
      var head = doc.head;

      var block = doc.querySelector('script#dame-tables');
      if (block && !inlineTables) { inlineTables = block.textContent; }
      var guideBlock = doc.querySelector('script#dame-guide');
      if (guideBlock && !guide) { guide = guideBlock.textContent.replace(/\r/g, '').trim().slice(0, 4000); }

      // Things a tool may not carry.
      Array.prototype.forEach.call(doc.querySelectorAll('base, meta[http-equiv], link[rel~="preload"], link[rel~="prefetch"], link[rel~="dns-prefetch"], link[rel~="preconnect"], link[rel~="modulepreload"], link[rel~="manifest"], link[rel~="icon"]'), function (n) { n.remove(); });
      Array.prototype.forEach.call(doc.querySelectorAll('iframe, frame, object, embed'), function (n) {
        problem(name + ' holds a <' + n.tagName.toLowerCase() + '>. A tool cannot show other pages or plug-ins inside itself: remove it.');
      });

      Array.prototype.forEach.call(doc.querySelectorAll('header, nav, footer'), function (n) {
        problem(name + ' has its own <' + n.tagName.toLowerCase() + '>. The site\'s bar already shows the tool\'s name, the way back and the user: remove it. For a title at the top use <div class="dame-head">.');
      });
      if (doc.querySelector('input[type="password"]')) {
        problem(name + ' asks for a password. A tool never signs anyone in and never asks for a password: remove that field.');
      }

      // The two kit lines: added if the page forgot them.
      var kitCss = doc.querySelector('link[href="' + KIT_CSS + '"]');
      var kitJs = doc.querySelector('script[src="' + KIT_JS + '"]');
      if (!kitCss) {
        kitCss = doc.createElement('link');
        kitCss.setAttribute('rel', 'stylesheet');
        kitCss.setAttribute('href', KIT_CSS);
      }
      if (!kitJs) {
        kitJs = doc.createElement('script');
        kitJs.setAttribute('src', KIT_JS);
      }

      // Libraries from the shelf: kept as they are, placed right after the kit.
      var shelfLines = [];
      Array.prototype.forEach.call(doc.querySelectorAll('script[src^="/_dame/v1/lib/"]'), function (n) {
        var id = (LIB.exec(n.getAttribute('src')) || [])[1];
        if (!id || libs.indexOf(id) < 0) {
          problem(name + ' asks for the library ' + n.getAttribute('src') + ', which the site does not provide. ' +
            (libs.length ? 'The shelf has: ' + libs.join(', ') + '.' : 'The shelf is empty.') + ' Ask IT to add it, or do without it.');
          n.remove();
          return;
        }
        ['defer', 'async', 'type', 'integrity', 'crossorigin'].forEach(function (a) { n.removeAttribute(a); });
        shelfLines.push(n);
      });

      // Style sheets.
      Array.prototype.forEach.call(doc.querySelectorAll('link[rel~="stylesheet"][href]'), function (n) {
        var ref = n.getAttribute('href');
        if (ref === KIT_CSS) { return; }
        if (outside(ref)) { problem(name + ' loads the style sheet ' + ref + ' from outside the site. Add the file to the upload and point to it by its name.'); n.remove(); return; }
        var target = locate(resolve(name, ref));
        if (!map[target]) { problem(name + ' asks for the style sheet ' + ref + ', which is not among the chosen files. Add it.'); n.remove(); return; }
        var style = doc.createElement('style');
        style.textContent = styles(text(map[target]), target, target);
        n.replaceWith(style);
      });
      Array.prototype.forEach.call(doc.querySelectorAll('style'), function (n) {
        n.textContent = styles(n.textContent, name, name);
      });
      Array.prototype.forEach.call(doc.querySelectorAll('[style]'), function (n) {
        n.setAttribute('style', styles(n.getAttribute('style'), name, name));
      });

      // Scripts.
      var late = [];
      Array.prototype.forEach.call(doc.querySelectorAll('script'), function (n) {
        var ref = n.getAttribute('src');
        var type = (n.getAttribute('type') || '').toLowerCase();
        if (ref === KIT_JS || LIB.test(ref || '')) { return; }
        if (type && type !== 'module' && !/javascript|ecmascript/.test(type)) { return; }   // data blocks stay as they are
        var js = n.textContent;
        if (ref !== null) {
          if (outside(ref)) { problem(name + ' loads the script ' + ref + ' from outside the site. Add the file to the upload and point to it by its name.'); n.remove(); return; }
          var target = locate(resolve(name, ref));
          if (!map[target]) { problem(name + ' asks for the script ' + ref + ', which is not among the chosen files. Add it.'); n.remove(); return; }
          js = text(map[target]);
          var wait = n.hasAttribute('defer') || type === 'module';
          ['src', 'defer', 'async', 'integrity', 'crossorigin', 'nomodule'].forEach(function (a) { n.removeAttribute(a); });
          n.textContent = js.replace(/<\/script/gi, '<\\/script');
          if (wait) { late.push(n); }
          scan(js, target);
        } else {
          scan(js, name);
        }
        if (type === 'module' && /(^|[\s;])import\s*[\w{*'"]|\bimport\s*\(/.test(js)) {
          problem((ref || name) + ' imports other script files. That cannot be packed: use plain scripts, one <script src> per file.');
        }
      });
      // A script that was to run after the page is read keeps that order.
      late.forEach(function (n) { doc.body.appendChild(n); });

      // Pictures, sound, film.
      Array.prototype.forEach.call(doc.querySelectorAll('img[src], source[src], audio[src], video[src], video[poster], input[type="image"][src], track[src]'), function (n) {
        ['src', 'poster'].forEach(function (attr) {
          var ref = n.getAttribute(attr);
          if (!ref || /^data:/i.test(ref)) { return; }
          if (outside(ref)) { problem(name + ' shows ' + ref + ' from outside the site. Add the file to the upload and point to it by its name.'); n.removeAttribute(attr); return; }
          var target = locate(resolve(name, ref));
          var uri = map[target] ? dataUri(target, map[target]) : '';
          if (!uri) { problem(name + ' shows ' + ref + ', which is not among the chosen files (or is of a kind this site cannot pack). Add it or remove it.'); n.removeAttribute(attr); return; }
          n.setAttribute(attr, uri);
        });
      });
      Array.prototype.forEach.call(doc.querySelectorAll('[srcset]'), function (n) {
        n.removeAttribute('srcset');
        note(name + ' used "srcset" for a picture. It was removed; the plain "src" picture is shown.');
      });

      // Links to things that are not pages of this tool.
      Array.prototype.forEach.call(doc.querySelectorAll('a[href]'), function (n) {
        var ref = n.getAttribute('href');
        if (!ref || ref.charAt(0) === '#' || outside(ref)) { return; }
        if (!PAGE.test(ref) || pageNames.indexOf(ref) < 0) {
          problem(name + ' links to ' + ref + ', which is not a page of this tool. Link to a page next to index.html, or to a full outside address.');
        }
      });

      if (!doc.querySelector('[class*="dame-"]')) {
        note(name + ' uses none of the site\'s building blocks. Plain HTML gets the site\'s basic look, but not its layout: build the page from the blocks (dame-page, dame-card, dame-btn, dame-input, dame-table).');
      }

      // The kit first, so it is in place before any of the tool's own code runs.
      shelfLines.reverse().forEach(function (n) { head.insertBefore(n, head.firstChild); });
      head.insertBefore(kitJs, head.firstChild);
      head.insertBefore(kitCss, head.firstChild);

      var html = ('<!doctype html>\n' + doc.documentElement.outerHTML).replace(/<[a-zA-Z][^>]*>/g, function (tag) { return tag.replace(/(\s)data-dame-on-([a-z]+\s*=)/gi, '$1on$2'); });
      var bytes = new TextEncoder().encode(html);
      if (bytes.length > MAX_PAGE) { problem(name + ' is larger than 20 MB once its pictures and scripts are packed in. Make the pictures smaller.'); }
      // The database checks the packed page again with the same rules before it can go live.
      var g = guard(html);
      g.findings.forEach(function (f) {
        if (f.verdict === 'refuse') {
          var said = SAID[f.rule] && problems.some(function (p) { return p.indexOf(name) === 0 && SAID[f.rule].test(p); });
          if (!said) { problem(name + ' ' + f.says); }
        } else if (held.indexOf(name + ' ' + f.says) < 0) {
          held.push(name + ' ' + f.says);
        }
      });
      pages.push({ name: name, bytes: bytes, size: bytes.length, sha256: hex(await crypto.subtle.digest('SHA-256', bytes)), guard: g });
    }

    // One look: a page that brings a design of its own is refused, not noted.
    Object.keys(colours).forEach(function (where) {
      problem(where + ' uses its own colours (' + colours[where] + ' places). The look belongs to the site: remove every colour value and take colours only from the theme, for example var(--dame-text), var(--dame-muted), var(--dame-line), var(--dame-surface), var(--dame-ok), var(--dame-warn). A tool may set only --dame-accent.');
    });
    Object.keys(ownCss).forEach(function (where) {
      if (ownCss[where] > MAX_OWN_CSS) {
        problem(where + ' brings its own design: ' + ownCss[where] + ' characters of styles, and a tool may have ' + MAX_OWN_CSS + ' at most. Remove the styles and build the page from the site\'s building blocks (dame-page, dame-card, dame-btn, dame-input, dame-table and the others); keep only a few lines for layout.');
      }
    });
    if (pages.length > 50) { problem('A version has 50 pages at most.'); }
    var total = pages.reduce(function (sum, p) { return sum + p.size; }, 0);
    if (total > MAX_VERSION) { problem('The version is larger than 200 MB in all.'); }

    // The tables the tool needs: in a file dame.json, or in the page itself in
    // <script type="application/json" id="dame-tables">. The site makes them
    // after the manager presses Create; this only reads the list.
    var manifest = null;
    var declared = map['dame.json'] ? text(map['dame.json']) : inlineTables;
    if (declared) {
      try {
        manifest = JSON.parse(declared);
        if (!manifest || typeof manifest !== 'object' || !manifest.tables || typeof manifest.tables !== 'object' || Array.isArray(manifest.tables)) { throw new Error('shape'); }
      } catch (e) {
        manifest = null;
        problem('The list of tables cannot be read. It must look like { "dame": 1, "tables": { "name": { "sharing": "team", "columns": { "column": "text" } } } }. Ask the AI to give it again.');
      }
    }

    // A tool that saves records must give them back, like any app: people find
    // them in a list, open one with all its values and change it. Saving what
    // nobody can open again is refused (owner, 2026-11-30). Read loosely on
    // purpose: it looks for the calls, not for how they are written.
    if (manifest) {
      var reads = /\.\s*(list|get)\s*\(/.test(allJs);
      var adds = /\.\s*add\s*\(/.test(allJs.replace(/classList\s*\.\s*add\s*\(/g, ''));
      var changes = /\.\s*update\s*\(/.test(allJs);
      if (adds && !reads) { problem('The tool saves records but never shows them again (no Dame.table(...).list). People must find what they saved: on opening, the tool lists the saved records, and each one can be opened.'); }
      if (adds && !/\bDame\s*\.\s*fields\s*\(/.test(allJs)) { note('The tool does not draw its fields from the site (Dame.fields). It works, but a changed field name, order or hidden field on the site will not show in it until the page is rebuilt.'); }
      if (adds && !changes) { problem('A saved record cannot be opened and changed (no Dame.table(...).update). Pressing a record in the list must put all its values back into the form, every tick box included, and Save must change that record, not add a new one.'); }
    }

    return { pages: pages, problems: problems, notes: notes, held: held, manifest: manifest, total: total, uses: Object.keys(uses), keeps: keeps || !!manifest, guide: guide };
  }

  window.DamePack = Object.freeze({ collect: collect, fromCode: fromCode, pack: pack, guard: guard,
    rules: GUARD.map(function (r) { return [r.id, r.verdict, r.nocase, r.pattern, r.says]; }), rulesVersion: GUARD_VERSION });
})();
