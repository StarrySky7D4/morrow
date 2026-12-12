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
const methods = ['draftActionsAvailable', 'clearDraftHistorySelection', 'draftHistoryCurrent', 'pendingDraftArchive',
  'finishDraftArchive', 'sendDraftHistory', 'readDraftHistoryPage', 'showDraftHistory', 'inspectDraftHistory',
  'refreshDraftHistory', 'selectDraftHistory', 'archiveDraftHistory', 'exportDraftHistory'];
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
const reply = (value, operation, effect = 'not_committed') => ({
  ok: true, effect, drafts: [value], draft_history: { page: null, archive_operation: operation, blocked: false }
});
const pageReply = (rows = [row]) => ({ ok: true, effect: 'not_committed', drafts: [],
  draft_history: { page: { rows, next_cursor: '', daily_count: 1, archived_count: 0 } } });
const unknown = { ok: false, effect: 'unknown', error: 'lost receipt' };
const mismatch = { ok: false, effect: 'not_committed', error: 'DraftHistorySnapshotChanged' };

function harness(respond) {
  const commands = [];
  let uuid = 0;
  const context = {
    exports: {}, ...history, validateRecord: draft.validateRecord,
    util: { generateRandomUUID: () => 'archive-operation-' + (++uuid) },
    workbench: { async sendRaw(raw, scope, admit) {
      assert.equal(scope, view.libraryScope);
      assert.equal(admit(), true);
      const command = JSON.parse(raw);
      commands.push(command);
      return JSON.stringify(await respond(command));
    } },
  };
  vm.runInNewContext(source, context);
  const view = Object.assign(new context.exports.HistoryPage(), { pageAlive: true, foreground: true,
    libraryScope: 'local-library', draftsOpen: true, draftHistoryOpen: true, draftHistoryCursor: '', draftHistoryPending: [] });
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
    ? pageReply([{ ...imported, archive_operation: 'archive-operation-1' }])
    : reply(current, command.draft_history.operation, command.action === 'draft_history_archive' ? 'committed' : 'not_committed'));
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

test('first page, refresh and pagination keep the validated retirement even when it is off the new page', async () => {
  const cursor = 'morrow-host-editor-draft-' + 'a'.repeat(64);
  const { view, commands } = harness(command => command.action === 'draft_history_list'
    ? pageReply(command.draft_history.cursor ? [] : [row]) : reply(record(), ''));
  await view.selectDraftHistory(row);
  for (const next of ['', cursor, '']) {
    await view.refreshDraftHistory(next);
    assert.equal(view.draftHistoryCursor, next);
    assert.equal(view.draftHistoryPage.rows.length, next ? 0 : 1);
    assert.equal(view.draftHistorySelected.draft_id, row.draft_id);
    assert.equal(view.draftHistoryRecord.values.description.text, record().values.description.text);
    assert.equal(view.draftHistoryStale, false);
    assert.equal(view.draftActionBusy, false);
  }
  assert.deepEqual(commands.map(c => c.action), ['draft_history_read',
    'draft_history_list', 'draft_history_read', 'draft_history_list', 'draft_history_read', 'draft_history_list', 'draft_history_read']);
  for (const cmd of commands.filter(c => c.action === 'draft_history_read')) {
    assert.deepEqual(cmd.draft_history.proof, commands[0].draft_history.proof);
    assert.equal(cmd.draft_history.cursor, '');
  }
});

