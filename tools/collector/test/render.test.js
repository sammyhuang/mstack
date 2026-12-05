'use strict';
// Run: node --test ~/dev/personal/fleet-tools/test/     (no browser, no libraries)
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const R = require('../web/render.js');
const { renderModel } = require('../web/app.js');

const WEB = path.join(__dirname, '..', 'web');
// The real snapshot, with the optional ui keys of later versions taken out so each test sets what it needs.
const sample = () => {
  const d = JSON.parse(fs.readFileSync(path.join(WEB, 'sample-status.json'), 'utf8'));
  d.ui.sections = ['alerts', 'sessions', 'hosts'];
  delete d.ui.host_colors; delete d.ui.ci_wait_amber_minutes;
  return d;
};
const model = (d, o) => R.buildModel(d, Object.assign({ now: d.generated_at + 5, fetchFailed: false }, o));
const sec = (m, type) => m.sections.find((s) => s.type === type);
const session = (over) => Object.assign({
  name: 'x', host: 'h', kind: 'builder', role: 'r', model: 'Sonnet 5.5', model_source: 'pane', state: 'idle',
  state_minutes: 3, detail: '', background_tasks: 0, queue_depth: 0, queue_head: '', last_dispatch_minutes: 1
}, over);
const withSessions = (list) => Object.assign(sample(), { sessions: list });
const cellOf = (m, name, col) => {
  for (const g of sec(m, 'sessions').groups) for (const r of g.rows) if (r.name === name) return r.cells.find((c) => c.col === col);
};

test('groups come out steerers, builders, reviewers, whatever the input order', () => {
  const d = sample();
  assert.deepEqual(sec(model(d), 'sessions').groups.map((g) => g.title.replace(/ \(\d+\)$/, '')), ['Steerers', 'Builders', 'Reviewers']);
  const shuffled = withSessions([session({ name: 'r', kind: 'reviewer' }), session({ name: 'b', kind: 'builder' }), session({ name: 's', kind: 'steerer' }), session({ name: 'o', kind: 'other' })]);
  assert.deepEqual(sec(model(shuffled), 'sessions').groups.map((g) => g.title), ['Steerers (1)', 'Builders (1)', 'Reviewers (1)', 'other (1)']);
});

test('rows keep the roster order inside a group and the group count is right', () => {
  const m = model(sample());
  const total = sec(m, 'sessions').groups.reduce((n, g) => n + g.rows.length, 0);
  assert.equal(total, sample().sessions.length);
  const builders = sec(m, 'sessions').groups.find((g) => g.title.startsWith('Builders'));
  const want = sample().sessions.filter((s) => s.kind === 'builder').map((s) => s.name);
  assert.deepEqual(builders.rows.map((r) => r.name), want);
});

test('columns follow ui.columns in that order and an unknown column name is ignored', () => {
  const d = sample();
  assert.deepEqual(sec(model(d), 'sessions').columns.map((c) => c.col), d.ui.columns);
  d.ui.columns = ['state', 'nonsense', 'name', 'head'];
  const m = model(d);
  assert.deepEqual(sec(m, 'sessions').columns.map((c) => c.col), ['state', 'name', 'head']);
  assert.deepEqual(sec(m, 'sessions').groups[0].rows[0].cells.map((c) => c.col), ['state', 'name', 'head']);
});

test('sections: ui.sections picks and orders them; an unknown name is ignored', () => {
  const d = sample();
  d.ui.sections = ['hosts', 'bogus', 'alerts'];
  assert.deepEqual(model(d).sections.map((s) => s.type), ['hosts', 'alerts']);
  d.ui.sections = ['sessions'];
  assert.deepEqual(model(d).sections.map((s) => s.type), ['sessions']);
});

test('stale rule: fresh, 90 s, 91 s old, fetch error', () => {
  const d = sample(), g = d.generated_at;
  assert.equal(R.buildModel(d, { now: g + 5 }).stale, false);
  assert.equal(R.buildModel(d, { now: g + 90 }).stale, false);
  const old = R.buildModel(d, { now: g + 91 });
  assert.equal(old.stale, true);
  assert.equal(old.banner, 'data is 91 s old');
  const failed = R.buildModel(d, { now: g + 5, fetchFailed: true });
  assert.equal(failed.stale, true);
  assert.match(failed.banner, /^data is 5 s old \(the last fetch failed\)$/);
  assert.equal(R.buildModel(d, { now: g + 400 }).banner, 'data is 7 min old');
  assert.equal(R.buildModel(d, { now: g - 30 }).stale, false);   // a clock a little behind is not "old"
});

test('stale limit comes from ui.stale_seconds, nothing else', () => {
  const d = sample();
  d.ui.stale_seconds = 30;
  assert.equal(R.buildModel(d, { now: d.generated_at + 31 }).stale, true);
  assert.equal(R.buildModel(d, { now: d.generated_at + 30 }).stale, false);
  d.ui.stale_seconds = 'oops';   // a wrong type falls back to 90
  assert.equal(R.buildModel(d, { now: d.generated_at + 89 }).stale, false);
  assert.equal(R.buildModel(d, { now: d.generated_at + 91 }).stale, true);
});

