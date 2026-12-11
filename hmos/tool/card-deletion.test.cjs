'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const { test } = require('node:test');
const { runInNewContext } = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = resolve(__dirname, '../entry/src/main/ets/model/CardDeletion.ets');
const output = ts.transpileModule(readFileSync(source, 'utf8'), {
  fileName: source + '.ts', compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
}).outputText;
const model = {};
runInNewContext(output, { exports: model }, { filename: source });

const command = { action: 'delete', id: 'card-a', source: 'original', operation: 'delete-once', now_ms: '123000' };
const deleted = { id: command.id, title: 'Deleted example', source: 'deleted-revision',
  revision: '3', deleted: true, deleted_at: command.now_ms };
const committed = { ok: true, effect: 'committed', receipt_revision: '3', cards: [deleted] };

test('only the exact committed deletion supplies the revision to restore', () => {
  const candidate = model.confirmedCardDeletion(command, committed);
  assert.deepEqual({ ...candidate }, { id: command.id, source: deleted.source, title: deleted.title, deletedAt: command.now_ms });
  assert.notEqual(candidate, deleted);
  assert.equal(model.confirmedCardDeletion({ ...command, action: 'restore' }, committed), undefined);
  assert.equal(model.confirmedCardDeletion(command, { ...committed, effect: 'unknown' }), undefined);
  assert.equal(model.confirmedCardDeletion(command, { ...committed, ok: false }), undefined);
  assert.equal(model.confirmedCardDeletion(command, { ...committed, receipt_revision: '' }), undefined);
});

test('a newer revision, duplicate card, mismatched delete time or already restored card cannot renew undo', () => {
  for (const cards of [
    [{ ...deleted, id: 'unrelated' }],
    [deleted, deleted],
    [{ ...deleted, source: command.source }],
    [{ ...deleted, revision: '4' }],
    [{ ...deleted, deleted_at: '124000' }],
    [{ ...deleted, deleted: false }],
  ]) {
    assert.equal(model.confirmedCardDeletion(command, { ...committed, cards }), undefined);
  }
});

test('remaining undo time uses the original timestamp including on reply reconciliation', () => {
  for (const [now, expected] of [[122999, 0], [123000, 8000], [128000, 3000], [130999, 1], [131000, 0], [139000, 0]]) {
    const replay = model.confirmedCardDeletion(command, committed);
    assert.equal(model.deletionUndoRemaining(replay.deletedAt, now), expected);
  }
  for (const time of ['', '-1', '0123000', '123000.1', '9007199254740992']) {
    assert.equal(model.deletionUndoRemaining(time, 131000), 0);
  }
});

test('the workbench shows undo after the same ambiguous delete is confirmed', async t => {
  const { harness } = require('./index-business-test-harness.cjs');
  const h = harness({ mode: 'edit' });
  t.after(() => h.dispose());
  const page = h.page, original = page.cards[0];
  page.editorOpen = false;
  page.detailId = '';
  const wire = JSON.stringify({ ...command, id: original.id, source: original.source, now_ms: String(Date.now()) });
  const receipt = { ...committed, receipt_revision: '8', cards: [
    { ...original, source: deleted.source, revision: '8', deleted: true, deleted_at: JSON.parse(wire).now_ms },
  ] };
  page.pending = wire;
  h.setIntercept(() => ({ ok: false, effect: 'unknown', error: 'reply interrupted', cards: [] }));
  await page.retry();
  assert.equal(page.pending, wire);
  assert.equal(page.deleteNotice, null);
  h.setIntercept(observed => {
    assert.equal(observed, wire);
    return receipt;
  });
  await page.retry();
  assert.equal(page.pending, '');
  assert.equal(page.deleteNotice?.source, deleted.source);
  assert.equal(page.deleteNotice?.deletedAt, JSON.parse(wire).now_ms);
});

test('an unrelated confirmed card change keeps the original delete undo available', async t => {
  const { harness } = require('./index-business-test-harness.cjs');
  const h = harness({ mode: 'edit' });
  t.after(() => h.dispose());
  const page = h.page;
  const other = page.cards[0];
  const now = String(Date.now());
  const earlierDeletion = { id: 'earlier-card', source: 'earlier-revision', title: 'Earlier card', deletedAt: now };
  page.editorOpen = false;
  page.showDeleteNotice(earlierDeletion);
  h.setIntercept((_, pending) => {
    assert.equal(pending.id, other.id);
    return { ok: true, effect: 'committed', receipt_revision: '8',
      cards: [{ ...other, favorite: true, revision: '8', source: 'favorite-revision' }] };
  });
  await page.submit({ action: 'favorite', id: other.id, source: other.source, operation: 'mark-favorite', now_ms: now, flag: true });
  assert.equal(page.cards[0].favorite, true);
  assert.equal(page.pending, '');
  assert.equal(page.message, '');
  assert.equal(page.deleteNotice, earlierDeletion);
});
