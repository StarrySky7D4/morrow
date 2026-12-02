'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = path.resolve(__dirname, '../entry/src/main/ets/model/PluginCardWorkbench.ets');
const script = ts.transpileModule(fs.readFileSync(source, 'utf8'), {
  fileName: source + '.ts',
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
}).outputText;

function fixture() {
  const calls = [];
  const replies = [];
  const exports = {};
  const workbench = { sendRaw: async wire => {
    calls.push(wire);
    assert.ok(replies.length, 'an unrequested call was sent');
    const reply = replies.shift();
    if (reply instanceof Error) throw reply;
    return JSON.stringify(reply);
  } };
  vm.runInNewContext(script, { exports, require: name => {
    if (name === '@kit.ArkTS') return { util: { generateRandomUUID: () => 'rename-request' } };
    if (name === './Workbench') return { workbench };
    throw new Error(name);
  } }, { filename: source });
  const intent = exports.createCardTask({ id: 'test.sdk', digest: 'a'.repeat(64) }, '4',
    { card: 'card-a', revision: '1', operation: '', title: 'New title' }, 'rename');
  const receipt = { card: intent.card, operation: intent.operation, revision: '2', event: 'event-a' };
  const success = { ok: true, effect: 'committed', plugin: {
    card: intent.card, operation: intent.operation, kind: intent.kind, result: { receipt, guestConfirmed: true },
  } };
  return { model: exports, calls, replies, intent, receipt, success };
}

test('a confirmed rename remains visible when refreshed card details mount with the saved revision', async () => {
  const f = fixture();
  f.replies.push(f.success);
  await f.model.runCardTask(f.intent);
  assert.equal(f.model.cardSavedResult(f.intent.card, '2').receipt.operation, f.intent.operation);
  assert.equal(f.model.cardSavedResult(f.intent.card, '1'), undefined);
  assert.equal(f.model.cardSavedResult('another-card', '2'), undefined);
  assert.equal(f.model.pendingCardTask(f.intent.card), undefined);
});

test('preview is read-only and commit binds the reviewed result without returning body text to Rust', async () => {
  const f = fixture();
  const plugin = { id: 'caller', digest: 'b'.repeat(64), editHandlers: ['bytes.wrap'] };
  const preview = { ok: true, plugin: { card: 'card-a', revision: '1', operation: f.intent.operation,
    handler: 'bytes.wrap', proof: 'c'.repeat(64), before: 'original body', after: 'plugin result' } };
  f.replies.push(preview);
  const edit = await f.model.previewCardEdit(plugin, '4', 'card-a', '1', 'Title', 'bytes.wrap');
  assert.equal(edit.before, 'original body');
  assert.equal(edit.after, 'plugin result');
  assert.equal(f.model.pendingCardTask('card-a'), undefined);
  assert.equal(f.calls.length, 1);
  assert.equal(JSON.parse(f.calls[0]).action, 'plugin_card_edit_preview');
  assert.equal(JSON.parse(edit.task.wire).plugin.editProof, preview.plugin.proof);
  assert.doesNotMatch(edit.task.wire, /original body|plugin result/);

  f.replies.push(new Error('lost commit reply'));
  await assert.rejects(f.model.runCardTask(edit.task), /lost commit reply/);
  assert.equal(f.model.pendingCardTask('card-a').wire, edit.task.wire);
  await assert.rejects(f.model.previewCardEdit(plugin, '4', 'card-a', '1', 'Title', 'bytes.wrap'), /CheckReceipt/);
  f.replies.push({ ok: true, plugin: { card: 'card-a', operation: f.intent.operation,
    lookup: { status: 'committed', receipt: f.receipt } } });
  assert.equal((await f.model.checkCardTask(edit.task)).status, 'committed');
  assert.equal(f.model.cardSavedResult('card-a', '2').editSaved, true);
  assert.equal(f.model.pendingCardTask('card-a'), undefined);
  assert.deepEqual(f.calls.map(call => JSON.parse(call).action),
    ['plugin_card_edit_preview', 'plugin_card_edit_commit', 'plugin_card_status']);
});

test('cancel discards the reviewed identity and a mismatched preview never produces a commit request', async () => {
  const f = fixture();
  const plugin = { id: 'caller', digest: 'b'.repeat(64), editHandlers: ['bytes.wrap'] };
  const preview = { ok: true, plugin: { card: 'card-a', revision: '1', operation: f.intent.operation,
    handler: 'bytes.wrap', proof: 'c'.repeat(64), before: 'original body', after: '' } };
  f.replies.push({ ...preview, plugin: { ...preview.plugin, revision: '2' } });
  await assert.rejects(f.model.previewCardEdit(plugin, '4', 'card-a', '1', 'Title', 'bytes.wrap'), /ReplyInvalid/);
  f.replies.push(preview, { ok: true });
  const edit = await f.model.previewCardEdit(plugin, '4', 'card-a', '1', 'Title', 'bytes.wrap');
  assert.equal(edit.after, '');
  await f.model.cancelCardEdit(edit);
  assert.equal(f.model.pendingCardTask('card-a'), undefined);
  const cancel = JSON.parse(f.calls[2]);
  assert.equal(cancel.action, 'plugin_card_edit_cancel');
  assert.equal(cancel.plugin.cardTask.operation, f.intent.operation);
  assert.equal(cancel.plugin.editProof, preview.plugin.proof);
});

test('a lost rename reply retains the original request through an explicit receipt check and retry', async () => {
  const f = fixture();
  f.replies.push(new Error('lost reply'));
  await assert.rejects(f.model.runCardTask(f.intent), /lost reply/);
  assert.equal(f.model.pendingCardTask(f.intent.card).wire, f.intent.wire);
  f.replies.push({ ok: true, plugin: {
    card: f.intent.card, operation: f.intent.operation, lookup: { status: 'absent' },
  } });
  assert.equal((await f.model.checkCardTask(f.intent)).status, 'absent');
  assert.equal(f.calls.length, 2);
  assert.equal(JSON.parse(f.calls[1]).action, 'plugin_card_status');
  f.replies.push(f.success);
  assert.equal((await f.model.runCardTask(f.intent)).receipt.operation, f.intent.operation);
  assert.equal(f.calls[0], f.calls[2]);
  assert.equal(f.model.pendingCardTask(f.intent.card), undefined);
});
