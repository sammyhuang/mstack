'use strict';
// Fleet dashboard: the rendering LOGIC, with no DOM. buildModel() turns a status.json object into a plain
// "model" (what to show, in what order, with what colour class); app.js only draws that model.
// Loads in the browser (window.FleetRender) and in node (require) for the tests.
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory();
  else root.FleetRender = factory();
})(this, function () {
  // Defaults for every setting the page takes from status.json -> ui. The ONLY place to change them is
  // config.json ("web" block); these apply when a key is missing.
  var DEFAULTS = {
    refresh_seconds: 10,
    stale_seconds: 90,
    sections: ['alerts', 'sessions', 'ci', 'hosts'],
    columns: ['name', 'host', 'role', 'model', 'state', 'queue', 'head', 'last_dispatch'],
    group_by: 'kind',
    head_chars: 110,          // optional ui key
    show_detail: true,        // optional ui key: a grey second line (the session's last line) under its name
    detail_chars: 80,         // optional ui key: how much of it
    swap_warn: 80,            // optional ui key: a host's swap over this percent is amber
    idle_amber_minutes: 8,    // optional ui key: idle with queued work is amber only past this
    load_warn: null,          // optional ui key: a host's 5-minute load above this is amber
    ci_wait_amber_minutes: 20, // optional ui key: a CI lane with a wait this long (or more) is amber
    host_colors: {}           // optional ui key: host name -> any CSS colour; others get a fallback from FALLBACK_COLORS
  };
  // Soft, low-saturation tints for hosts not in ui.host_colors. The page blends them into the background
  // (about 20 % as a badge, full as a thin border), so they read in light and dark mode.
  var FALLBACK_COLORS = ['#5b8def', '#d08a3a', '#4aa98a', '#b573c9', '#c9697a', '#8a9a3e', '#4aa3b8', '#9a8470'];
  var KNOWN_SECTIONS = ['alerts', 'sessions', 'ci', 'hosts'];
  var CI_LANE_ORDER = ['windows', 'linux-x64', 'linux-arm', 'macos'];
  var CI_LANE_TITLES = { 'windows': 'Windows', 'linux-x64': 'Linux x64', 'linux-arm': 'Linux arm', 'macos': 'macOS' };
  var CI_DEFAULT_INTERVAL = 90;   // seconds, if the CI file does not say
  var CI_QUEUE_SHOWN = 6;
  var COLUMN_LABELS = {
    name: 'Session', host: 'Host', role: 'Role', model: 'Model', state: 'State',
    queue: 'Queue', head: 'Next in queue', last_dispatch: 'Last dispatch',
    background_tasks: 'Background tasks', state_minutes: 'Time in state'
  };
  var KIND_ORDER = ['steerer', 'builder', 'reviewer'];
  var KIND_TITLES = { steerer: 'Steerers', builder: 'Builders', reviewer: 'Reviewers' };
  var GROUPABLE = ['kind', 'host', 'role', 'state', 'model'];

  function isNum(v) { return typeof v === 'number' && isFinite(v); }
  function isStr(v) { return typeof v === 'string'; }

  // The page settings: status.json's ui block over the defaults. A wrong-typed value falls back to the default.
  function settings(ui) {
    ui = ui && typeof ui === 'object' ? ui : {};
    function posNum(v, d) { return isNum(v) && v > 0 ? v : d; }
    return {
      refresh_seconds: Math.max(2, posNum(ui.refresh_seconds, DEFAULTS.refresh_seconds)),
      stale_seconds: posNum(ui.stale_seconds, DEFAULTS.stale_seconds),
      sections: Array.isArray(ui.sections) ? ui.sections.filter(function (x) { return KNOWN_SECTIONS.indexOf(x) >= 0; }) : DEFAULTS.sections.slice(),
      columns: Array.isArray(ui.columns) ? ui.columns.filter(function (x) { return COLUMN_LABELS.hasOwnProperty(x); }) : DEFAULTS.columns.slice(),
      group_by: isStr(ui.group_by) && GROUPABLE.indexOf(ui.group_by) >= 0 ? ui.group_by : (ui.group_by === undefined ? DEFAULTS.group_by : null),
      head_chars: posNum(ui.head_chars, DEFAULTS.head_chars),
      show_detail: ui.show_detail === false ? false : DEFAULTS.show_detail,
      detail_chars: posNum(ui.detail_chars, DEFAULTS.detail_chars),
      swap_warn: isNum(ui.swap_warn) ? ui.swap_warn : DEFAULTS.swap_warn,
      idle_amber_minutes: isNum(ui.idle_amber_minutes) && ui.idle_amber_minutes >= 0 ? ui.idle_amber_minutes : DEFAULTS.idle_amber_minutes,
      load_warn: isNum(ui.load_warn) ? ui.load_warn : DEFAULTS.load_warn,
      ci_wait_amber_minutes: isNum(ui.ci_wait_amber_minutes) && ui.ci_wait_amber_minutes > 0 ? ui.ci_wait_amber_minutes : DEFAULTS.ci_wait_amber_minutes,
      host_colors: ui.host_colors && typeof ui.host_colors === 'object' && !Array.isArray(ui.host_colors) ? ui.host_colors : DEFAULTS.host_colors
    };
  }

  // Is this parsed JSON a usable status file? (a half-written or wrong file counts as a failed fetch)
  // The colour of a host: ui.host_colors[name] if it is a usable string, else a fallback picked by a hash of the
  // NAME alone, so a host keeps its colour across refreshes and whatever else is in the roster. No name, no colour.
  function hostColor(name, map) {
    if (!isStr(name) || !name) return '';
    if (map && Object.prototype.hasOwnProperty.call(map, name)) {
      var c = map[name];
      if (isStr(c) && c.trim() && c.length <= 80) return c.trim();
    }
    var h = 2166136261;
    for (var i = 0; i < name.length; i++) { h ^= name.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0; }
    return FALLBACK_COLORS[h % FALLBACK_COLORS.length];
  }

  function isUsable(data) {
    return !!data && typeof data === 'object' && !Array.isArray(data) && isNum(data.generated_at) && Array.isArray(data.sessions);
  }

  function fmtMinutes(m) {
    m = Math.round(m);
    if (m < 60) return m + ' m';
    var h = Math.floor(m / 60), r = m % 60;
    return r ? h + ' h ' + r + ' m' : h + ' h';
  }
  function fmtAge(sec) { return sec < 120 ? sec + ' s' : Math.round(sec / 60) + ' min'; }

  // Never show old data as live. Stale = a failed fetch, no timestamp, or older than stale_seconds.
  function staleness(data, nowSec, fetchFailed, st) {
    var gen = data && isNum(data.generated_at) ? data.generated_at : null;
    if (gen === null) {
      return { stale: true, age: null, text: fetchFailed ? 'no data: the status file could not be read' : 'no data yet' };
    }
    var diff = nowSec - gen;
    var age = Math.max(0, Math.round(diff));
    var old = diff > st.stale_seconds;
    if (!fetchFailed && !old) return { stale: false, age: age, text: '' };
    return { stale: true, age: age, text: 'data is ' + fmtAge(age) + ' old' + (fetchFailed ? ' (the last fetch failed)' : '') };
  }

  function stateView(s, st) {
    var state = s.state, mins = s.state_minutes;
    if (state === 'working' || state === 'idle') {
      var text = state + (isNum(mins) ? ' ' + fmtMinutes(mins) : '');
      var cls = state;
      var title = s.detail || '';
      if (state === 'idle' && isNum(mins) && mins > st.idle_amber_minutes && isNum(s.queue_depth) && s.queue_depth > 0) {
        cls = 'idle-amber';
        title = 'idle with queued work for over ' + st.idle_amber_minutes + ' min' + (title ? ': ' + title : '');
      }
      return { text: text, cls: cls, title: title };
    }
    if (state === 'steering') return { text: 'steering', cls: 'steering', title: s.detail || '' };
    return { text: 'unknown', cls: 'unknown', title: s.detail || '' };   // anything else is never guessed
  }

  function modelView(s) {
    if (!isStr(s.model) || !s.model) return { text: 'unknown', cls: 'unknown', title: '' };
    if (s.model_source === 'hint') return { text: s.model + ' *', cls: 'hint', title: 'from the config hint, not read from the session' };
    return { text: s.model, cls: '', title: '' };
  }

  // A null number: "unknown" when the whole session state is unknown, else "-" (not applicable, e.g. the steerer has no queue).
  function nullNumber(s) {
    return s.state === 'working' || s.state === 'idle' || s.state === 'steering'
      ? { text: '–', cls: 'na', title: 'not applicable' }
      : { text: 'unknown', cls: 'unknown', title: '' };
  }

  function cellFor(col, s, st) {
    var v;
    switch (col) {
      case 'name':
        v = st.show_detail && isStr(s.detail) ? s.detail.trim() : '';
        return { text: String(s.name == null ? 'unknown' : s.name), cls: 'name', title: v,
                 detail: v.length > st.detail_chars ? v.slice(0, st.detail_chars - 1) + '\u2026' : v };
      case 'host': return { text: isStr(s.host) && s.host ? s.host : 'unknown', cls: 'hostbadge', title: '', color: hostColor(s.host, st.host_colors) };
      case 'role': return { text: isStr(s.role) ? s.role : '', cls: 'role', title: '' };
      case 'model': return modelView(s);
      case 'state': return stateView(s, st);
      case 'background_tasks':
        if (!isNum(s.background_tasks)) return nullNumber(s);
        return { text: String(s.background_tasks), cls: '', title: '' };
      case 'state_minutes':
        if (!isNum(s.state_minutes)) return nullNumber(s);
        return { text: fmtMinutes(s.state_minutes), cls: '', title: '' };
      case 'queue':
        if (!isNum(s.queue_depth)) return nullNumber(s);
        return { text: String(s.queue_depth), cls: '', title: '' };
      case 'head':
        v = isStr(s.queue_head) ? s.queue_head : '';
        return { text: v.length > st.head_chars ? v.slice(0, st.head_chars - 1) + '…' : v, cls: 'head', title: v };
      case 'last_dispatch':
        if (!isNum(s.last_dispatch_minutes)) return nullNumber(s);
        return { text: s.last_dispatch_minutes < 1 ? 'just now' : fmtMinutes(s.last_dispatch_minutes) + ' ago', cls: '', title: '' };
    }
    return { text: '', cls: '', title: '' };
  }

  function groupSessions(sessions, groupBy) {
    if (!groupBy) return [{ title: '', key: '', sessions: sessions.slice() }];
    var order = [], map = {};
    sessions.forEach(function (s) {
      var key = isStr(s[groupBy]) && s[groupBy] ? s[groupBy] : 'unknown';
      if (!map.hasOwnProperty(key)) { map[key] = []; order.push(key); }
      map[key].push(s);
    });
    if (groupBy === 'kind') {   // steerers, builders, reviewers first, anything else after in first-seen order
      order.sort(function (a, b) {
        var ia = KIND_ORDER.indexOf(a), ib = KIND_ORDER.indexOf(b);
        return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
      });
    }
    return order.map(function (key) {
      var title = groupBy === 'kind' && KIND_TITLES[key] ? KIND_TITLES[key] : key;
      return { title: title + ' (' + map[key].length + ')', key: key, sessions: map[key] };
    });
  }

  function alertsSection(data) {
    var list = Array.isArray(data.alerts) ? data.alerts : [];
    var red = [], amber = [];
    list.forEach(function (a) {
      if (!a || typeof a !== 'object') return;
      var item = { level: a.level === 'red' ? 'red' : 'amber', text: isStr(a.text) ? a.text : '' };
      (item.level === 'red' ? red : amber).push(item);
    });
    return { type: 'alerts', alerts: red.concat(amber), emptyText: 'no alerts' };
  }

  function sessionsSection(data, st) {
    var sessions = Array.isArray(data.sessions) ? data.sessions.filter(function (x) { return x && typeof x === 'object'; }) : [];
    var cols = st.columns.map(function (c) { return { col: c, label: COLUMN_LABELS[c] }; });
    var groups = groupSessions(sessions, st.group_by).map(function (g) {
      return {
        title: g.title,
        rows: g.sessions.map(function (s) {
          var cells = st.columns.map(function (c) {
            var cell = cellFor(c, s, st);
            return { col: c, label: COLUMN_LABELS[c], text: cell.text, cls: cell.cls, title: cell.title, color: cell.color || '', detail: cell.detail || '' };
          });
          var stateCls = stateView(s, st).cls;
          return { name: String(s.name == null ? '' : s.name), cls: stateCls === 'idle-amber' ? 'amber' : '', color: hostColor(s.host, st.host_colors), cells: cells };
        })
      };
    });
    return { type: 'sessions', columns: cols, groups: groups, empty: sessions.length === 0, emptyText: 'no sessions in the roster' };
  }

  function hostsSection(data, st) {
    var hosts = data.hosts && typeof data.hosts === 'object' ? data.hosts : {};
    return {
      type: 'hosts',
      hosts: Object.keys(hosts).map(function (name) {
        var h = hosts[name] && typeof hosts[name] === 'object' ? hosts[name] : {};
        var load = h.load;
        if (!Array.isArray(load) || load.length < 3 || !load.every(isNum)) {
          return { name: name, text: 'unknown', cls: 'unknown', title: 'load average not available', color: hostColor(name, st.host_colors),
                   swapText: ('swap_percent' in h) ? (isNum(h.swap_percent) ? 'swap ' + Math.round(h.swap_percent) + '%' : 'swap unknown') : '', swapAmber: isNum(h.swap_percent) && h.swap_percent > st.swap_warn, swapUnknown: ('swap_percent' in h) && !isNum(h.swap_percent) };
        }
        var warn = st.load_warn !== null && load[1] > st.load_warn;
        var swapKnown = isNum(h.swap_percent), swapWarn = swapKnown && h.swap_percent > st.swap_warn;
        var swapText = ('swap_percent' in h) ? (swapKnown ? 'swap ' + Math.round(h.swap_percent) + '%' : 'swap unknown') : '';
        return {
          name: name,
          swapText: swapText, swapAmber: swapWarn, swapUnknown: swapText === 'swap unknown',
          text: load.slice(0, 3).map(function (x) { return String(Math.round(x * 100) / 100); }).join(' / '),
          cls: warn || swapWarn ? 'amber' : '',
          color: hostColor(name, st.host_colors),
          title: '1 / 5 / 15 min load average' + (warn ? '; the 5-minute load is over ' + st.load_warn : '') + (swapWarn ? '; swap is over ' + st.swap_warn + '%' : '')
        };
      }),
      emptyText: 'no hosts'
    };
  }


  // ---- CI lanes (v1): its own file, its own freshness, never blocks the sessions part ----
  function numText(v, suffix) { return isNum(v) ? String(v) + (suffix || '') : 'unknown'; }

  function jobText(job, pr, branch) {
    var what = isStr(job) && job ? job : 'a job';
    if (isNum(pr)) return what + ' · PR #' + pr;
    if (isStr(branch) && branch) return what + ' · ' + branch;
    return what;
  }

  function ciRunnerRow(rn) {
    if (!rn || typeof rn !== 'object' || !isStr(rn.name) || typeof rn.busy !== 'boolean') {
      return { name: rn && isStr(rn.name) ? rn.name : 'unknown', state: 'unknown', text: 'unknown' };
    }
    if (!rn.busy) return { name: rn.name, state: 'idle', text: 'idle' };
    var t = jobText(rn.job, rn.pr, rn.branch);
    return { name: rn.name, state: 'busy', text: isNum(rn.minutes) ? t + ' · ' + fmtMinutes(rn.minutes) : t };
  }

  function ciLane(key, lane, unknownWhy, st) {
    var title = CI_LANE_TITLES[key] || key;
    if (unknownWhy) return { key: key, title: title, state: 'unknown', headline: unknownWhy, amber: false, runners: [], queued: [], moreQueued: 0 };
    if (!lane || typeof lane !== 'object') return { key: key, title: title, state: 'unknown', headline: 'unknown (not in the CI file)', amber: false, runners: [], queued: [], moreQueued: 0 };
    var parts = [numText(lane.runners_online) + '/' + numText(lane.runners_total) + ' online', 'busy ' + numText(lane.busy), 'queued ' + numText(lane.queued),
      'longest wait ' + numText(lane.longest_wait_minutes, ' min')];
    if (isNum(lane.parked) && lane.parked > 0) parts.push('parked ' + lane.parked);
    var queuedJobs = Array.isArray(lane.queued_jobs) ? lane.queued_jobs.filter(function (q) { return q && typeof q === 'object'; }) : [];
    var worst = isNum(lane.longest_wait_minutes) ? lane.longest_wait_minutes : 0;
    queuedJobs.forEach(function (qj) { if (isNum(qj.wait_minutes) && qj.wait_minutes > worst) worst = qj.wait_minutes; });
    var amber = worst >= st.ci_wait_amber_minutes;
    return {
      key: key, title: title, state: amber ? 'amber' : 'ok', headline: parts.join(', '), amber: amber,
      runners: (Array.isArray(lane.runners) ? lane.runners : []).map(ciRunnerRow),
      queued: queuedJobs.slice(0, CI_QUEUE_SHOWN).map(function (qj) {
        var w = isNum(qj.wait_minutes) ? qj.wait_minutes : null;
        return { text: jobText(qj.job, qj.pr, qj.branch) + ' · waiting ' + (w === null ? 'unknown' : fmtMinutes(w)), amber: w !== null && w >= st.ci_wait_amber_minutes };
      }),
      moreQueued: Math.max(0, queuedJobs.length - CI_QUEUE_SHOWN)
    };
  }

  // ci: the parsed CI file (see READS.ci) or null; failed: the last fetch of it failed. Old or unreadable numbers are never shown as live.
  function ciSection(ci, now, failed, st) {
    var usable = !!ci && typeof ci === 'object' && isNum(ci.generated_at) && ci.lanes && typeof ci.lanes === 'object';
    var sec = { type: 'ci', stale: true, note: '', lanes: [], summary: { hosted: 'unknown', median: 'unknown' } };
    var why = '';
    if (!usable) {
      why = failed ? 'unknown (the CI file could not be read)' : 'unknown (no CI data yet)';
      sec.note = why;
    } else {
      var interval = isNum(ci.interval_seconds) && ci.interval_seconds > 0 ? ci.interval_seconds : CI_DEFAULT_INTERVAL;
      var age = Math.max(0, now - ci.generated_at);
      var mins = Math.max(1, Math.round(age / 60));
      if (age > 3 * interval || failed) why = 'unknown / ' + mins + ' min old' + (failed ? ' (the last fetch failed)' : '');
      else if (ci.runners_readable === false) why = 'unknown (GitHub could not be read)';
      sec.note = why;
    }
    sec.stale = !!why;
    var keys = [];
    if (usable) {
      CI_LANE_ORDER.forEach(function (k) { keys.push(k); });
      Object.keys(ci.lanes).forEach(function (k) { if (keys.indexOf(k) < 0) keys.push(k); });
    } else {
      keys = CI_LANE_ORDER.slice();
    }
    sec.lanes = keys.map(function (k) { return ciLane(k, usable ? ci.lanes[k] : null, why, st); });
    if (!why) {
      var hosted = ci.hosted, stats = ci.stats;
      if (hosted && typeof hosted === 'object') {
        sec.summary.hosted = 'hosted minutes: windows ' + numText(hosted.windows_minutes) + ', linux ' + numText(hosted.linux_minutes) +
          ', macos ' + numText(hosted.macos_minutes) + '; estimated spend ' + (isNum(hosted.est_dollars) ? '$' + hosted.est_dollars.toFixed(2) : 'unknown') +
          (isNum(hosted.cache_age_minutes) ? ' (as of ' + hosted.cache_age_minutes + ' min ago)' : '');
      } else sec.summary.hosted = 'hosted minutes and spend: unknown';
      if (stats && typeof stats === 'object' && isNum(stats.windows_leg_median_minutes)) {
        sec.summary.median = 'Windows median leg: ' + stats.windows_leg_median_minutes + ' min' + (isNum(stats.windows_legs_sampled) ? ' (' + stats.windows_legs_sampled + ' legs)' : '');
      } else sec.summary.median = 'Windows median leg: unknown';
    } else {
      sec.summary.hosted = 'hosted minutes and spend: unknown';
      sec.summary.median = 'Windows median leg: unknown';
    }
    return sec;
  }

  // The whole page as plain data. opts: { now: epoch seconds, fetchFailed: bool, ci: the parsed CI file or null, ciFailed: bool }.
  // `data` is the LAST good status.json (null if none yet); it is never mutated.
  function buildModel(data, opts) {
    opts = opts || {};
    var now = isNum(opts.now) ? opts.now : Date.now() / 1000;
    var usable = isUsable(data);
    var st = settings(usable ? data.ui : null);
    var stale = staleness(usable ? data : null, now, !!opts.fetchFailed, st);
    var model = {
      title: 'Fleet',
      generated_iso: usable && isStr(data.generated_iso) ? data.generated_iso : '',
      refreshText: 'refreshing every ' + st.refresh_seconds + ' s',
      refresh_seconds: st.refresh_seconds,
      stale: stale.stale,
      banner: stale.stale ? stale.text : '',
      sections: []
    };
    if (!usable) return model;
    st.sections.forEach(function (name) {
      if (name === 'alerts') model.sections.push(alertsSection(data));
      else if (name === 'sessions') model.sections.push(sessionsSection(data, st));
      else if (name === 'ci') model.sections.push(ciSection(opts.ci || null, now, !!opts.ciFailed, st));
      else if (name === 'hosts') model.sections.push(hostsSection(data, st));
    });
    return model;
  }

  // Every key the page reads from status.json. The test checks these against sample-status.json and
  // against the source of this file, so a field the exporter lacks is found before the page is.
  var READS = {
    top: ['generated_at', 'generated_iso', 'ui', 'alerts', 'hosts', 'sessions'],
    ui: ['refresh_seconds', 'stale_seconds', 'sections', 'columns', 'group_by'],
    uiOptional: ['head_chars', 'idle_amber_minutes', 'load_warn', 'host_colors', 'ci_wait_amber_minutes', 'show_detail', 'detail_chars', 'swap_warn'],
    ci: ['generated_at', 'interval_seconds', 'runners_readable', 'lanes', 'hosted', 'stats'],
    lane: ['runners_total', 'runners_online', 'busy', 'queued', 'longest_wait_minutes', 'parked', 'runners', 'queued_jobs'],
    runner: ['name', 'busy', 'job', 'branch', 'pr', 'minutes'],
    queuedJob: ['job', 'branch', 'pr', 'wait_minutes'],
    hosted: ['windows_minutes', 'linux_minutes', 'macos_minutes', 'est_dollars', 'cache_age_minutes'],
    stats: ['windows_leg_median_minutes', 'windows_legs_sampled'],
    session: ['name', 'host', 'kind', 'role', 'model', 'model_source', 'state', 'state_minutes', 'detail', 'background_tasks',
              'queue_depth', 'queue_head', 'last_dispatch_minutes'],
    alert: ['level', 'text'],
    host: ['load', 'swap_percent']
  };

  return {
    DEFAULTS: DEFAULTS, READS: READS, COLUMN_LABELS: COLUMN_LABELS,
    settings: settings, ciSection: ciSection, hostColor: hostColor, FALLBACK_COLORS: FALLBACK_COLORS, isUsable: isUsable, staleness: staleness, stateView: stateView, modelView: modelView,
    cellFor: cellFor, groupSessions: groupSessions, fmtMinutes: fmtMinutes, buildModel: buildModel
  };
});