test('no data at all: a banner, no sections, never "live"', () => {
  const none = R.buildModel(null, { now: 1000 });
  assert.equal(none.stale, true);
  assert.equal(none.banner, 'no data yet');
  assert.deepEqual(none.sections, []);
  assert.equal(R.buildModel(null, { now: 1000, fetchFailed: true }).banner, 'no data: the status file could not be read');
  assert.equal(R.isUsable({}), false);
  assert.equal(R.isUsable({ generated_at: 1, sessions: 'x' }), false);
  assert.equal(R.isUsable(sample()), true);
});

test('refresh text and interval come from ui.refresh_seconds', () => {
  const d = sample();
  assert.equal(model(d).refreshText, 'refreshing every 10 s');
  d.ui.refresh_seconds = 30;
  assert.equal(model(d).refresh_seconds, 30);
  assert.equal(model(d).refreshText, 'refreshing every 30 s');
  delete d.ui.refresh_seconds;
  assert.equal(model(d).refresh_seconds, 10);
});

test('unknown renders as "unknown", never a guess', () => {
  const d = withSessions([
    session({ name: 'u', state: 'unknown', state_minutes: null, queue_depth: null, last_dispatch_minutes: null, model: null, model_source: null }),
    session({ name: 'weird', state: 'sleeping' }),
    session({ name: 'missing', state: undefined })
  ]);
  const m = model(d);
  for (const n of ['u', 'weird', 'missing']) {
    assert.deepEqual([cellOf(m, n, 'state').text, cellOf(m, n, 'state').cls], ['unknown', 'unknown']);
  }
  assert.equal(cellOf(m, 'u', 'model').text, 'unknown');
  assert.equal(cellOf(m, 'u', 'queue').text, 'unknown');
  assert.equal(cellOf(m, 'u', 'last_dispatch').text, 'unknown');
});

test('state text: minutes shown, steering has none', () => {
  const d = withSessions([session({ name: 'w', state: 'working', state_minutes: 7 }), session({ name: 'i', state: 'idle', state_minutes: 3 }),
    session({ name: 's', kind: 'steerer', state: 'steering', state_minutes: null, queue_depth: null, last_dispatch_minutes: null }),
    session({ name: 'long', state: 'working', state_minutes: 135 })]);
  const m = model(d);
  assert.equal(cellOf(m, 'w', 'state').text, 'working 7 m');
  assert.equal(cellOf(m, 'i', 'state').text, 'idle 3 m');
  assert.equal(cellOf(m, 's', 'state').text, 'steering');
  assert.equal(cellOf(m, 'long', 'state').text, 'working 2 h 15 m');
  assert.equal(cellOf(m, 's', 'queue').text, '\u2013');   // not applicable, and not called unknown
});

test('model: hint gets the marker, pane does not', () => {
  const d = withSessions([session({ name: 'a', model_source: 'hint' }), session({ name: 'b', model_source: 'pane', model: 'Opus 5.5' })]);
  const m = model(d);
  assert.equal(cellOf(m, 'a', 'model').text, 'Sonnet 5.5 *');
  assert.equal(cellOf(m, 'b', 'model').text, 'Opus 5.5');
  for (const s of sample().sessions.filter((x) => x.model_source === 'hint')) {
    assert.ok(cellOf(model(sample()), s.name, 'model').text.endsWith(' *'), s.name);
  }
});

test('idle with queued work is amber only past 8 minutes', () => {
  const at = (mins, depth) => {
    const m = model(withSessions([session({ name: 'q', state: 'idle', state_minutes: mins, queue_depth: depth })]));
    return { cls: cellOf(m, 'q', 'state').cls, row: sec(m, 'sessions').groups[0].rows[0].cls };
  };
  assert.deepEqual(at(3, 2), { cls: 'idle', row: '' });
  assert.deepEqual(at(8, 2), { cls: 'idle', row: '' });          // exactly 8 is still a normal gap
  assert.deepEqual(at(9, 2), { cls: 'idle-amber', row: 'amber' });
  assert.deepEqual(at(60, 0), { cls: 'idle', row: '' });         // idle with nothing queued is fine
  assert.deepEqual(at(60, null), { cls: 'idle', row: '' });
  const w = model(withSessions([session({ name: 'w', state: 'working', state_minutes: 99, queue_depth: 4 })]));
  assert.equal(cellOf(w, 'w', 'state').cls, 'working');
  const d = withSessions([session({ name: 'q', state: 'idle', state_minutes: 9, queue_depth: 2 })]);
  d.ui.idle_amber_minutes = 20;                                     // optional ui key
  assert.equal(cellOf(model(d), 'q', 'state').cls, 'idle');
});

test('queue head is cut and the full text kept for the tooltip; last dispatch wording', () => {
  const long = 'x'.repeat(300);
  const d = withSessions([session({ name: 'a', queue_head: long, last_dispatch_minutes: 0 }), session({ name: 'b', last_dispatch_minutes: 5 }), session({ name: 'c', last_dispatch_minutes: 75 })]);
  const m = model(d);
  assert.equal(cellOf(m, 'a', 'head').text.length, 110);
  assert.ok(cellOf(m, 'a', 'head').text.endsWith('\u2026'));
  assert.equal(cellOf(m, 'a', 'head').title, long);
  assert.equal(cellOf(m, 'a', 'last_dispatch').text, 'just now');
  assert.equal(cellOf(m, 'b', 'last_dispatch').text, '5 m ago');
  assert.equal(cellOf(m, 'c', 'last_dispatch').text, '1 h 15 m ago');
});

