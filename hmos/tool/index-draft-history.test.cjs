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
function load(name, required = {}) {
  const file = path.join(root, name + '.ets');
  const context = { exports: {}, require: id => required[id] };
  vm.runInNewContext(compile(fs.readFileSync(file, 'utf8'), file), context);
  return context.exports;
}

const draft = load('EditorDraft');
const history = load('DraftHistory', { './EditorDraft': draft });
const methods = ['draftActionsAvailable', 'clearDraftHistorySelection', 'readDraftHistoryPage',
  'selectDraftHistory', 'archiveDraftHistory', 'exportDraftHistory'];
const source = compile('export class HistoryPage {\n' + methods.map(name => member(name)).join('\n') + '\n}', 'DraftHistoryPage.ts');
const row = { card_id: 'card-history', draft_id: 'draft-history', generation: '2',
  request_sha256: 'd'.repeat(64), archive_operation: '', title: 'Archived input', preview: 'Raw prose' };

function record() {
  const value = new draft.DraftRecord();
  Object.assign(value.scope, { card_id: row.card_id, draft_id: row.draft_id });
  Object.assign(value, { generation: '2', current_generation: '2', operation_id: 'saved-original',
    request_sha256: row.request_sha256 });
  value.values.title.text = row.title;
  value.values.description.text = 'Raw original\n\n## Markdown';
  return value;
}
const reply = (value, operation) => ({ ok: true, drafts: [value], draft_history: { page: null, archive_operation: operation, blocked: false } });

function harness(respond) {
  const commands = [];
  let uuid = 0;
  const context = {
    exports: {}, ...history, validateRecord: draft.validateRecord,
    util: { generateRandomUUID: () => 'archive-operation-' + (++uuid) },
    workbench: { async send(raw) { const command = JSON.parse(raw); commands.push(command); return respond(command); } },
  };
  vm.runInNewContext(source, context);
  const view = Object.assign(new context.exports.HistoryPage(), { pageAlive: true, foreground: true,
    draftsOpen: true, draftHistoryOpen: true, draftHistoryCursor: '' });
  return { view, commands };
}

test('only a fresh retired snapshot can become the read-only selection', async () => {
  let current = record();
  const { view, commands } = harness(() => reply(current, ''));
  await view.selectDraftHistory(row);
  assert.equal(view.draftHistoryRecord.values.description.text, current.values.description.text);
  current = Object.assign(record(), { current_active: true });
  await view.selectDraftHistory(row);
  assert.equal(view.draftHistorySelected, undefined);
  assert.deepEqual(commands.map(command => command.action), ['draft_history_read','draft_history_read']);
  assert.equal(view.draftHistoryNotice, '草稿历史读取失败，请刷新。');
});

test('Windows history can be read and archived using its local generation one proof', async () => {
  const imported = { ...row, generation: '1', windows_history: true };
  const current = Object.assign(record(), {
    generation: '1', current_generation: '1', windows_history: {
      card_id: 'windows-card', draft_id: 'windows-draft', draft_generation: '7', source_revision: '4',
      retired_slot_sha256: 'e'.repeat(64), archive_sha256: ''
    }
  });
  current.scope.source_kind = 1;
  const page = { rows: [imported], next_cursor: '', daily_count: 1, archived_count: 0 };
  assert.equal(history.validDraftHistoryPage(page), true);
  assert.equal(history.validDraftHistoryPage({ ...page, rows: [{ ...imported, windows_history: false }] }), false);
  const { view, commands } = harness(command => command.action === 'draft_history_list'
    ? { ok: true, draft_history: { page } }
    : reply(current, command.draft_history.operation));
  await view.selectDraftHistory(imported);
  assert.equal(view.draftHistoryRecord.windows_history.draft_generation, '7');
  assert.equal(commands[0].draft_history.proof.windows_history, undefined);
  await view.archiveDraftHistory();
  assert.equal(view.draftHistorySelected.windows_history, true);
  assert.equal(view.draftHistorySelected.archive_operation, 'archive-operation-1');

  current.windows_history = null;
  await view.selectDraftHistory(imported);
  assert.equal(view.draftHistorySelected, undefined);
});

test('an unconfirmed archive keeps its exact operation and a confirmed receipt survives a failed refresh', async () => {
  let attempt = 0;
  const { view, commands } = harness(command => {
    if (command.action === 'draft_history_list') return { ok: false, error: 'fixture refresh failure' };
    assert.equal(command.action, 'draft_history_archive');
    if (++attempt === 1) return { ok: false, error: 'fixture unknown reply', effect: 'unknown' };
    return reply(record(), command.draft_history.operation);
  });
  view.draftHistorySelected = row;
  await view.archiveDraftHistory();
  assert.equal(view.draftHistoryNotice, '归档结果尚未确认，请刷新核对原记录。');
  assert.equal(commands.length, 1);
  await view.archiveDraftHistory();
  assert.deepEqual(commands.map(command => command.action), ['draft_history_archive','draft_history_archive','draft_history_list']);
  assert.deepEqual(commands[0], commands[1]);
  assert.equal(view.draftHistorySelected.archive_operation, 'archive-operation-1');
  assert.equal(view.draftHistoryNotice, '操作已确认，但列表尚未刷新。请刷新查看最新状态。');
});

test('a retired draft with unfinished linked records cannot enter archive from the surface', async () => {
  const { view, commands } = harness(() => assert.fail('Blocked record should not be sent'));
  view.draftHistorySelected = row;
  view.draftHistoryBlocked = true;
  await view.archiveDraftHistory();
  assert.equal(commands.length, 0);
});
