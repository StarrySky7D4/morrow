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
  const stops = [];
  let acceptStop = true;
  const timers = new Map();
  let elapsed = 0;
  let timerId = 0;
  const workbench = {
    sendRaw: (wire, scope, admit) => new Promise((resolve, reject) => {
      calls.push({ command: JSON.parse(wire), scope, admit, resolve, reject });
    }),
    sendChangesPage: (wire, scope, submission, admit, started) => new Promise((resolve, reject) => {
      calls.push({ command: JSON.parse(wire), scope, submission, admit: (returnedPromise = true) => {
        if (!admit()) return false;
        if (returnedPromise) started();
        return true;
      }, resolve, reject });
    }),
    stopChangesPage: (scope, submission) => {
      stops.push({ scope, submission });
      return acceptStop;
    },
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
    watch, calls, stops, unsubscribe, view: () => view, review: exports.reviewCards,
    rejectStop() { acceptStop = false; },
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
  assert.equal(f.view().revision, '17');
  assert.equal(f.watch.start(selection(['other'])), false);
  assert.equal(f.calls[0].scope, library);
  assert.equal(f.calls[0].command.action, 'plugin_changes_checkpoint');
  assert.equal(f.calls[0].admit(), true);
  review.reviewedChanges.cards.push('other');
  review.revision = '18';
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
  assert.equal(reopened.revision, '17');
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
  assert.equal(f.view().revision, '17');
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
  assert.equal(f.view().revision, '17');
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
    pending: true, complete: true, stopped: false, guest: { type: 'morrow.changes.metadata.count.v1', output: 'AQAAAAAAAAA=' },
  } }));
  await run;
  assert.equal(view.phase, 'received');
  f.watch.pages.clearCheckpoint(id, digest);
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
  f.watch.pages.clearCheckpoint(original.id, original.digest);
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

test('editing clears only the same plugin version’s verified resume position', async () => {
  const f = fixture();
  const pages = f.watch.pages;
  let view;
  pages.subscribe(value => { view = value; });
  const original = selection();
  const check = pages.check(original, () => true);
  assert.equal(f.calls[0].admit(), true);
  await respond(f.calls[0], { latest: bookmark });
  await check;
  const verified = view;
  assert.equal(verified.phase, 'verified');
  pages.clearCheckpoint('other', original.digest);
  pages.clearCheckpoint(original.id, 'f'.repeat(64));
  assert.equal(view, verified);
  pages.clearCheckpoint(original.id, original.digest);
  assert.equal(view.phase, 'idle');
  assert.equal(view.checkpoint, undefined);
  assert.equal(view.selection, undefined);
  assert.equal(f.calls.length, 1);
});

test('another plugin or replacement digest cannot overwrite an unresolved page', async () => {
  const f = fixture();
  const pages = f.watch.pages;
  let view;
  pages.subscribe(value => { view = value; });
  const run = pages.run(selection(['original'], bookmark), 2, () => true);
  assert.equal(f.calls[0].admit(), true);
  f.calls[0].reject(new Error('lost page response'));
  await run;
  const unresolved = view;
  assert.equal(unresolved.phase, 'unknown');

  for (const foreign of [{ ...selection(), id: 'other' }, { ...selection(), digest: 'f'.repeat(64) }]) {
    await pages.run(foreign, 2, () => true);
    await pages.startWait(foreign, 2, 30000, () => true);
    await pages.check(foreign, () => true);
    assert.equal(f.calls.length, 1);
    assert.equal(view, unresolved);
  }
  const current = { ...selection(['changed']), revision: '18' };
  const failed = pages.check(current, () => true);
  assert.equal(f.calls[1].command.plugin.revision, '18');
  assert.deepEqual(f.calls[1].command.plugin.reviewedChanges, { cards: ['original'], bookmark });
  await respond(f.calls[1], { revision: '17', bookmarkState: 'current', latest: bookmark });
  await failed;
  assert.equal(view.phase, 'unknown');
  assert.equal(view.selection, unresolved.selection);
  const retry = pages.check(current, () => true);
  await respond(f.calls[2], { bookmarkState: 'current', latest: bookmark });
  await retry;
  assert.equal(view.phase, 'verified');
  assert.equal(view.selection.revision, '18');
  assert.deepEqual(Array.from(view.selection.reviewedChanges.cards), ['original']);
});

function nativeNotStarted() {
  return Object.assign(new Error('queue failed'), { code: 'NATIVE_NOT_STARTED' });
}

test('a rejected native queue has no uncertain direct read before or after it returns a promise', async () => {
  for (const returnedPromise of [false, true]) {
    const f = fixture();
    let view;
    f.watch.pages.subscribe(value => { view = value; });
    const run = f.watch.pages.run(selection(), 2, () => true);
    assert.equal(f.calls[0].admit(returnedPromise), true);
    f.calls[0].reject(nativeNotStarted());
    await run;
    assert.equal(view.phase, 'rejected');
    assert.equal(view.receipt, undefined);
    assert.deepEqual(f.stops, []);
  }
});