test('alerts: empty shows "no alerts"; red before amber', () => {
  const d = sample();
  d.alerts = [];
  assert.deepEqual(sec(model(d), 'alerts'), { type: 'alerts', alerts: [], emptyText: 'no alerts' });
  d.alerts = [{ level: 'amber', text: 'a1' }, { level: 'red', text: 'r1' }, { level: 'amber', text: 'a2' }, { level: 'red', text: 'r2' }];
  assert.deepEqual(sec(model(d), 'alerts').alerts.map((a) => a.text), ['r1', 'r2', 'a1', 'a2']);
  delete d.alerts;
  assert.equal(sec(model(d), 'alerts').alerts.length, 0);
});

test('a roster of zero sessions renders an empty-state, not a crash', () => {
  const m = model(withSessions([]));
  const s = sec(m, 'sessions');
  assert.equal(s.empty, true);
  assert.equal(s.emptyText, 'no sessions in the roster');
  assert.deepEqual(s.groups.flatMap((g) => g.rows), []);
});

test('hosts: load text, amber over ui.load_warn (5-minute), unknown load', () => {
  const d = sample();
  d.hosts = { a: { load: [5, 3.5, 6] }, b: { load: [20, 15.456, 9] }, c: { load: null }, d: {} };
  let h = sec(model(d), 'hosts').hosts;
  assert.equal(h[0].text, '5 / 3.5 / 6');
  assert.ok(h.every((x) => x.cls !== 'amber'));              // no load_warn in ui: never amber
  d.ui.load_warn = 14;
  h = sec(model(d), 'hosts').hosts;
  assert.deepEqual(h.map((x) => x.cls), ['', 'amber', 'unknown', 'unknown']);
  assert.equal(h[1].text, '20 / 15.46 / 9');
  assert.equal(h[2].text, 'unknown');
});

test('grouping setting: none, another field, unusable value', () => {
  const d = sample();
  d.ui.group_by = 'host';
  assert.ok(sec(model(d), 'sessions').groups.every((g) => /^(host-a|host-b|.+) \(\d+\)$/.test(g.title)));
  d.ui.group_by = false;
  assert.equal(sec(model(d), 'sessions').groups.length, 1);
  assert.equal(sec(model(d), 'sessions').groups[0].title, '');
  d.ui.group_by = 'name';                                        // not groupable: one flat group
  assert.equal(sec(model(d), 'sessions').groups.length, 1);
});

test('the header carries the generated time', () => {
  const m = model(sample());
  assert.equal(m.title, 'Fleet');
  assert.equal(m.generated_iso, sample().generated_iso);
});

test('buildModel does not change its input', () => {
  const d = sample(), before = JSON.stringify(d);
  model(d); R.buildModel(d, { now: 1, fetchFailed: true });
  assert.equal(JSON.stringify(d), before);
});

test('every key the page reads exists in sample-status.json', () => {
  const d = sample();
  for (const k of R.READS.top) assert.ok(k in d, 'top-level ' + k);
  for (const k of R.READS.ui) assert.ok(k in d.ui, 'ui.' + k);
  assert.ok(d.sessions.length > 0);
  for (const s of d.sessions) for (const k of R.READS.session) assert.ok(k in s, `session ${s.name} lacks ${k}`);
  for (const [name, h] of Object.entries(d.hosts)) for (const k of R.READS.host) assert.ok(k in h, `host ${name} lacks ${k}`);
  for (const a of d.alerts) for (const k of R.READS.alert) assert.ok(k in a);
  assert.deepEqual(d.sessions.map((s) => s.kind).filter((k) => !['steerer', 'builder', 'reviewer'].includes(k)), []);
});

test('the source reads only keys that are declared in READS (so none is missed)', () => {
  const src = fs.readFileSync(path.join(WEB, 'render.js'), 'utf8').split('// Every key the page reads')[0];
  const declared = {
    s: new Set(R.READS.session), data: new Set(R.READS.top), st: null,
    ui: new Set(R.READS.ui.concat(R.READS.uiOptional)), a: new Set(R.READS.alert), h: new Set(R.READS.host)
  };
  for (const v of ['s', 'data', 'ui', 'a', 'h']) {
    const found = new Set();
    for (const m of src.matchAll(new RegExp('\\b' + v + '\\.([a-z_]+)', 'g'))) found.add(m[1]);
    for (const m of src.matchAll(new RegExp('\\b' + v + '\\[\'([a-z_]+)\'\\]', 'g'))) found.add(m[1]);
    // names that are JS methods or locals, not data keys
    for (const ok of ['length', 'push', 'concat', 'slice', 'filter', 'map', 'sort', 'forEach', 'every', 'indexOf', 'hasOwnProperty', 'join', 'text', 'title']) found.delete(ok);
    for (const k of found) assert.ok(declared[v].has(k), `render.js reads ${v}.${k} but READS does not list it`);
  }
});

