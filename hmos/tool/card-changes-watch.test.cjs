'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = path.resolve(__dirname, '../entry/src/main/ets/model/CardChangesWatch.ets');
const script = ts.transpileModule(fs.readFileSync(source, 'utf8'), {
  fileName: source + '.ts',
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
}).outputText;
const bookmark = '01' + 'ab'.repeat(32) + '0100000000000000' + 'cd'.repeat(32);
const library = 'library-abc123';

function fixture() {
  const exports = {};
  const calls = [];
  const timers = new Map();
  let elapsed = 0;
  let timerId = 0;
  const workbench = {
    sendRaw: (wire, scope, admit) => new Promise(resolve => {
      calls.push({ command: JSON.parse(wire), scope, admit, resolve });
    }),
  };
  vm.runInNewContext(script, {
    exports,
    require: name => {
      if (name === './Workbench') return { workbench };
      if (name === '@kit.ArkTS') return { util: {
        generateRandomUUID: () => '00000000-0000-4000-8000-000000000001',
        TextEncoder: class { encodeInto(text) { return Buffer.from(text, 'utf8'); } },
      } };
      if (name === '@kit.BasicServicesKit') {
        return { systemDateTime: { TimeType: { STARTUP: 0 }, getUptime: () => elapsed } };
      }
      throw new Error(name);
    },
    setTimeout: (callback, delay) => { timers.set(++timerId, { callback, at: elapsed + delay }); return timerId; },
    clearTimeout: id => timers.delete(id),
  }, { filename: source });
  const watch = new exports.CardChangesWatch(library, true);
  let view;
  const unsubscribe = watch.subscribe(value => { view = value; });
  return {
    watch, calls, unsubscribe, view: () => view, review: exports.reviewCards,
    advance(ms) {
      elapsed += ms;
      for (const [id, timer] of timers) {
        if (timer.at <= elapsed) { timers.delete(id); timer.callback(); }
      }
    },
  };
}

function selection(cards = ['card-a'], cursor) {
  return { id: 'test.changes', digest: 'e'.repeat(64), revision: '17', reviewedChanges: { cards, bookmark: cursor } };
}

async function respond(call, updates = {}) {
  const { id, digest, revision } = call.command.plugin;
  const reply = { ok: true, plugin: { id, digest, revision, bookmarkState: 'notSupplied', latest: null, pending: true, ...updates } };
  call.resolve(JSON.stringify(reply));
  await new Promise(resolve => setImmediate(resolve));
}

test('review parses unique card IDs and validates the original cursor format', () => {
  const f = fixture();
  const review = f.review('  card-a\r\n卡片-b\n\n', bookmark.toUpperCase());
  assert.deepEqual(Array.from(review.cards), ['card-a', '卡片-b']);
  assert.equal(review.bookmark, bookmark);
  for (const cards of ['', 'card-a\ncard-a', 'card/b', '测'.repeat(86), Array.from({ length: 33 }, (_, i) => i).join('\n')]) {
    assert.throws(() => f.review(cards, ''), /ChangesCardsInvalid/);
  }
  assert.throws(() => f.review('card-a', '01' + '0'.repeat(144)), /ChangesBookmarkInvalid/);
});

test('closing the plugin panel leaves the scope immutable and checks the original bookmark', async () => {
  const f = fixture();
  const review = selection(['card-a'], bookmark);
  assert.equal(f.watch.start(review), true);
  assert.equal(f.watch.start(selection(['other'])), false);
  assert.equal(f.calls[0].scope, library);
  assert.equal(f.calls[0].command.action, 'plugin_changes_checkpoint');
  assert.equal(f.calls[0].admit(), true);
  review.reviewedChanges.cards.push('other');
  f.unsubscribe();
  await respond(f.calls[0], { bookmarkState: 'current', latest: bookmark, pending: false });
  f.advance(3000);
  assert.deepEqual(f.calls[1].command.plugin.reviewedChanges, { cards: ['card-a'], bookmark });
  await respond(f.calls[1], { bookmarkState: 'current', latest: bookmark });
  let reopened;
  f.watch.subscribe(view => { reopened = view; });
  assert.equal(reopened.pending, true);
  assert.equal(reopened.latest, bookmark);
  assert.equal(reopened.cardIds, 'card-a');
});

