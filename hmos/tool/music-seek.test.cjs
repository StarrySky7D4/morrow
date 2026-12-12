'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT_PATH || process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { deferred, fixture, ready, settle } = require('./music-workbench-test-harness.cjs');

const file = path.resolve(__dirname, '../entry/src/main/ets/model/MusicSeek.ets');
const js = ts.transpileModule(fs.readFileSync(file, 'utf8'), { fileName: file, reportDiagnostics: true,
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
assert.deepEqual(js.diagnostics.filter(d => d.category === ts.DiagnosticCategory.Error), []);

function seekHarness({ policy, player } = {}) {
  const timers = new Map(), exported = {}, requested = [], sent = [], seen = [];
  let generation = 0, selected = 'A', running = 0, maximum = 0;
  vm.runInNewContext(js.outputText, { exports: exported,
    setTimeout(fn, ms) { assert.ok(ms > 0 && ms <= 150); timers.set(++generation, fn); return generation; },
    clearTimeout(id) { timers.delete(id); }
  }, { filename: file });
  const seek = new exported.MusicSeek({
    target: () => selected,
    changed: () => seen.push([seek.token(), seek.positionMs()]),
    async apply(token, value, current) {
      maximum = Math.max(++running, maximum);
      try {
        requested.push([token, value]);
        if (policy) await policy(value);
        if (!current()) return;
        sent.push([token, value]);
        if (player) await player(value);
      } finally { running--; }
    }
  });
  return { seek, timers, requested, sent, seen, get maximum() { return maximum; },
    select: token => { selected = token; },
    input: (value, commit = false, token = selected) => seek.input(token, value, commit),
    tick() {
      assert.equal(timers.size, 1);
      const [id, callback] = timers.entries().next().value;
      timers.delete(id); callback();
    }
  };
}

test('a moving thumb publishes every time, samples during motion and holds the preview until release', async () => {
  const h = seekHarness();
  h.input(100.4);
  const first = [...h.timers.keys()];
  h.input(200.6);
  h.input(300);
  assert.deepEqual([...h.timers.keys()], first, 'continual movement cannot postpone the first sample');
  assert.deepEqual(h.seen, [['A', 100], ['A', 201], ['A', 300]]);
  assert.deepEqual(h.sent, []);
  h.tick();
  await settle();
  assert.equal(h.seek.applying(), false);
  assert.equal(h.seek.token(), 'A');
  assert.equal(h.seek.positionMs(), 300);
  h.input(400);
  h.tick();
  await settle();
  h.input(500);
  h.input(400);
  h.tick();
  await settle();
  assert.deepEqual(h.sent, [['A', 300], ['A', 400]]);
  h.input(400, true);
  assert.equal(h.seek.token(), '');
  assert.equal(h.timers.size, 0);
  assert.deepEqual(h.requested, h.sent, 'unchanged release does not dispatch twice');
});

test('a key, tap or rapid release flushes immediately and ignores the stale preview timer', async () => {
  const h = seekHarness();
  for (const value of [Infinity, NaN, -1, Number.MAX_SAFE_INTEGER + 1]) h.input(value);
  h.input(200, true, '');
  h.input(300, true, 'B');
  assert.equal(h.seen.length, 0);
  h.input(800);
  const old = [...h.timers.values()][0];
  h.input(1200, true);
  assert.deepEqual(h.sent, [['A', 1200]]);
  assert.equal(h.seek.applying(), true);
  old();
  await settle();
  assert.equal(h.timers.size, 0);
  h.input(0, true);
  await settle();
  assert.deepEqual(h.requested, [['A', 1200], ['A', 0]]);
});

test('release supersedes an outstanding policy and collapses intervening motion to the endpoint', async () => {
  const gate = deferred(), h = seekHarness({ policy: value => value === 100 ? gate.promise : undefined });
  h.input(100); h.tick();
  for (let value = 101; value < 600; value++) h.input(value);
  h.input(600, true);
  assert.equal(h.seek.positionMs(), 600);
  assert.deepEqual(h.requested, [['A', 100]]);
  assert.deepEqual(h.sent, []);
  gate.resolve();
  await settle();
  assert.deepEqual(h.requested, [['A', 100], ['A', 600]]);
  assert.deepEqual(h.sent, [['A', 600]]);
  assert.equal(h.maximum, 1);
  assert.equal(h.seek.token(), '');
});

test('a slow policy still advances during a drag and an admitted transport finishes before the final command', async () => {
  const policy = deferred(), player = deferred();
  const h = seekHarness({ policy: () => policy.promise, player: () => player.promise });
  h.input(100); h.tick();
  h.input(200);
  policy.resolve(); await settle();
  assert.deepEqual(h.sent, [['A', 100]]);
  assert.equal(h.seek.positionMs(), 200);
  h.input(300); h.input(400, true);
  assert.equal(h.requested.length, 1);
  player.resolve(); await settle();
  assert.deepEqual(h.sent, [['A', 100], ['A', 400]]);
  assert.equal(h.maximum, 1);
});

test('cancellation isolates successive gestures even with the same playback token', async () => {
  const gate = deferred(), h = seekHarness({ policy: () => gate.promise });
  h.input(100);
  const old = [...h.timers.values()][0];
  h.seek.cancel('A');
  h.input(200); old();
  assert.equal(h.requested.length, 0);
  h.tick();
  h.seek.cancel('A');
  h.input(300, true);
  gate.resolve(); await settle();
  assert.deepEqual(h.sent, [['A', 300]]);
  assert.equal(h.maximum, 1);
});

test('background, removal and replacement invalidate pending timers and delayed policy completions', async () => {
  for (const changed of ['', 'B']) {
    const gate = deferred(), h = seekHarness({ policy: () => gate.promise });
    h.input(100); h.select(changed); h.tick();
    assert.equal(h.requested.length, 0);
    h.select('A'); h.input(200); h.tick(); h.input(300, true);
    h.select(changed);
    assert.equal(h.seek.token(), '');
    if (changed) {
      h.input(400);
      h.input(500, true, 'A');
      h.seek.cancel('A');
      assert.equal(h.seek.positionMs(), 400);
      h.input(400, true);
    }
    gate.resolve(); await settle();
    assert.deepEqual(h.sent, changed ? [['B', 400]] : []);
    assert.equal(h.seek.token(), '');
    assert.equal(h.timers.size, 0);
  }
});

test('a failed sample releases the preview and never replays queued work', async () => {
  const gate = deferred(), h = seekHarness({ policy: () => gate.promise });
  h.input(100); h.tick(); h.input(200, true);
  gate.reject(new Error('read failed')); await settle();
  assert.deepEqual(h.requested, [['A', 100]]);
  assert.deepEqual(h.sent, []);
  assert.equal(h.seek.token(), '');
  assert.equal(h.seek.applying(), false);
});

// Exercise the actual workbench, checked policy request, player queue and
// platform adapter. The native receiver and AVPlayer are controlled seams.
async function playingWorkbench() {
  const entered = deferred(), policy = deferred(), positions = [];
  const f = fixture({ initial: [ready('A'), ready('B')], async send(wire, receiver) {
    const c = JSON.parse(wire).music;
    if (c.action === 'policy' && c.music_action === 'seek') {
      positions.push(c.value);
      if (positions.length === 1) { entered.resolve(); await policy.promise; }
    }
    return receiver(wire);
  } });
  await f.controller.load();
  await f.controller.action('select', 'A');
  await settle();
  const token = f.controller.view().playback.token;
  assert.ok(token);
  assert.equal(f.controller.view().playback.phase, 'playing');
  return { ...f, token, entered, policy, positions,
    commands: () => f.players.flatMap(player => player.calls.filter(call => call[0] === 'seek')) };
}

test('workbench keeps the drag operable through a policy read, sends only the latest release and preserves the selection', async () => {
  const h = await playingWorkbench(), c = h.controller;
  const start = h.wires.length;
  try {
    c.seek(h.token, 1000, false);
    assert.equal(c.view().seekToken, h.token);
    assert.equal(c.view().seekPositionMs, 1000);
    assert.equal(c.view().playback.positionMs, 0);
    await h.entered.promise;
    h.players[0].listeners.timeUpdate(175);
    assert.equal(c.view().playback.positionMs, 175);
    assert.equal(c.view().seekToken, h.token);
    assert.equal(c.view().seekPositionMs, 1000);
    c.seek(h.token, 2500, false);
    c.seek(h.token, 4400, true);
    assert.equal(c.view().seekPositionMs, 4400);
    assert.deepEqual(h.positions, ['1000']);
    assert.deepEqual(h.commands(), []);
    h.policy.resolve(); await settle();
    assert.deepEqual(h.positions, ['1000', '4400']);
    assert.deepEqual(h.commands(), [['seek', 4400]]);
    assert.equal(c.view().seekToken, '');
    assert.equal(c.view().playback.positionMs, 4400);
    assert.equal(c.view().library.selected_track_id, 'A');
    assert.deepEqual(h.wires.slice(start).map(w => JSON.parse(w).music.action), ['policy', 'policy']);
    assert.equal(c.view().error, '');
  } finally { h.policy.resolve(); await c.dispose(); }
});

test('workbench cancellation rejects a delayed policy and callbacks from a replaced track', async () => {
  const h = await playingWorkbench(), c = h.controller;
  try {
    c.seek(h.token, 1900, false);
    await h.entered.promise;
    c.cancelSeek(h.token);
    assert.equal(c.view().seekToken, '');
    h.policy.resolve(); await settle();
    assert.deepEqual(h.commands(), []);
    await c.action('select', 'B'); await settle();
    const next = c.view().playback.token;
    assert.ok(next && next !== h.token);
    c.seek(h.token, 2600, true);
    c.seek(next, 3100, false);
    c.cancelSeek(h.token);
    assert.equal(c.view().seekToken, next);
    c.seek(next, 4200, true);
    await settle();
    assert.deepEqual(h.positions, ['1900', '4200']);
    assert.deepEqual(h.commands(), [['seek', 4200]]);
    assert.equal(c.view().playback.trackId, 'B');
  } finally { h.policy.resolve(); await c.dispose(); }
});

test('background during a seek policy does not pass either the old sample or queued release to AVPlayer', async () => {
  const h = await playingWorkbench(), c = h.controller;
  try {
    c.seek(h.token, 800, false);
    await h.entered.promise;
    c.seek(h.token, 3500, true);
    h.setForeground(false);
    await c.background();
    h.policy.resolve(); await settle();
    assert.equal(c.view().seekToken, '');
    assert.deepEqual(h.commands(), []);
    assert.deepEqual(h.positions, ['800']);
    assert.equal(c.view().playback.background, true);
  } finally { h.policy.resolve(); await c.dispose(); }
});