test('app.js draws the sample into a fake DOM: unknown and the stale banner show up, nothing uses innerHTML', () => {
  const src = fs.readFileSync(path.join(WEB, 'app.js'), 'utf8');
  assert.ok(!/innerHTML|outerHTML|insertAdjacentHTML|document\.write/.test(src));
  const node = (tag) => ({
    tag, className: '', textContent: '', children: [], attrs: {}, props: {}, style: { setProperty(k, v) { this._p = this._p || {}; this._p[k] = v; } },
    appendChild(c) { this.children.push(c); return c; },
    setAttribute(k, v) { this.attrs[k] = v; }
  });
  const doc = { createElement: node };
  const parts = { header: node('header'), banner: node('div'), main: node('main') };
  const all = (n) => [n].concat(...n.children.map(all));
  const d = withSessions([session({ name: 'u', state: 'unknown', state_minutes: null, queue_depth: null, last_dispatch_minutes: null })]);
  renderModel(doc, parts, R.buildModel(d, { now: d.generated_at + 200 }));
  assert.equal(parts.banner.textContent, 'data is 3 min old');
  assert.equal(parts.banner.className, 'banner on');
  assert.equal(parts.main.className, 'stale');
  const texts = all(parts.main).map((n) => n.textContent);
  assert.ok(texts.includes('unknown'));
  assert.ok(texts.includes('Hosts (load 1 / 5 / 15 min)'));
  const fresh = { header: node('header'), banner: node('div'), main: node('main') };
  renderModel(doc, fresh, R.buildModel(d, { now: d.generated_at + 1 }));
  assert.equal(fresh.banner.className, 'banner');
  assert.equal(fresh.main.className, '');
  // the full real sample draws without throwing
  renderModel(doc, fresh, model(sample()));
  assert.ok(all(fresh.main).length > 50);
});

const hostCell = (m, name) => cellOf(m, name, 'host');
const rowOf = (m, name) => sec(m, 'sessions').groups.flatMap((g) => g.rows).find((r) => r.name === name);

test('host colours: a host in ui.host_colors gets exactly that colour, on cell, row and load card', () => {
  const d = withSessions([session({ name: 'a', host: 'host-a' }), session({ name: 'b', host: 'host-b' })]);
  d.ui.host_colors = { 'host-a': '#4f8cc9', 'host-b': 'rgb(201 138 63)' };
  d.hosts = { 'host-a': { load: [1, 1, 1] }, 'host-b': { load: [1, 1, 1] } };
  const m = model(d);
  assert.equal(hostCell(m, 'a').color, '#4f8cc9');
  assert.equal(rowOf(m, 'a').color, '#4f8cc9');
  assert.equal(hostCell(m, 'b').color, 'rgb(201 138 63)');           // any CSS colour is passed through
  assert.deepEqual(sec(m, 'hosts').hosts.map((h) => h.color), ['#4f8cc9', 'rgb(201 138 63)']);
  assert.equal(hostCell(m, 'a').text, 'host-a');                         // the name stays text
});

test('host colours: a host not in the map gets a stable fallback from the palette', () => {
  const d = withSessions([session({ name: 'a', host: 'host-a' }), session({ name: 'n', host: 'newbox' })]);
  d.ui.host_colors = { 'host-a': '#4f8cc9' };
  const m = model(d);
  assert.equal(hostCell(m, 'a').color, '#4f8cc9');
  assert.ok(R.FALLBACK_COLORS.includes(hostCell(m, 'n').color));
  assert.equal(hostCell(m, 'n').color, R.hostColor('newbox', {}));
  d.ui.host_colors = { 'host-a': 5, newbox: '', other: '#fff' };           // wrong types / empty fall back, not break
  const m2 = model(d);
  assert.ok(R.FALLBACK_COLORS.includes(hostCell(m2, 'a').color));
  assert.ok(R.FALLBACK_COLORS.includes(hostCell(m2, 'n').color));
});

test('host colours: the same host is always the same colour, whatever else is in the roster or the order', () => {
  const names = ['host-a', 'host-b', 'host-c', 'host-d', 'host-e', 'host-f'];
  const first = names.map((n) => R.hostColor(n, {}));
  assert.deepEqual(names.map((n) => R.hostColor(n, undefined)), first);
  assert.deepEqual(names.slice().reverse().map((n) => R.hostColor(n, {})).reverse(), first);
  const a = model(withSessions([session({ name: 'x', host: 'host-c' })]));
  const b = model(withSessions([session({ name: 'y', host: 'host-d' }), session({ name: 'x', host: 'host-c' })]));
  assert.equal(hostCell(a, 'x').color, hostCell(b, 'x').color);
  assert.ok(new Set(first).size >= 3, 'the palette spreads hosts out');
  for (let i = 0; i < 3; i++) assert.equal(model(sample()).sections.length, 3);   // refreshes do not change it
  const s1 = JSON.stringify(model(sample())), s2 = JSON.stringify(model(sample()));
  assert.equal(s1, s2);
});

test('host colours: an empty map, a missing map or a bad one all give fallbacks; no host gives no colour', () => {
  for (const hc of [{}, undefined, null, 'red', ['x'], 7]) {
    const d = withSessions([session({ name: 'a', host: 'host-a' })]);
    if (hc !== undefined) d.ui.host_colors = hc;
    const m = model(d);
    assert.ok(R.FALLBACK_COLORS.includes(hostCell(m, 'a').color), String(hc));
  }
  const d = withSessions([session({ name: 'a', host: null }), session({ name: 'b', host: '' })]);
  const m = model(d);
  assert.equal(hostCell(m, 'a').color, '');
  assert.equal(hostCell(m, 'a').text, 'unknown');
  assert.equal(rowOf(m, 'b').color, '');
});

