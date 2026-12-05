'use strict';
// Fleet dashboard: fetches status.json and draws the model that render.js builds. No logic of its own beyond
// fetching, timing and DOM building. Text goes in with textContent only (no HTML is ever parsed).
(function (root) {
  var R = root.FleetRender || (typeof require === 'function' ? require('./render.js') : null);

  function el(doc, tag, cls, text) {
    var e = doc.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }

  function drawAlerts(doc, sec) {
    var box = el(doc, 'section', 'alerts');
    if (!sec.alerts.length) { box.appendChild(el(doc, 'p', 'muted', sec.emptyText)); return box; }
    sec.alerts.forEach(function (a) { box.appendChild(el(doc, 'div', 'alert ' + a.level, (a.level === 'red' ? 'RED: ' : 'amber: ') + a.text)); });
    return box;
  }

  function drawSessions(doc, sec) {
    var box = el(doc, 'section', 'sessions');
    box.appendChild(el(doc, 'h2', '', 'Sessions'));
    if (sec.empty) { box.appendChild(el(doc, 'p', 'muted', sec.emptyText)); return box; }
    var table = el(doc, 'table', '');
    var thead = el(doc, 'thead', ''), hr = el(doc, 'tr', '');
    sec.columns.forEach(function (c) { hr.appendChild(el(doc, 'th', 'c-' + c.col, c.label)); });
    thead.appendChild(hr);
    table.appendChild(thead);
    sec.groups.forEach(function (g) {
      var tb = el(doc, 'tbody', '');
      if (g.title) {
        var gr = el(doc, 'tr', 'group'), gh = el(doc, 'th', '', g.title);
        gh.setAttribute('colspan', String(Math.max(1, sec.columns.length)));
        gr.appendChild(gh);
        tb.appendChild(gr);
      }
      g.rows.forEach(function (row) {
        var tr = el(doc, 'tr', (row.cls + (row.color ? ' hosted' : '')).trim());
        if (row.color) tr.style.setProperty('--hc', row.color);
        row.cells.forEach(function (cell) {
          var td = el(doc, 'td', 'c-' + cell.col + (cell.cls && cell.col !== 'state' ? ' ' + cell.cls : ''));
          td.setAttribute('data-label', cell.label);
          if (cell.title) td.setAttribute('title', cell.title);
          if (cell.col === 'name' && cell.detail) {
            td.appendChild(el(doc, 'div', 'nm', cell.text));
            td.appendChild(el(doc, 'div', 'detail', cell.detail));
          } else if (cell.col === 'host' && cell.color) {
            var badge = el(doc, 'span', 'hostbadge', cell.text);   // the host name stays text; the tint is extra
            badge.style.setProperty('--hc', cell.color);
            td.appendChild(badge);
          } else if (cell.col === 'state') {
            td.appendChild(el(doc, 'span', 'dot ' + cell.cls));
            td.appendChild(el(doc, 'span', 'st ' + cell.cls, cell.text));
          } else {
            td.textContent = cell.text;
          }
          tr.appendChild(td);
        });
        tb.appendChild(tr);
      });
      table.appendChild(tb);
    });
    box.appendChild(table);
    return box;
  }

  function drawHosts(doc, sec) {
    var box = el(doc, 'section', 'hosts');
    box.appendChild(el(doc, 'h2', '', 'Hosts (load 1 / 5 / 15 min)'));
    if (!sec.hosts.length) { box.appendChild(el(doc, 'p', 'muted', sec.emptyText)); return box; }
    var ul = el(doc, 'ul', 'hostlist');
    sec.hosts.forEach(function (h) {
      var li = el(doc, 'li', (h.cls + (h.color ? ' hosted' : '')).trim());
      if (h.color) li.style.setProperty('--hc', h.color);
      if (h.title) li.setAttribute('title', h.title);
      var hn = el(doc, 'span', 'hname', h.name);
      li.appendChild(hn);
      li.appendChild(el(doc, 'span', 'hload', h.text));
      if (h.swapText) li.appendChild(el(doc, 'span', 'hswap' + (h.swapAmber ? ' amber' : '') + (h.swapUnknown ? ' unknown' : ''), h.swapText));
      ul.appendChild(li);
    });
    box.appendChild(ul);
    return box;
  }

  function drawCi(doc, sec) {
    var box = el(doc, 'section', 'ci' + (sec.stale ? ' stale-ci' : ''));
    box.appendChild(el(doc, 'h2', '', 'CI lanes' + (sec.stale && sec.note ? ' \u2013 ' + sec.note : '')));
    var grid = el(doc, 'div', 'lanes');
    sec.lanes.forEach(function (lane) {
      var card = el(doc, 'div', 'lane ' + lane.state);
      card.appendChild(el(doc, 'div', 'lane-title', lane.title));
      card.appendChild(el(doc, 'div', 'lane-head', lane.headline));
      if (lane.runners.length) {
        var ul = el(doc, 'ul', 'runners');
        lane.runners.forEach(function (r) {
          var li = el(doc, 'li', 'runner ' + r.state);
          li.appendChild(el(doc, 'span', 'dot ' + (r.state === 'busy' ? 'working' : r.state === 'idle' ? 'idle' : 'unknown')));
          li.appendChild(el(doc, 'span', 'rname', r.name));
          li.appendChild(el(doc, 'span', 'rtext', r.text));
          ul.appendChild(li);
        });
        card.appendChild(ul);
      }
      if (lane.queued.length) {
        var q = el(doc, 'ul', 'queuedjobs');
        lane.queued.forEach(function (j) { q.appendChild(el(doc, 'li', j.amber ? 'amber' : '', 'queued: ' + j.text)); });
        if (lane.moreQueued) q.appendChild(el(doc, 'li', 'muted', '+' + lane.moreQueued + ' more queued'));
        card.appendChild(q);
      }
      grid.appendChild(card);
    });
    box.appendChild(grid);
    box.appendChild(el(doc, 'p', 'ci-summary', sec.summary.hosted));
    box.appendChild(el(doc, 'p', 'ci-summary', sec.summary.median));
    return box;
  }

  // Fill the page parts from a model. `parts` = { header, banner, main } elements.
  function renderModel(doc, parts, model) {
    parts.header.textContent = '';
    parts.header.appendChild(el(doc, 'h1', '', model.title));
    var meta = el(doc, 'div', 'meta');
    meta.appendChild(el(doc, 'span', '', model.generated_iso ? 'updated ' + model.generated_iso : 'no data'));
    meta.appendChild(el(doc, 'span', 'muted', model.refreshText));
    parts.header.appendChild(meta);
    parts.banner.textContent = model.banner;
    parts.banner.className = model.stale ? 'banner on' : 'banner';
    parts.main.textContent = '';
    parts.main.className = model.stale ? 'stale' : '';
    model.sections.forEach(function (sec) {
      if (sec.type === 'alerts') parts.main.appendChild(drawAlerts(doc, sec));
      else if (sec.type === 'sessions') parts.main.appendChild(drawSessions(doc, sec));
      else if (sec.type === 'ci') parts.main.appendChild(drawCi(doc, sec));
      else if (sec.type === 'hosts') parts.main.appendChild(drawHosts(doc, sec));
    });
  }

  function start() {
    var doc = document;
    var parts = { header: doc.getElementById('head'), banner: doc.getElementById('banner'), main: doc.getElementById('main') };
    var data = null, failed = false, lastJson = '', timer = null;
    var ci = null, ciFailed = false, ciTimer = null;

    function draw() {
      var model = R.buildModel(data, { now: Date.now() / 1000, fetchFailed: failed, ci: ci, ciFailed: ciFailed });
      var json = JSON.stringify(model);
      doc.title = 'Fleet' + (model.stale ? ' (stale)' : '');
      if (json === lastJson) return;          // nothing changed: leave the page alone (no flicker)
      lastJson = json;
      var y = window.scrollY;
      renderModel(doc, parts, model);
      window.scrollTo(0, y);
    }

    function load() {
      var ctl = new AbortController();
      var t = setTimeout(function () { ctl.abort(); }, 8000);
      fetch('status.json?_=' + Date.now(), { cache: 'no-store', signal: ctl.signal })
        .then(function (r) { if (!r.ok) throw new Error('http ' + r.status); return r.json(); })
        .then(function (d) {
          if (!R.isUsable(d)) throw new Error('unusable status.json');
          data = d; failed = false;
        })
        .catch(function () { failed = true; })
        .then(function () {
          clearTimeout(t);
          draw();
          var secs = R.settings(data && data.ui).refresh_seconds;   // from config.json via status.json, every cycle
          clearTimeout(timer);
          timer = setTimeout(load, secs * 1000);
        });
    }

    // ci.json is fetched on its own timer: the sessions part never waits for it, and it never waits for the sessions.
    function loadCi() {
      var wanted = !data || R.settings(data.ui).sections.indexOf('ci') >= 0;   // not shown, not fetched
      clearTimeout(ciTimer);
      ciTimer = setTimeout(loadCi, 30000);
      if (!wanted) return;
      var ctl = new AbortController();
      var t = setTimeout(function () { ctl.abort(); }, 8000);
      fetch('ci.json?_=' + Date.now(), { cache: 'no-store', signal: ctl.signal })
        .then(function (r) { if (!r.ok) throw new Error('http ' + r.status); return r.json(); })
        .then(function (d) {
          if (!d || typeof d !== 'object' || typeof d.generated_at !== 'number' || !d.lanes) throw new Error('unusable ci.json');
          ci = d; ciFailed = false;
        })
        .catch(function () { ciFailed = true; })
        .then(function () { clearTimeout(t); draw(); });
    }

    draw();
    load();
    loadCi();
    setInterval(draw, 1000);   // the "data is N s old" banner stays honest even when a fetch hangs
  }

  if (typeof document !== 'undefined' && typeof window !== 'undefined') start();
  if (typeof module === 'object' && module.exports) module.exports = { renderModel: renderModel };
})(typeof window !== 'undefined' ? window : globalThis);