test('stop before admission cancels the exact queued page without a native signal', async () => {
  const f = fixture();
  let view;
  f.watch.pages.subscribe(value => { view = value; });
  const run = f.watch.pages.run(selection(), 2, () => true);
  const call = f.calls[0];
  f.watch.pages.stop();
  assert.equal(view.phase, 'stopping');
  assert.equal(call.admit(), false);
  call.reject(new Error('WorkbenchRequestCancelled'));
  await run;
  assert.equal(view.phase, 'stopped');
  assert.equal(view.receipt, undefined);
  assert.deepEqual(f.stops, []);
});

test('an admitted stop bypasses queued commands and shows the partial durable receipt', async () => {
  const f = fixture();
  let view;
  f.watch.pages.subscribe(value => { view = value; });
  const run = f.watch.pages.run(selection(), 2, () => true);
  const call = f.calls[0];
  assert.equal(call.admit(), true);
  f.watch.pages.stop();
  f.watch.pages.stop();
  assert.deepEqual(f.stops, [{ scope: library, submission: call.command.plugin.changesPage.submission }]);
  assert.equal(view.phase, 'stopping');
  await f.watch.pages.run(selection(), 2, () => true);
  assert.equal(f.calls.length, 1);
  const { id, digest, revision } = call.command.plugin;
  call.resolve(JSON.stringify({ ok: true, effect: 'committed', plugin: {
    id, digest, revision, submission: call.submission, offered: 2, acknowledged: 1, latest: bookmark,
    pending: true, complete: false, stopped: true, guest: null,
  } }));
  await run;
  assert.equal(view.phase, 'stopped');
  assert.equal(view.receipt.acknowledged, 1);
  assert.equal(view.receipt.latest, bookmark);
  assert.equal(view.receipt.pending, true);
});

test('a late stop keeps the real result and an accepted stop with an unknown effect requires verification', async () => {
  for (const accepted of [false, true]) {
    const f = fixture();
    let view;
    f.watch.pages.subscribe(value => { view = value; });
    const run = f.watch.pages.run(selection(), 2, () => true);
    const call = f.calls[0];
    assert.equal(call.admit(), true);
    if (!accepted) f.rejectStop();
    f.watch.pages.stop();
    assert.equal(view.phase, accepted ? 'stopping' : 'running');
    const { id, digest, revision } = call.command.plugin;
    call.resolve(JSON.stringify(accepted ? { ok: false, effect: 'unknown', error: 'PluginChangesPageStopped' } : {
      ok: true, effect: 'not_committed', plugin: {
        id, digest, revision, submission: call.submission, offered: 0, acknowledged: 0, latest: null,
        pending: false, complete: true, stopped: false, guest: { type: 'count', output: 'AAAAAAAAAAA=' },
      },
    }));
    await run;
    assert.equal(view.phase, accepted ? 'unknown' : 'received');
  }
});

async function waitReply(call, phase) {
  const { changesPage, changesSubmission } = call.command.plugin;
  call.resolve(JSON.stringify({ ok: true, plugin: { submission: changesSubmission ?? changesPage.submission, phase } }));
  await new Promise(resolve => setImmediate(resolve));
}

test('a never-started claim keeps the original wait for manual status or cancellation', async () => {
  for (const returnedPromise of [false, true]) {
    const f = fixture();
    let view;
    f.watch.pages.subscribe(value => { view = value; });
    const start = f.watch.pages.startWait(selection(['original']), 1, 30000, () => true);
    const initial = f.calls[0];
    assert.equal(initial.admit(), true);
    await waitReply(initial, 'available');
    await start;
    const claim = f.calls[1];
    assert.equal(claim.admit(returnedPromise), true);
    claim.reject(nativeNotStarted());
    await new Promise(resolve => setImmediate(resolve));
    assert.equal(view.phase, 'waitUnknown');
    f.advance(1000);
    await f.watch.pages.run(selection(['other']), 2, () => true);
    assert.equal(f.calls.length, 2);

    const cancel = returnedPromise;
    f.watch.pages.checkWait(cancel);
    const recovery = f.calls[2];
    assert.equal(recovery.command.action, cancel ? 'plugin_changes_wait_cancel' : 'plugin_changes_wait_status');
    assert.equal(recovery.command.plugin.changesSubmission, initial.command.plugin.changesPage.submission);
    assert.equal(recovery.scope, library);
    assert.equal(recovery.admit(), true);
    await waitReply(recovery, cancel ? 'cancelled' : 'expired');
    assert.equal(view.phase, cancel ? 'cancelled' : 'expired');
    assert.equal(f.calls.length, 3);
  }
});

test('stopping an accepted claim that never ran cancels the outstanding wait', async () => {
  const f = fixture();
  let view;
  f.watch.pages.subscribe(value => { view = value; });
  const start = f.watch.pages.startWait(selection(), 1, 30000, () => true);
  assert.equal(f.calls[0].admit(), true);
  await waitReply(f.calls[0], 'available');
  await start;
  const claim = f.calls[1];
  assert.equal(claim.admit(), true);
  f.watch.pages.stop();
  assert.equal(view.phase, 'stopping');
  claim.reject(nativeNotStarted());
  await new Promise(resolve => setImmediate(resolve));
  const cancel = f.calls[2];
  assert.equal(cancel.command.action, 'plugin_changes_wait_cancel');
  assert.equal(cancel.command.plugin.changesSubmission, claim.submission);
  assert.equal(cancel.admit(), true);
  await waitReply(cancel, 'cancelled');
  assert.equal(view.phase, 'cancelled');
});