test('host colours reach the DOM as a --hc property and the host name stays text', () => {
  const node = (tag) => ({ tag, className: '', textContent: '', children: [], attrs: {}, style: { p: {}, setProperty(k, v) { this.p[k] = v; } },
    appendChild(c) { this.children.push(c); return c; }, setAttribute(k, v) { this.attrs[k] = v; } });
  const doc = { createElement: node };
  const parts = { header: node('h'), banner: node('d'), main: node('m') };
  const all = (n) => [n].concat(...n.children.map(all));
  const d = withSessions([session({ name: 'a', host: 'host-a' })]);
  d.ui.host_colors = { 'host-a': '#4f8cc9' };
  d.hosts = { 'host-a': { load: [1, 1, 1] } };
  renderModel(doc, parts, model(d));
  const nodes = all(parts.main);
  assert.ok(nodes.some((n) => n.className === 'hostbadge' && n.textContent === 'host-a' && n.style.p['--hc'] === '#4f8cc9'));
  assert.ok(nodes.some((n) => /\bhosted\b/.test(n.className) && n.tag === 'tr' && n.style.p['--hc'] === '#4f8cc9'));
  assert.ok(nodes.some((n) => /\bhosted\b/.test(n.className) && n.tag === 'li' && n.style.p['--hc'] === '#4f8cc9'));
});

// ---- CI lanes panel (v1 addendum) ----
const ciSample = () => JSON.parse(fs.readFileSync(path.join(WEB, 'sample-ci.json'), 'utf8'));
const withCi = (extra) => { const d = sample(); d.ui.sections = ['alerts', 'sessions', 'ci', 'hosts']; Object.assign(d.ui, extra || {}); return d; };
const ciModel = (ci, o, extra) => { const d = withCi(extra); return sec(R.buildModel(d, Object.assign({ now: (ci ? ci.generated_at : d.generated_at) + 5, ci }, o)), 'ci'); };
const lane = (m, key) => m.lanes.find((l) => l.key === key);

test('ci: the section appears where ui.sections puts it and is off when not listed', () => {
  const d = withCi();
  assert.deepEqual(R.buildModel(d, { now: d.generated_at, ci: ciSample() }).sections.map((s) => s.type), ['alerts', 'sessions', 'ci', 'hosts']);
  const old = sample();                                  // the existing config without "ci": no panel
  assert.deepEqual(R.buildModel(old, { now: old.generated_at, ci: ciSample() }).sections.map((s) => s.type), ['alerts', 'sessions', 'hosts']);
  delete d.ui.sections;                                  // no setting at all: default order, ci after sessions
  assert.deepEqual(R.buildModel(d, { now: d.generated_at }).sections.map((s) => s.type), ['alerts', 'sessions', 'ci', 'hosts']);
});

test('ci: lane cards in a fixed order with counts, parked only when above zero', () => {
  const ci = ciSample();
  const m = ciModel(ci);
  assert.equal(m.stale, false);
  assert.deepEqual(m.lanes.map((l) => l.key), ['windows', 'linux-x64', 'linux-arm', 'macos']);
  assert.equal(lane(m, 'windows').headline, '2/2 online, busy 2, queued 1, longest wait 19 min, parked 7');
  assert.equal(lane(m, 'linux-x64').headline, '2/6 online, busy 1, queued 0, longest wait 0 min');   // no "parked 0"
  assert.equal(lane(m, 'windows').title, 'Windows');
});

test('ci: runner rows show the job with PR number or branch and minutes; idle says idle', () => {
  const m = ciModel(ciSample());
  const win = lane(m, 'windows').runners;
  assert.equal(win[0].text, 'build and test · PR #1107 · 23 m');
  assert.equal(win[0].state, 'busy');
  const lx = lane(m, 'linux-x64').runners;
  assert.deepEqual([lx[0].state, lx[0].text], ['idle', 'idle']);
  assert.equal(lx[1].text, 'build and test · feature/example-1 · 6 m');   // no PR: the branch
});

test('ci: queued jobs listed (first 6), with the wait; empty queue lists nothing', () => {
  const m = ciModel(ciSample());
  assert.deepEqual(lane(m, 'windows').queued.map((q) => q.text), ['build and test · PR #1110 · waiting 19 m']);
  assert.deepEqual(lane(m, 'linux-x64').queued, []);                     // empty queue
  assert.equal(lane(m, 'linux-x64').moreQueued, 0);
  const ci = ciSample();
  ci.lanes.windows.queued_jobs = Array.from({ length: 9 }, (_, i) => ({ job: 'j' + i, branch: 'b' + i, pr: i, wait_minutes: i }));
  ci.lanes.windows.queued = 9;
  const w = lane(ciModel(ci), 'windows');
  assert.equal(w.queued.length, 6);
  assert.equal(w.moreQueued, 3);
});

