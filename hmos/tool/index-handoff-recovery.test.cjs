'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function compile(input, fileName) {
  const output = ts.transpileModule(input, {
    fileName, reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
  });
  assert.deepEqual(output.diagnostics.filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
  return output.outputText;
}

const root = path.resolve(__dirname, '../entry/src/main/ets/model');
function load(name, modules = {}) {
  const file = path.join(root, name + '.ets');
  const context = { exports: {}, require: id => modules[id] };
  vm.runInNewContext(compile(fs.readFileSync(file, 'utf8'), file), context);
  return context.exports;
}

const draft = load('EditorDraft');
const intent = load('EditorBusinessSession', {
  './EditorDraft': draft,
  '@kit.ArkTS': { util: { TextEncoder: class { encodeInto(value) { return Buffer.from(value, 'utf8'); } } } },
});
const recovery = load('DraftHandoffRecovery', { './EditorDraft': draft, './EditorBusinessSession': intent });
const methods = ['draftActionsAvailable', 'handoffRecoveryCurrent', 'readHandoffRecoveryPage', 'readHandoffRecoveryDetail',
  'refreshHandoffRecovery', 'selectHandoffRecovery', 'canActOnHandoff', 'actOnHandoffRecovery'];
const source = compile('export class RecoveryPage {\n' + methods.map(name => member(name)).join('\n') + '\n}', 'RecoveryPage.ts');
const row = { card_id: 'card-handoff', title: 'Original notes', status: 'pending', proof: {
  intent_id: 'morrow-host-editor-intent-' + 'a'.repeat(64), prepare_operation: 'prepare',
  generation: '1', prepared_record_sha256: 'a'.repeat(64), request_sha256: 'b'.repeat(64),
} };
function detail(status = 'pending', observed = 'a'.repeat(64)) {
  const values = new draft.Values();
  values.title.text = row.title;
  values.description.text = 'Original 🧪\r\n\r\nFull draft';
  return {
    row: { ...row, status }, observed, parent_draft_id: 'parent', child_draft_id: 'child',
    child_active: status === 'child_committed', can_cancel: status === 'pending', values, asset_names: [],
  };
}
const pageReply = selected => ({ ok: true, effect: 'not_committed', handoff_recovery: {
  page: { rows: [selected], next_after: '' }, detail: null,
} });
const detailReply = (selected, effect = 'not_committed') => ({ ok: true, effect, handoff_recovery: {
  page: null, detail: selected,
} });

function harness(respond) {
  const commands = [];
  const context = { exports: {}, ...recovery, sameEditorIntentProof: intent.sameEditorIntentProof,
    workbench: { async send(raw) { const command = JSON.parse(raw); commands.push(command); return respond(command.handoff_recovery); } },
  };
  vm.runInNewContext(source, context);
  const view = Object.assign(new context.exports.RecoveryPage(), {
    pageAlive: true, foreground: true, draftsOpen: true, handoffRecoveryOpen: true, handoffRecoveryAfter: '',
    businessPending: () => false, editorIdleForRead: () => true, async loadDrafts() {}, async loadBusinessIntents() {},
  });
  return { view, commands };
}

test('reading the recovery list and original values never dispatches a handoff action', async () => {
  const selected = detail();
  const { view, commands } = harness(command => command.step === 'list' ? pageReply(row) : detailReply(selected));
  await view.refreshHandoffRecovery('');
  await view.selectHandoffRecovery(row);
  assert.equal(view.handoffRecoveryDetail.values.description.text, selected.values.description.text);
  assert.deepEqual(commands.map(command => command.handoff_recovery.step), ['list', 'read']);
  assert.ok(commands.every(command => command.handoff_recovery.observed === ''));
});

test('the save receipt reads and refreshes only its own handoff', async () => {
  const saved = detail('child_committed');
  const unrelated = { ...saved, row: { ...saved.row, card_id: 'different-card' } };
  const { view, commands } = harness(command => {
    assert.equal(command.step, 'read');
    assert.deepEqual(command.proof, row.proof);
    return detailReply(commands.length === 1 ? unrelated : saved);
  });
  view.saveRecoveryOpen = true;
  view.saveRecoveryDetail = { row: { ...row, status: 'handoff' } };
  await view.refreshHandoffRecovery('');
  assert.equal(view.handoffRecoveryDetail, undefined);
  assert.equal(view.handoffRecoveryReadRequired, true);
  await view.refreshHandoffRecovery('', true);
  assert.equal(view.handoffRecoveryReadRequired, false);
  assert.equal(view.handoffRecoveryDetail.row.card_id, row.card_id);
  assert.deepEqual(commands.map(command => command.handoff_recovery.step), ['read', 'read']);
});

test('an unknown action is checked by a fresh read and an old confirmation cannot target the new state', async () => {
  const pending = detail();
  const saved = detail('child_committed', 'b'.repeat(64));
  const { view, commands } = harness(command => {
    if (command.step === 'list') return pageReply(saved.row);
    if (command.step === 'read') return detailReply(saved);
    assert.equal(command.step, 'complete');
    assert.equal(command.observed, pending.observed);
    throw new Error('Fixture reply lost after successor was saved');
  });
  view.handoffRecoveryDetail = pending;
  await view.actOnHandoffRecovery(pending, 'complete');
  assert.equal(view.handoffRecoveryReadRequired, true);
  await view.actOnHandoffRecovery(pending, 'complete');
  await view.refreshHandoffRecovery('', true);
  assert.equal(view.handoffRecoveryReadRequired, false);
  assert.equal(view.handoffRecoveryDetail.row.status, 'child_committed');
  await view.actOnHandoffRecovery(pending, 'cancel');
  assert.deepEqual(commands.map(command => command.handoff_recovery.step), ['complete', 'list', 'read']);
});

test('a confirmed cancellation remains visible when the parent list refresh fails', async () => {
  const pending = detail();
  const cancelled = detail('cancelled', 'c'.repeat(64));
  const { view, commands } = harness(command => {
    assert.equal(command.step, 'cancel');
    return detailReply(cancelled, 'committed');
  });
  view.handoffRecoveryDetail = pending;
  view.loadDrafts = async () => { throw new Error('Fixture list refresh failed'); };
  await view.actOnHandoffRecovery(pending, 'cancel');
  assert.equal(view.handoffRecoveryDetail.row.status, 'cancelled');
  assert.equal(view.handoffRecoveryNotice, '操作已确认，但列表尚未刷新。请刷新查看最新状态。');
  assert.equal(commands.length, 1);
});