test('unconfirmed archive is checked by exact operation off-page, without replay or export', async () => {
  const { view, commands } = harness(command => {
    if (command.action === 'draft_history_archive') return unknown;
    if (command.action === 'draft_history_list') return pageReply([]);
    return reply(record(), command.draft_history.proof.archive_operation);
  });
  view.draftHistorySelected = row;
  await view.archiveDraftHistory();
  assert.equal(view.draftHistoryNotice, '归档结果尚未确认，请刷新核对原记录。');
  await view.archiveDraftHistory();
  let exports = 0;
  view.attachmentFiles = { exportToPicker: async () => ++exports };
  await view.exportDraftHistory();
  assert.equal(exports, 0);
  assert.equal(commands.length, 1);
  view.clearDraftHistorySelection();
  assert.equal(view.pendingDraftArchive().operation, 'archive-operation-1');
  await view.refreshDraftHistory('', view.pendingDraftArchive().row);
  assert.deepEqual(commands.map(c => c.action), ['draft_history_archive', 'draft_history_list', 'draft_history_read']);
  assert.deepEqual(commands[2].draft_history.proof, { ...commands[0].draft_history.proof,
    archive_operation: commands[0].draft_history.operation });
  assert.equal(commands[2].draft_history.operation, '');
  assert.equal(view.draftHistorySelected.archive_operation, 'archive-operation-1');
  assert.equal(view.draftHistoryNotice, '草稿已归档。');
  assert.equal(view.pendingDraftArchive(), undefined);
  assert.equal(row.archive_operation, '');
});

test('selecting a pending row from the old list reloads counters and the new marker before clearing the attempt', async () => {
  const archived = { ...row, archive_operation: 'archive-operation-1' };
  const page = pageReply([archived]);
  page.draft_history.page.archived_count = 1;
  const { view, commands } = harness(command => command.action === 'draft_history_archive' ? unknown :
    command.action === 'draft_history_list' ? page : reply(record(), archived.archive_operation));
  view.draftHistoryPage = pageReply().draft_history.page;
  view.draftHistorySelected = row;
  await view.archiveDraftHistory();
  view.clearDraftHistorySelection();
  await view.selectDraftHistory(view.draftHistoryPage.rows[0]);
  assert.equal(view.pendingDraftArchive(), undefined);
  assert.equal(view.draftHistoryPage.archived_count, 1);
  assert.equal(view.draftHistoryPage.rows[0].archive_operation, archived.archive_operation);
  await view.selectDraftHistory(view.draftHistoryPage.rows[0]);
  assert.equal(view.draftHistorySelected.archive_operation, archived.archive_operation);
  assert.deepEqual(commands.map(c => c.action), ['draft_history_archive', 'draft_history_list',
    'draft_history_read', 'draft_history_read']);
});

test('only a marker mismatch and a verified original allow a new explicit archive', async () => {
  const { view, commands } = harness(command => {
    if (command.action === 'draft_history_archive') return unknown;
    if (command.action === 'draft_history_list') return pageReply();
    return command.draft_history.proof.archive_operation ? mismatch : reply(record(), '');
  });
  view.draftHistorySelected = row;
  await view.archiveDraftHistory();
  await view.refreshDraftHistory('');
  assert.deepEqual(commands.map(c => c.action), ['draft_history_archive', 'draft_history_list',
    'draft_history_read', 'draft_history_read']);
  assert.equal(commands[2].draft_history.proof.archive_operation, 'archive-operation-1');
  assert.deepEqual(commands[3].draft_history.proof, commands[0].draft_history.proof);
  assert.equal(view.draftHistoryNotice, '已核对，原记录尚未归档。');
  assert.equal(view.pendingDraftArchive(), undefined);
  await view.archiveDraftHistory();
  assert.equal(commands[4].draft_history.operation, 'archive-operation-2');
});

test('another confirmed archive is visible but cannot be credited to our pending write', async () => {
  const other = { ...row, archive_operation: 'another-operation' };
  const { view, commands } = harness(command => command.action === 'draft_history_archive' ? unknown :
    command.action === 'draft_history_list' ? pageReply([other]) : reply(record(), other.archive_operation));
  view.draftHistorySelected = row;
  await view.archiveDraftHistory();
  await view.refreshDraftHistory('');
  assert.equal(view.draftHistoryNotice, '原记录已由其他操作归档。');
  assert.equal(view.draftHistorySelected.archive_operation, other.archive_operation);
  assert.equal(view.pendingDraftArchive(), undefined);
  await view.archiveDraftHistory();
  assert.equal(commands.length, 3);
});