test('ci: a long wait is amber (default 20 min, ui.ci_wait_amber_minutes changes it)', () => {
  const ci = ciSample();
  assert.equal(lane(ciModel(ci), 'windows').amber, false);               // 19 min
  assert.equal(lane(ciModel(ci, {}, { ci_wait_amber_minutes: 15 }), 'windows').amber, true);
  ci.lanes.windows.longest_wait_minutes = 20;                            // exactly the limit counts
  const m = ciModel(ci);
  assert.deepEqual([lane(m, 'windows').amber, lane(m, 'windows').state], [true, 'amber']);
  assert.equal(lane(m, 'macos').amber, false);
  const q = ciSample();
  q.lanes.windows.longest_wait_minutes = 0;                              // a queued job alone can make it amber
  q.lanes.windows.queued_jobs[0].wait_minutes = 25;
  assert.equal(lane(ciModel(q), 'windows').amber, true);
  assert.equal(lane(ciModel(q), 'windows').queued[0].amber, true);
});

test('ci: a lane missing from the file is "unknown", not zeros', () => {
  const ci = ciSample();
  delete ci.lanes['linux-arm'];
  const m = ciModel(ci);
  assert.equal(lane(m, 'linux-arm').state, 'unknown');
  assert.match(lane(m, 'linux-arm').headline, /^unknown/);
  assert.deepEqual(lane(m, 'linux-arm').runners, []);
  assert.equal(lane(m, 'windows').state, 'ok');
  ci.lanes.extra = { runners_total: 1, runners_online: 1, busy: 0, queued: 0, longest_wait_minutes: 0, parked: 0, runners: [], queued_jobs: [] };
  assert.equal(ciModel(ci).lanes.at(-1).key, 'extra');                   // an unknown extra lane is still shown, last
});

test('ci: an unreadable runner or a missing number renders as "unknown"', () => {
  const ci = ciSample();
  ci.lanes.windows.runners[0] = { name: 'runner-c' };            // busy missing
  ci.lanes.windows.runners[1] = null;
  ci.lanes.windows.longest_wait_minutes = null;
  const w = lane(ciModel(ci), 'windows');
  assert.deepEqual([w.runners[0].state, w.runners[0].text], ['unknown', 'unknown']);
  assert.equal(w.runners[1].text, 'unknown');
  assert.match(w.headline, /longest wait unknown/);
  assert.equal(w.amber, false);                                          // the 19 min queued job is still read: under 20
  assert.equal(w.state, 'ok');
});

test('ci: runners_readable false shows every lane as unknown, no numbers', () => {
  const ci = ciSample();
  ci.runners_readable = false;
  const m = ciModel(ci);
  assert.equal(m.stale, true);
  assert.equal(m.note, 'unknown (GitHub could not be read)');
  for (const l of m.lanes) { assert.equal(l.state, 'unknown'); assert.deepEqual(l.runners, []); assert.ok(!/\d/.test(l.headline.replace(/^unknown.*/, '')), l.key); }
  assert.equal(m.summary.hosted, 'hosted minutes and spend: unknown');
  assert.equal(m.summary.median, 'Windows median leg: unknown');
});

test('ci: a stale file (older than 3x its interval) says "unknown / N min old", never old numbers', () => {
  const ci = ciSample();                                                  // interval 90 s: limit 270 s
  const fresh = R.buildModel(withCi(), { now: ci.generated_at + 270, ci });
  assert.equal(sec(fresh, 'ci').stale, false);
  const old = sec(R.buildModel(withCi(), { now: ci.generated_at + 271, ci }), 'ci');
  assert.equal(old.stale, true);
  assert.equal(old.note, 'unknown / 5 min old');
  for (const l of old.lanes) assert.deepEqual([l.state, l.runners.length], ['unknown', 0]);
  assert.equal(old.lanes[0].headline, 'unknown / 5 min old');
  const failed = sec(R.buildModel(withCi(), { now: ci.generated_at + 10, ci, ciFailed: true }), 'ci');
  assert.equal(failed.stale, true);                                       // a failed fetch counts as stale too
  assert.match(failed.note, /\(the last fetch failed\)/);
  const noIv = ciSample(); delete noIv.interval_seconds;                  // no interval: 90 s assumed
  assert.equal(sec(R.buildModel(withCi(), { now: noIv.generated_at + 271, ci: noIv }), 'ci').stale, true);
});

test('ci: no ci.json yet, or it could not be read: unknown cards, sessions unaffected', () => {
  const d = withCi();
  const none = R.buildModel(d, { now: d.generated_at, ci: null });
  assert.equal(sec(none, 'ci').note, 'unknown (no CI data yet)');
  assert.equal(sec(none, 'ci').lanes.length, 4);
  assert.ok(sec(none, 'ci').lanes.every((l) => l.state === 'unknown'));
  assert.equal(sec(R.buildModel(d, { now: d.generated_at, ci: null, ciFailed: true }), 'ci').note, 'unknown (the CI file could not be read)');
  assert.equal(none.stale, false);                                        // the sessions part is its own thing
  assert.ok(sec(none, 'sessions').groups.length > 0);
  assert.equal(sec(R.buildModel(d, { now: d.generated_at, ci: { junk: true } }), 'ci').note, 'unknown (no CI data yet)');
});

test('ci: summary line has hosted minutes and spend and the Windows median leg; null hosted is unknown', () => {
  const m = ciModel(ciSample());
  assert.equal(m.summary.hosted, 'hosted minutes: windows 207, linux 2826, macos 0; estimated spend $25.92 (as of 19 min ago)');
  assert.equal(m.summary.median, 'Windows median leg: 41 min (2 legs)');
  const ci = ciSample();
  ci.hosted = null;
  ci.stats.windows_leg_median_minutes = null;
  const n = ciModel(ci);
  assert.equal(n.summary.hosted, 'hosted minutes and spend: unknown');
  assert.equal(n.summary.median, 'Windows median leg: unknown');
  assert.equal(lane(n, 'windows').state === 'unknown', false);            // the lanes are still live
});

