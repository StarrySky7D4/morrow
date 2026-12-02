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
  assert.equal(f.model.cardRenameResult(f.intent.card, '2').receipt.operation, f.intent.operation);
  assert.equal(f.model.cardRenameResult(f.intent.card, '1'), undefined);
  assert.equal(f.model.cardRenameResult('another-card', '2'), undefined);
  assert.equal(f.model.pendingCardTask(f.intent.card), undefined);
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
