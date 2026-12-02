'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function compile(source, fileName) {
  const code = ts.transpileModule(source, {
    fileName, reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
  });
  assert.deepEqual(code.diagnostics.filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
  return code.outputText;
}

const modelPath = path.resolve(__dirname, '../entry/src/main/ets/model/EditorDraft.ets');
const draftModel = { exports: {} };
vm.runInNewContext(compile(fs.readFileSync(modelPath, 'utf8'), modelPath), draftModel);
const { DraftRecord, StoredAsset, validateRecord, validGeneration } = draftModel.exports;
const methods = ['draftActionsAvailable', 'activeDraftSnapshot', 'sameDraftSnapshot', 'inspectDraft',
  'refreshChangedDraft', 'attachmentReadRequest'];
const viewSource = compile('export class ReviewPage {\n' + methods.map(name => member(name)).join('\n') + '\n}', 'index-draft-review.ts');

function fixture() {
  const draft = new DraftRecord();
  Object.assign(draft.scope, { card_id: 'card-1', draft_id: 'draft-1' });
  draft.generation = draft.current_generation = '3';
  draft.active = draft.current_active = true;
  draft.operation_id = 'save-3';
  draft.request_sha256 = 'a'.repeat(64);
  draft.values.title.text = 'Saved idea';
  draft.values.description.text = '## Raw input 🧪\r\nSecond line';
  const pin = new StoredAsset();
  Object.assign(pin, { pin_id: 'draft-asset-0', display_name: 'fixture.png', byte_length: '12', sha256: 'c'.repeat(64) });
  pin.selection.asset_id = 'asset-1';
  draft.values.assets = [pin.selection];
  draft.assets = [pin];
  return draft;
}

function harness(reply) {
  const reads = [], restored = [];
  const context = {
    exports: {}, validateRecord, validGeneration, Command: class {},
    workbench: { async send(wire) { reads.push(JSON.parse(wire)); return reply(); } },
  };
  vm.runInNewContext(viewSource, context);
  const page = Object.assign(new context.exports.ReviewPage(), {
    pageAlive: true, foreground: true, draftsOpen: true,
    refreshes: 0, restoreDraft(record) { restored.push(record); },
    async loadDrafts() { this.refreshes++; },
  });
  return { page, reads, restored };
}

test('review reads the saved input, and Resume rechecks the same record before invoking the editor', async () => {
  const record = fixture();
  const { page, reads, restored } = harness(() => ({ ok: true, drafts: [structuredClone(record)] }));
  await page.inspectDraft(record);
  assert.equal(page.draftReview.values.description.text, record.values.description.text);
  assert.equal(page.draftReview.assets[0].display_name, 'fixture.png');
  assert.equal(page.draftDrawerStatus, '');
  assert.deepEqual(restored, []);
  await page.inspectDraft(page.draftReview, true);
  assert.equal(restored.length, 1);
  assert.equal(restored[0].operation_id, 'save-3');
  assert.deepEqual(reads, Array.from({ length: 2 }, () => ({ action: 'draft_read', id: 'card-1', draft_id: 'draft-1' })));
});

test('resume returns to discovery if the saved draft changed, retired, is missing, or is historical', async () => {
  for (const changed of [
    draft => [{ ...draft, generation: '4', current_generation: '4' }],
    draft => [{ ...draft, operation_id: 'different-save' }],
    draft => [{ ...draft, request_sha256: 'b'.repeat(64) }],
    draft => [{ ...draft, scope: { ...draft.scope, card_id: 'wrong-card' } }],
    draft => [{ ...draft, current_active: false }],
    draft => [{ ...draft, repeated: true }],
    () => [],
  ]) {
    const record = fixture();
    const { page, restored, reads } = harness(() => ({ ok: true, drafts: changed(record) }));
    page.draftReview = record;
    await page.inspectDraft(record, true);
    assert.deepEqual(restored, []);
    assert.equal(reads.length, 1);
    assert.equal(page.refreshes, 1);
    assert.equal(page.draftReview, undefined);
    assert.equal(page.draftActionBusy, false);
    assert.equal(page.draftDrawerStatus, '草稿已有更新，请在列表中重新选择。');
  }
});

test('an in-flight read has no editor effect after leaving the foreground', async () => {
  const record = fixture();
  let finish;
  const { page, reads, restored } = harness(() => new Promise(resolve => { finish = resolve; }));
  const pending = page.inspectDraft(record, true);
  await page.inspectDraft(record);
  assert.equal(reads.length, 1);
  page.foreground = false;
  finish({ ok: true, drafts: [record] });
  await pending;
  assert.deepEqual(restored, []);
  assert.equal(page.draftReview, undefined);
  assert.equal(page.draftActionBusy, false);
});

test('review attachment reads bind the exact visible draft generation and pin', () => {
  const record = fixture();
  const { page } = harness(() => { throw new Error('Unexpected draft read'); });
  page.draftReview = record;
  const asset = { id: 'asset-1', byte_length: '12', sha256: record.assets[0].sha256 };
  assert.deepEqual(JSON.parse(page.attachmentReadRequest(asset, undefined, record)), {
    action: 'draft_asset_export', id: 'card-1', draft_id: 'draft-1', generation: '3', attachment_id: 'asset-1',
  });
  assert.throws(() => page.attachmentReadRequest({ ...asset, sha256: '0'.repeat(64) }, undefined, record),
    /DraftReviewAttachmentChanged/);
  page.draftReview = { ...record, generation: '4', current_generation: '4' };
  assert.throws(() => page.attachmentReadRequest(asset, undefined, record), /DraftReviewAttachmentChanged/);
});