test('ci: the sessions part does not depend on ci (same sessions with or without it)', () => {
  const d = withCi();
  const a = sec(R.buildModel(d, { now: d.generated_at + 5, ci: null }), 'sessions');
  const b = sec(R.buildModel(d, { now: d.generated_at + 5, ci: ciSample() }), 'sessions');
  assert.deepEqual(a, b);
});

test('ci: every key the page reads exists in sample-ci.json', () => {
  const ci = ciSample();
  for (const k of R.READS.ci) assert.ok(k in ci, 'ci.' + k);
  for (const [name, l] of Object.entries(ci.lanes)) for (const k of R.READS.lane) assert.ok(k in l, `lane ${name} lacks ${k}`);
  const busyRunner = Object.values(ci.lanes).flatMap((l) => l.runners).find((r) => r.busy);
  for (const k of R.READS.runner) assert.ok(k in busyRunner, 'runner.' + k);
  const q = Object.values(ci.lanes).flatMap((l) => l.queued_jobs)[0];
  for (const k of R.READS.queuedJob) assert.ok(k in q, 'queued_jobs.' + k);
  for (const k of R.READS.hosted) assert.ok(k in ci.hosted, 'hosted.' + k);
  for (const k of R.READS.stats) assert.ok(k in ci.stats, 'stats.' + k);
});

test('ci: the source reads only declared ci keys', () => {
  const src = fs.readFileSync(path.join(WEB, 'render.js'), 'utf8').split('// Every key the page reads')[0];
  const sets = { ci: new Set(R.READS.ci), lane: new Set(R.READS.lane), rn: new Set(R.READS.runner), qj: new Set(R.READS.queuedJob),
    hosted: new Set(R.READS.hosted), stats: new Set(R.READS.stats) };
  for (const v of Object.keys(sets)) {
    for (const m of src.matchAll(new RegExp('\\b' + v + '\\.([a-z_]+)', 'g'))) {
      if (['length', 'push', 'concat', 'slice', 'filter', 'map', 'forEach', 'indexOf', 'toFixed'].includes(m[1])) continue;
      assert.ok(sets[v].has(m[1]), `render.js reads ${v}.${m[1]} but READS does not list it`);
    }
  }
});

test('ci: app.js draws the panel into a fake DOM; stale shows "unknown / N min old" in the heading', () => {
  const node = (tag) => ({ tag, className: '', textContent: '', children: [], attrs: {}, style: { setProperty() {} },
    appendChild(c) { this.children.push(c); return c; }, setAttribute(k, v) { this.attrs[k] = v; } });
  const doc = { createElement: node };
  const all = (n) => [n].concat(...n.children.map(all));
  const d = withCi();
  const parts = { header: node('h'), banner: node('d'), main: node('m') };
  renderModel(doc, parts, R.buildModel(d, { now: ciSample().generated_at + 5, ci: ciSample() }));
  const texts = all(parts.main).map((n) => n.textContent);
  assert.ok(texts.includes('CI lanes'));
  assert.ok(texts.includes('2/2 online, busy 2, queued 1, longest wait 19 min, parked 7'));
  assert.ok(texts.some((t) => t.startsWith('queued: build and test · PR #1110')));
  const ciBox = (parts) => parts.main.children.find((n) => /^ci\b/.test(n.className));
  assert.ok(all(ciBox(parts)).every((n) => !/\bamber\b/.test(n.className)));   // 19 min < 20: nothing amber in the CI part
  const p2 = { header: node('h'), banner: node('d'), main: node('m') };
  const ci = ciSample();
  renderModel(doc, p2, R.buildModel(d, { now: ci.generated_at + 900, ci }));
  assert.ok(all(p2.main).map((n) => n.textContent).includes('CI lanes – unknown / 15 min old'));
  assert.ok(all(ciBox(p2)).every((n) => !/\bamber\b/.test(n.className)));
});

// ---- v1.1: detail line, swap per host, two more optional columns ----
const colsOf = (d, cols) => { d.ui.columns = cols; return model(d); };

test('v1.1 detail: a grey second line under the name, truncated, full text in the tooltip, off by config', () => {
  const long = '\u273b Composing\u2026 ' + 'x'.repeat(200);
  const d = withSessions([session({ name: 'a', detail: long }), session({ name: 'b', detail: '' }), session({ name: 'c', detail: null })]);
  const m = model(d);
  assert.equal(cellOf(m, 'a', 'name').text, 'a');
  assert.equal(cellOf(m, 'a', 'name').detail.length, 80);
  assert.ok(cellOf(m, 'a', 'name').detail.endsWith('\u2026'));
  assert.equal(cellOf(m, 'a', 'name').title, long);
  assert.equal(cellOf(m, 'b', 'name').detail, '');
  assert.equal(cellOf(m, 'c', 'name').detail, '');
  d.ui.detail_chars = 20;
  assert.equal(cellOf(model(d), 'a', 'name').detail.length, 20);
  d.ui.show_detail = false;
  assert.equal(cellOf(model(d), 'a', 'name').detail, '');
  assert.equal(cellOf(model(d), 'a', 'name').title, '');
});