test('page, selection or read failures retain the old snapshot and suppress stale actions until rechecked', async () => {
  for (const failure of [unknown, pageReply([{ ...row, generation: '3' }]),
    pageReply([{ ...row, request_sha256: 'c'.repeat(64) }]), pageReply([{ ...row, archive_operation: 'unexpected' }])]) {
    let fail = true;
    const { view, commands } = harness(command => command.action === 'draft_history_list'
      ? fail ? failure : pageReply() : reply(record(), ''));
    await view.selectDraftHistory(row);
    const before = view.draftHistoryRecord;
    await view.refreshDraftHistory('next');
    assert.equal(view.draftHistoryRecord, before);
    assert.equal(view.draftHistoryCursor, '');
    assert.equal(view.draftHistoryStale, true);
    const count = commands.length;
    await view.archiveDraftHistory();
    assert.equal(commands.length, count);
    fail = false;
    await view.refreshDraftHistory('');
    assert.equal(view.draftHistoryStale, false);
    assert.equal(view.draftHistoryNotice, '');
  }
});

test('bad receipts and incomplete rechecks never release a pending operation', async () => {
  for (const invalid of [unknown, { ...unknown, effect: 'committed' }, reply(record(), 'wrong', 'committed'),
    reply(record(), 'archive-operation-1', 'unknown'), reply(record(), 'archive-operation-1', 'not_committed'),
    reply({ ...record(), current_active: true }, 'archive-operation-1', 'committed')]) {
    const { view, commands } = harness(command => command.action === 'draft_history_archive' ? invalid :
      command.action === 'draft_history_list' ? pageReply() : unknown);
    view.draftHistorySelected = row;
    await view.archiveDraftHistory();
    assert.equal(view.pendingDraftArchive().operation, 'archive-operation-1');
    await view.refreshDraftHistory('');
    await view.archiveDraftHistory();
    assert.equal(view.pendingDraftArchive().operation, 'archive-operation-1');
    assert.equal(view.draftHistoryStale, true);
    assert.equal(commands.length, 3);
  }
});

test('an exact receipt survives a failed list refresh and definitive capacity refusal does not become unknown', async () => {
  for (const full of [false, true]) {
    const { view, commands } = harness(command => {
      if (command.action === 'draft_history_list') return unknown;
      if (full) return { ok: false, effect: 'not_committed', error: 'DraftHistoryArchiveCapacity' };
      return reply(record(), command.draft_history.operation, 'committed');
    });
    view.draftHistoryPage = pageReply().draft_history.page;
    view.draftHistorySelected = row;
    await view.archiveDraftHistory();
    assert.equal(view.pendingDraftArchive(), undefined);
    assert.equal(!!view.draftHistoryPage, full);
    assert.equal(view.draftHistorySelected.archive_operation, full ? '' : 'archive-operation-1');
    assert.equal(view.draftHistoryNotice, full ? '草稿归档额度已满。' : '操作已确认，但列表尚未刷新。请刷新查看最新状态。');
    assert.equal(commands.length, full ? 1 : 2);
  }
});

test('changing libraries while awaiting an archive isolates the pending write and ignores the old response', async () => {
  const { view } = harness(command => {
    view.libraryScope = 'another-library';
    return reply(record(), command.draft_history.operation, 'committed');
  });
  view.draftHistorySelected = row;
  await view.archiveDraftHistory();
  assert.equal(view.pendingDraftArchive(), undefined);
  assert.equal(view.draftHistorySelected.archive_operation, '');
  view.libraryScope = 'local-library';
  assert.equal(view.pendingDraftArchive(row).operation, 'archive-operation-1');
  assert.equal(view.pendingDraftArchive({ ...row, generation: '4' }), undefined);
  assert.equal(view.pendingDraftArchive({ ...row, request_sha256: 'e'.repeat(64) }), undefined);
});

test('a retired draft with unfinished linked records cannot enter archive from the surface', async () => {
  const { view, commands } = harness(() => assert.fail('Blocked record should not be sent'));
  view.draftHistorySelected = row;
  view.draftHistoryBlocked = true;
  await view.archiveDraftHistory();
  assert.equal(commands.length, 0);
});