test('one approved wait can claim a page after the plugin panel closes', async () => {
  const f = fixture();
  let view;
  const close = f.watch.pages.subscribe(value => { view = value; });
  const original = selection(['original']);
  const start = f.watch.pages.startWait(original, 1, 30000, () => true);
  const initial = f.calls[0];
  assert.equal(initial.command.action, 'plugin_changes_wait_start');
  assert.equal(initial.command.plugin.changesWaitMs, 30000);
  assert.equal(initial.admit(), true);
  original.reviewedChanges.cards[0] = 'replacement';
  await waitReply(initial, 'waiting');
  await start;
  assert.deepEqual(initial.command.plugin.reviewedChanges.cards, ['original']);
  assert.equal(view.phase, 'waiting');
  close();
  f.advance(350);
  assert.equal(f.calls[1].command.action, 'plugin_changes_wait_status');
  assert.equal(f.calls[1].admit(), true);
  await waitReply(f.calls[1], 'available');
  const claim = f.calls[2];
  assert.equal(claim.command.action, 'plugin_changes_wait_claim');
  const { id, digest, revision, changesPage } = initial.command.plugin;
  assert.deepEqual(claim.command.plugin, { changesSubmission: changesPage.submission });
  assert.equal(claim.submission, changesPage.submission);
  assert.equal(claim.admit(), true);
  claim.resolve(JSON.stringify({ ok: true, effect: 'committed', plugin: {
    id, digest, revision, submission: changesPage.submission, offered: 1, acknowledged: 1, latest: bookmark,
    pending: false, complete: true, stopped: false, guest: { type: 'morrow.changes.metadata.count.v1', output: 'AQAAAAAAAAA=' },
  } }));
  await new Promise(resolve => setImmediate(resolve));
  f.watch.pages.subscribe(value => { view = value; });
  assert.equal(view.phase, 'received');
  assert.equal(view.receipt.latest, bookmark);
  f.advance(30000);
  assert.equal(f.calls.length, 3);
});

test('cancel rejects a queued claim before native admission even when the page is available', async () => {
  const f = fixture();
  let view;
  f.watch.pages.subscribe(value => { view = value; });
  const start = f.watch.pages.startWait(selection(), 1, 30000, () => true);
  assert.equal(f.calls[0].admit(), true);
  await waitReply(f.calls[0], 'available');
  await start;
  const claim = f.calls[1];
  assert.equal(claim.command.action, 'plugin_changes_wait_claim');
  f.watch.pages.checkWait(true);
  const cancel = f.calls[2];
  assert.equal(cancel.command.action, 'plugin_changes_wait_cancel');
  assert.equal(claim.admit(), false);
  claim.reject(new Error('WorkbenchRequestCancelled'));
  assert.equal(cancel.admit(), true);
  await waitReply(cancel, 'cancelled');
  assert.equal(view.phase, 'cancelled');
  f.advance(30000);
  assert.equal(f.calls.length, 3);
});

test('a lost wait reply needs an explicit status check and never resubmits the approval', async () => {
  const f = fixture();
  let view;
  f.watch.pages.subscribe(value => { view = value; });
  const start = f.watch.pages.startWait(selection(), 1, 30000, () => true);
  assert.equal(f.calls[0].admit(), true);
  f.calls[0].reject(new Error('lost start reply'));
  await start;
  assert.equal(view.phase, 'waitUnknown');
  f.advance(350);
  assert.equal(f.calls.length, 1);
  f.watch.pages.checkWait();
  assert.equal(f.calls[1].command.action, 'plugin_changes_wait_status');
  assert.equal(f.calls[1].admit(), true);
  await waitReply(f.calls[1], 'unconfirmed');
  assert.equal(view.phase, 'unconfirmed');
  f.advance(350);
  assert.equal(f.calls.length, 2);
});

test('a foreground resume checks the same wait and reports the original deadline expiry', async () => {
  const f = fixture();
  let view;
  f.watch.pages.subscribe(value => { view = value; });
  const start = f.watch.pages.startWait(selection(), 1, 30000, () => true);
  assert.equal(f.calls[0].admit(), true);
  await waitReply(f.calls[0], 'waiting');
  await start;
  f.watch.setForeground(false);
  f.advance(31000);
  assert.equal(f.calls.length, 1);
  f.watch.setForeground(true);
  assert.equal(f.calls[1].command.action, 'plugin_changes_wait_status');
  assert.equal(f.calls[1].admit(), true);
  await waitReply(f.calls[1], 'expired');
  assert.equal(view.phase, 'expired');
  assert.equal(f.calls.length, 2);
});
