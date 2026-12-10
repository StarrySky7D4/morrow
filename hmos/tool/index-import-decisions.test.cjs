'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const modelRoot = path.resolve(__dirname, '../entry/src/main/ets/model');
function compile(input, fileName) {
  const result = ts.transpileModule(input, {
    fileName, reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
  });
  assert.deepEqual(result.diagnostics.filter(item => item.category === ts.DiagnosticCategory.Error), []);
  return result.outputText;
}
function load(name, required = {}) {
  const filename = path.join(modelRoot, name + '.ets');
  const context = { exports: {}, require: id => required[id] };
  vm.runInNewContext(compile(fs.readFileSync(filename, 'utf8'), filename), context);
  return context.exports;
}

const actual = load('Attachments', { './EditorDraft': load('EditorDraft') });

test('attachment recognition covers the Flutter video and standard audio suffixes', () => {
  for (const extension of ['mp4', 'webm', 'mov', 'mkv', 'm4v']) {
    assert.equal(actual.attachmentKind('clip.' + extension.toUpperCase()), 'video');
  }
  for (const extension of ['mp3', 'wav', 'flac', 'm4a', 'aac', 'ogg', 'opus', 'wma', 'ape', 'aif',
    'aiff', 'alac', 'wv', 'dsf', 'dff', 'mp2', 'ac3', 'dts', 'au']) {
    assert.equal(actual.attachmentKind('track.' + extension.toUpperCase()), 'audio');
  }
  assert.equal(actual.attachmentKind('sample.m4v.zip'), 'file');
  assert.equal(actual.attachmentKind('photo.avif'), 'image');
  assert.equal(actual.attachmentKind('old-video.avi'), 'video');
});

test('old generic media and Office records gain filename-based previews without changing stored metadata', () => {
  for (const [name, kind, icon] of [['old.M4V', 'video', 0xf1f5], ['old.AU', 'audio', 0xeea6],
    ['old.PDF', 'pdf', 0xf12d], ['old.XLSX', 'xlsx', 0xf12d]]) {
    const asset = { name, kind: 'file', media_type: 'application/octet-stream', byte_length: '12' };
    assert.equal(actual.attachmentPreviewKind(asset), kind);
    assert.equal(actual.attachmentPreviewable(asset), true);
    assert.equal(actual.attachmentIcon(asset), icon);
    assert.equal(asset.kind, 'file');
    assert.equal(asset.media_type, 'application/octet-stream');
  }
  assert.equal(actual.attachmentKind('old.PDF'), 'file');
  assert.equal(actual.attachmentKind('old.XLSX'), 'file');
  assert.equal(actual.attachmentPreviewable({ name: 'legacy.xls', kind: 'file' }), false);
  assert.equal(actual.attachmentKind('ordinary.DOCX'), 'file');
  assert.equal(actual.attachmentPreviewKind({ name: 'ordinary.DOCX', kind: 'file' }), 'docx');
  assert.equal(actual.attachmentPreviewable({ name: 'ordinary.docx', kind: 'file' }), true);
  assert.equal(actual.attachmentPreviewable({ name: 'legacy.doc', kind: 'file' }), false);
  assert.equal(actual.attachmentPreviewKind({ name: 'document.aiff', kind: 'image' }), 'image');
});

const methods = ['sendImportDecision', 'completeImportAbandonment', 'confirmImportAbandonment', 'readImportDecisionPage',
  'refreshImportDecisions', 'importDecisionStatus', 'actOnImportDecision'];
const viewSource = compile('export class ImportPage {\n' + methods.map(name => member(name)).join('\n') + '\n}', 'ImportPage.ts');
const request = {
  card_id: 'saved-card', draft_id: 'saved-draft', operation_id: 'original-import',
  expected_generation: '1', name: 'retained-file.txt', kind: 'file', byte_length: '12', sha256: 'a'.repeat(64),
};
function record(status, cleanup = false) {
  return {
    request, status, operation: 'original-decision', expected_generation: '2',
    decision_revision: status === 'cancelled' ? '2' : '1',
    committed_revision: status === 'committed' ? '4' : '0',
    cleanup_pending: cleanup, cancellable: ['pending', 'conflict'].includes(status),
  };
}
const response = item => ({ ok: true, import_decisions: [item], import_decision_next_after: '' });

function harness(reply) {
  const commands = [];
  let page;
  const context = {
    exports: {}, ...actual, util: { generateRandomUUID: () => 'original-decision' },
    workbench: { async send(raw) { const cmd = JSON.parse(raw); commands.push(cmd); return reply(cmd, page); } },
  };
  vm.runInNewContext(viewSource, context);
  const draft = { scope: request, confirmed: { generation: '2' }, dirty: false, unknown: false };
  page = Object.assign(new context.exports.ImportPage(), {
    pageAlive: true, foreground: true, importDecisionOpen: true, editorOpen: true, editorDraft: draft,
    importDecisions: [record('pending')], canImportAttachment: () => true,
    async loadImports() { return true; },
  });
  return { page, draft, commands };
}

test('a prepared abandonment remains available for recovery when the editor leaves foreground', async () => {
  const { page, draft, commands } = harness((cmd, source) => {
    assert.equal(cmd.action, 'import_decision_prepare');
    source.foreground = false;
    return response(record('pending'));
  });
  await page.confirmImportAbandonment(draft, { request });
  assert.equal(commands.length, 1);
  assert.equal(commands[0].import_decision.expected_generation, '2');
  assert.deepEqual(commands[0].import_decision.request, request);
  assert.equal(page.attachmentWorking, false);
});

test('a failed cleanup retains the acknowledged abandonment instead of restarting it', async () => {
  const { page, draft, commands } = harness(cmd => {
    if (cmd.action === 'import_decision_prepare') return response(record('pending'));
    if (cmd.action === 'import_decision_commit') return response(record('committed', true));
    assert.equal(cmd.action, 'import_decision_cleanup');
    return { ok: false, error: 'synthetic cleanup failure' };
  });
  await page.confirmImportAbandonment(draft, { request });
  assert.deepEqual(commands.map(cmd => cmd.action), ['import_decision_prepare','import_decision_commit','import_decision_cleanup']);
  assert.ok(commands.every(cmd => cmd.import_decision.operation === 'original-decision'));
  assert.equal(page.message, '导入已结束，清理待确认');
});

test('a stale retry reads the changed decision and leaves its attachment in place', async () => {
  const { page, commands } = harness(cmd => {
    assert.equal(cmd.action, 'import_decision_read');
    return response(record('conflict'));
  });
  await page.actOnImportDecision(record('pending'), 'import_decision_commit');
  assert.equal(commands.length, 1);
  assert.equal(page.importDecisions[0].status, 'conflict');
  assert.equal(page.importDecisionBusy, false);
});

test('a confirmed cancellation survives failure of the following read-only refresh', async () => {
  const { page, commands } = harness(cmd => {
    if (cmd.action === 'import_decision_read') return response(record('conflict'));
    if (cmd.action === 'import_decision_cancel') return response(record('cancelled'));
    return { ok: false, error: 'synthetic refresh failure' };
  });
  await page.actOnImportDecision(record('conflict'), 'import_decision_cancel');
  assert.deepEqual(commands.map(cmd => cmd.action), ['import_decision_read','import_decision_cancel','import_decision_list']);
  assert.equal(page.importDecisions[0].status, 'cancelled');
  assert.equal(page.importDecisionNotice, '操作已确认，但列表尚未刷新。请刷新查看最新状态。');
  assert.equal(page.importDecisionBusy, false);
});
