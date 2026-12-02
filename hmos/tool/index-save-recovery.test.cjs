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

function load(name, modules = {}) {
  const file = path.resolve(__dirname, '../entry/src/main/ets/model', name + '.ets');
  const context = { exports: {}, require: id => modules[id] };
  vm.runInNewContext(compile(fs.readFileSync(file, 'utf8'), file), context);
  return context.exports;
}

const draft = load('EditorDraft');
const intent = load('EditorBusinessSession', {
  './EditorDraft': draft,
  '@kit.ArkTS': { util: { TextEncoder: class { encodeInto(value) { return Buffer.from(value, 'utf8'); } } } },
});
const recovery = load('EditorSaveRecovery', { './EditorDraft': draft, './EditorBusinessSession': intent });
const methods = ['draftActionsAvailable', 'saveRecoveryCurrent', 'readSaveRecoveryPage', 'readSaveRecoveryDetail',
  'refreshSaveRecovery', 'selectSaveRecovery', 'canActOnSaveRecovery', 'actOnSaveRecovery'];
const source = compile('export class RecoveryPage {\n' + methods.map(name => member(name)).join('\n') + '\n}', 'RecoveryPage.ts');
const proof = {
  intent_id: 'morrow-host-editor-intent-' + 'a'.repeat(64), prepare_operation: 'prepare',
  generation: '1', prepared_record_sha256: 'a'.repeat(64), request_sha256: 'b'.repeat(64),
};

function detail(status, observation, newerDraft = false) {
  const values = new draft.Values();
  values.title.text = 'Original title';
  values.description.text = 'Original raw body';
  const saved = ['committed', 'confirmed', 'handoff'].includes(status);
  return {
    row: { proof, card_id: 'saved-card', title: 'Original title', status }, observed: observation.repeat(64),
    can_abandon: ['pending', 'conflict'].includes(status), newer_draft: newerDraft, source_revision: '0',
    committed_revision: saved ? '1' : '', values,
    current: saved ? { title: 'Current title', description: 'Current saved content', revision: '2', deleted: false } : null,
  };
}

function reply(detail, effect = 'not_committed') {
  return { ok: true, effect, editor_recovery: { page: null, detail } };
}

function page(row) {
  return { ok: true, effect: 'not_committed', editor_recovery: { page: { rows: row ? [row] : [], next_after: '' }, detail: null } };
}

function harness(respond) {
  const commands = [];
  const context = { exports: {}, ...recovery, sameEditorIntentProof: intent.sameEditorIntentProof, DraftSaveFailure: draft.DraftSaveFailure,
    workbench: { async send(raw) { const command = JSON.parse(raw).editor_recovery; commands.push(command); return respond(command); } },
  };
  vm.runInNewContext(source, context);
  const view = Object.assign(new context.exports.RecoveryPage(), {
    pageAlive: true, foreground: true, draftsOpen: true, saveRecoveryOpen: true, saveRecoveryAfter: '',
    businessPending: () => false, editorIdleForRead: () => true, async refreshAfterBusiness() {},
  });
  return { view, commands };
}

test('open and select only read the original proposal and classify a real conflict', async () => {
  const conflict = detail('conflict', 'a');
  const { view, commands } = harness(command => command.step === 'list' ? page(conflict.row) : reply(conflict));
  await view.refreshSaveRecovery('');
  await view.selectSaveRecovery(conflict.row);
  assert.equal(view.saveRecoveryDetail.values.description.text, 'Original raw body');
  assert.deepEqual(Array.from(recovery.saveRecoverySteps(view.saveRecoveryDetail)), ['abandon']);
  await view.actOnSaveRecovery(conflict, 'resume');
  assert.deepEqual(commands.map(command => command.step), ['list', 'read']);
});

test('an uncertain save needs a fresh read before any additional action', async () => {
  const pending = detail('pending', 'a'), saved = detail('committed', 'b');
  const { view, commands } = harness(command => {
    if (command.step === 'list') return page(saved.row);
    if (command.step === 'read') return reply(saved);
    assert.equal(command.step, 'resume');
    assert.equal(command.observed, pending.observed);
    throw new Error('Fixture lost the original reply');
  });
  view.saveRecoveryDetail = pending;
  await view.actOnSaveRecovery(pending, 'resume');
  assert.equal(view.saveRecoveryReadRequired, true);
  await view.actOnSaveRecovery(pending, 'resume');
  await view.refreshSaveRecovery('', pending.row);
  assert.equal(view.saveRecoveryDetail.current.description, 'Current saved content');
  assert.equal(view.saveRecoveryReadRequired, false);
  await view.actOnSaveRecovery(pending, 'abandon');
  assert.deepEqual(commands.map(command => command.step), ['resume', 'list', 'read']);
});

test('confirmed preservation of later input stays visible if the recovery list fails to refresh', async () => {
  const committed = detail('committed', 'a', true), handedOff = detail('handoff', 'b');
  const { view, commands } = harness(command => {
    if (command.step === 'acknowledge') return reply(handedOff, 'committed');
    throw new Error('Fixture list refresh failed');
  });
  view.saveRecoveryDetail = committed;
  await view.actOnSaveRecovery(committed, 'acknowledge');
  assert.equal(view.saveRecoveryDetail.row.status, 'handoff');
  assert.equal(view.saveRecoveryNotice, '操作已确认，但列表尚未刷新。请刷新查看最新状态。');
  assert.deepEqual(commands.map(command => command.step), ['acknowledge', 'list']);
});