test('v1.1 detail: the real sample shows its details and nothing else changes in the name cell', () => {
  const d = sample();
  const m = model(d);
  const withDetail = d.sessions.filter((s) => s.detail);
  assert.ok(withDetail.length > 0);
  for (const s of withDetail) assert.ok(cellOf(m, s.name, 'name').detail.length > 0, s.name);
});

test('v1.1 swap: shown next to the load, amber over 80 (ui.swap_warn), unknown when null, hidden when the key is absent', () => {
  const d = sample();
  d.hosts = { a: { load: [1, 1, 1], swap_percent: 83 }, b: { load: [1, 1, 1], swap_percent: 80 }, c: { load: [1, 1, 1], swap_percent: null }, d: { load: [1, 1, 1] }, e: { load: null, swap_percent: 91 } };
  const h = sec(model(d), 'hosts').hosts;
  assert.deepEqual(h.map((x) => x.swapText), ['swap 83%', 'swap 80%', 'swap unknown', '', 'swap 91%']);
  assert.deepEqual(h.map((x) => x.swapAmber), [true, false, false, false, true]);   // exactly 80 is not over
  assert.deepEqual(h.map((x) => x.cls), ['amber', '', '', '', 'unknown']);
  assert.equal(h[0].text, '1 / 1 / 1');                                               // load text unchanged
  assert.equal(h[2].swapUnknown, true);
  d.ui.swap_warn = 90;
  assert.deepEqual(sec(model(d), 'hosts').hosts.map((x) => x.swapAmber), [false, false, false, false, true]);
});

test('v1.1 columns: background tasks and time in state are optional through ui.columns', () => {
  const d = sample();
  assert.ok(!sec(model(d), 'sessions').columns.some((c) => c.col === 'background_tasks' || c.col === 'state_minutes'));   // off by default
  const m = colsOf(d, ['name', 'background_tasks', 'state_minutes']);
  assert.deepEqual(sec(m, 'sessions').columns.map((c) => [c.col, c.label]), [['name', 'Session'], ['background_tasks', 'Background tasks'], ['state_minutes', 'Time in state']]);
  const e = withSessions([session({ name: 'w', state: 'working', state_minutes: 75, background_tasks: 3 }), session({ name: 'z', state: 'idle', state_minutes: 0, background_tasks: 0 }),
    session({ name: 'u', state: 'unknown', state_minutes: null, background_tasks: null }), session({ name: 's', kind: 'steerer', state: 'steering', state_minutes: null, background_tasks: null })]);
  e.ui.columns = ['name', 'background_tasks', 'state_minutes'];
  const n = model(e);
  assert.deepEqual([cellOf(n, 'w', 'background_tasks').text, cellOf(n, 'w', 'state_minutes').text], ['3', '1 h 15 m']);
  assert.deepEqual([cellOf(n, 'z', 'background_tasks').text, cellOf(n, 'z', 'state_minutes').text], ['0', '0 m']);
  assert.deepEqual([cellOf(n, 'u', 'background_tasks').text, cellOf(n, 'u', 'state_minutes').text], ['unknown', 'unknown']);   // unknown stays unknown
  assert.deepEqual([cellOf(n, 's', 'background_tasks').text, cellOf(n, 's', 'state_minutes').text], ['\u2013', '\u2013']);
});

test('v1.1 every column stays optional: any subset in any order, including none', () => {
  const d = sample();
  for (const cols of [['detail_nope'], [], ['head'], ['last_dispatch', 'name'], Object.keys(R.COLUMN_LABELS)]) {
    const m = colsOf(d, cols);
    assert.deepEqual(sec(m, 'sessions').columns.map((c) => c.col), cols.filter((c) => R.COLUMN_LABELS[c]));
  }
});

test('v1.1 DOM: the detail is a second line in the name cell and swap sits next to the load', () => {
  const node = (tag) => ({ tag, className: '', textContent: '', children: [], attrs: {}, style: { setProperty() {} },
    appendChild(c) { this.children.push(c); return c; }, setAttribute(k, v) { this.attrs[k] = v; } });
  const doc = { createElement: node };
  const all = (n) => [n].concat(...n.children.map(all));
  const d = withSessions([session({ name: 'a', detail: '\u273b Composing\u2026 (1m 2s)' })]);
  d.hosts = { h: { load: [1, 2, 3], swap_percent: 85 } };
  const parts = { header: node('h'), banner: node('d'), main: node('m') };
  renderModel(doc, parts, model(d));
  const nodes = all(parts.main);
  const det = nodes.find((n) => n.className === 'detail');
  assert.equal(det.textContent, '\u273b Composing\u2026 (1m 2s)');
  assert.ok(nodes.some((n) => n.className === 'nm' && n.textContent === 'a'));
  const sw = nodes.find((n) => /^hswap/.test(n.className));
  assert.equal(sw.textContent, 'swap 85%');
  assert.match(sw.className, /amber/);
});

test('v1.1 every key the page reads (swap_percent, background_tasks, detail) exists in sample-status.json', () => {
  const d = sample();
  assert.ok(Object.values(d.hosts).some((h) => 'swap_percent' in h));
  assert.ok(d.sessions.every((s) => 'background_tasks' in s && 'detail' in s));
});