test('stop invalidates a queued poll and a late result cannot update a replacement watch', async () => {
  const f = fixture();
  f.watch.start(selection());
  f.watch.stop();
  assert.equal(f.calls[0].admit(), false);
  assert.equal(f.watch.start(selection(['card-b'])), true);
  await respond(f.calls[0]);
  assert.equal(f.view().pending, undefined);
  assert.equal(f.view().cardIds, 'card-b');
  f.advance(3000);
  assert.deepEqual(f.calls[1].command.plugin.reviewedChanges.cards, ['card-b']);
  await respond(f.calls[1], { revision: '18' });
  assert.equal(f.view().phase, 'failed');
  f.advance(3000);
  assert.equal(f.calls.length, 2);
});

test('a backgrounded watch expires using the original deadline without issuing another read', async () => {
  const f = fixture();
  f.watch.start(selection());
  f.watch.setForeground(false);
  assert.equal(f.calls[0].admit(), false);
  await respond(f.calls[0]);
  f.advance(60 * 60 * 1000);
  f.watch.setForeground(true);
  assert.equal(f.view().phase, 'expired');
  assert.equal(f.calls.length, 1);
  f.watch.dispose();
  assert.equal(f.watch.start(selection()), false);
});

test('a reviewed page submits once and exposes the authoritative count and cursor', async () => {
  const f = fixture();
  let view;
  f.watch.pages.subscribe(value => { view = value; });
  const original = selection();
  const run = f.watch.pages.run(original, 1, () => true);
  assert.equal(view.phase, 'running');
  assert.equal(f.calls[0].admit(), true);
  original.reviewedChanges.cards.push('foreign');
  await f.watch.pages.run(original, 1, () => true);
  assert.equal(f.calls.length, 1);
  const { command, resolve } = f.calls[0];
  assert.equal(command.action, 'plugin_changes_run_page');
  assert.deepEqual(command.plugin.reviewedChanges.cards, ['card-a']);
  assert.equal(command.plugin.changesPage.pageSize, 1);
  const { id, digest, revision, changesPage } = command.plugin;
  resolve(JSON.stringify({ ok: true, effect: 'committed', plugin: {
    id, digest, revision, submission: changesPage.submission, offered: 1, acknowledged: 1, latest: bookmark,
    pending: true, complete: true, guest: { type: 'morrow.changes.metadata.count.v1', output: 'AQAAAAAAAAA=' },
  } }));
  await run;
  assert.equal(view.phase, 'received');
  assert.equal(view.receipt.latest, bookmark);
  assert.equal(view.receipt.acknowledged, 1);
});

test('an ambiguous run requires an explicit read of the original scope before another page', async () => {
  const f = fixture();
  let view;
  const hide = f.watch.pages.subscribe(value => { view = value; });
  const original = selection(['card-b']);
  const run = f.watch.pages.run(original, 1, () => true);
  assert.equal(f.calls[0].admit(), true);
  hide();
  f.calls[0].resolve('invalid response after admission');
  await run;
  f.watch.pages.subscribe(value => { view = value; });
  assert.equal(view.phase, 'unknown');
  await f.watch.pages.run(original, 1, () => true);
  assert.equal(f.calls.length, 1);
  const check = f.watch.pages.check(selection(['different-input']), () => true);
  assert.equal(f.calls[1].command.action, 'plugin_changes_checkpoint');
  assert.deepEqual(f.calls[1].command.plugin.reviewedChanges.cards, ['card-b']);
  await respond(f.calls[1], { latest: bookmark });
  await check;
  assert.equal(view.phase, 'verified');
  assert.equal(view.checkpoint.latest, bookmark);
});
