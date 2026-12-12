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
const { DraftRecord, DraftSaveFailure, StoredAsset, validateRecord, validGeneration } = draftModel.exports;
const Command = class {};
const retirementPath = path.resolve(__dirname, '../entry/src/main/ets/model/DraftReviewRetirement.ets');
const retirementModel = { exports: {}, require(name) {
  if (name === './EditorDraft') return draftModel.exports;
  if (name === './Workbench') return { Command };
  throw new Error('Unexpected retirement dependency ' + name);
} };
vm.runInNewContext(compile(fs.readFileSync(retirementPath, 'utf8'), retirementPath), retirementModel);
const { DraftReviewRetirement } = retirementModel.exports;
function previewModel(name) {
  const source = path.join(path.dirname(modelPath), name + '.ets');
  const context = { exports: {}, setTimeout, clearTimeout, require(dep) {
    assert.equal(dep, './EditorDraft'); return draftModel.exports;
  } };
  vm.runInNewContext(compile(fs.readFileSync(source, 'utf8'), source), context);
  return context.exports;
}
const markdown = previewModel('Markdown');
const { ImageReadTarget } = previewModel('VerifiedImages');
const { storedAssetView } = previewModel('Attachments');
const methods = ['draftActionsAvailable', 'activeDraftSnapshot', 'sameDraftSnapshot', 'inspectDraft',
  'canUseReviewBody', 'reviewChanged', 'toggleReviewBody', 'previewedDraft', 'updateMarkdown', 'updateInlineImages',
  'openInlineImage', 'bodyPreviewCanSplit',
  'refreshChangedDraft', 'sameAttachment', 'attachmentReadCommand', 'attachmentReadRequest', 'pendingReviewRetirement', 'canRetireReviewedDraft',
  'confirmReviewedDraftRetirement', 'retireReviewedDraft', 'inspectReviewedDraftRetirement', 'finishReviewedDraftRetirement'];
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
  const reads = [], restored = [], dialogs = [];
  const context = {
    exports: {}, validateRecord, validGeneration, Command, DraftReviewRetirement, DraftSaveFailure,
    ...markdown, ImageReadTarget, storedAssetView,
    util: { generateRandomUUID: () => 'review-retire-operation' },
    workbench: { async send(wire) { const cmd = JSON.parse(wire); reads.push(cmd); return reply(cmd); } },
  };
  vm.runInNewContext(viewSource, context);
  const page = Object.assign(new context.exports.ReviewPage(), {
    pageAlive: true, foreground: true, draftsOpen: true, ready: true, libraryScope: 'test-library',
    draftReviewRetirements: [], draftRecords: [], t: text => text,
    getUIContext: () => ({ showAlertDialog: dialog => dialogs.push(dialog) }),
    refreshes: 0, restoreDraft(record) { restored.push(record); },
    async loadDrafts() { this.refreshes++; },
  });
  return { page, reads, restored, dialogs };
}

function previewPage(t, request) {
  const { page, reads, restored } = harness(() => { throw new Error('Unexpected draft request'); });
  const targets = [], opened = [];
  Object.assign(page, {
    draftReview: fixture(), topStudioDialog: () => 'drafts', cards: [], description: 'unrelated live editor',
    editorAssets: [{ id: 'asset-1', name: 'not-the-same.png' }], previewReviewBody: false,
    markdownDoc: new markdown.MarkdownDoc(), inlineImages: { update(rows) { targets.push(JSON.parse(JSON.stringify(rows))); } },
    previewAttachment(...args) { opened.push(args); },
  });
  page.markdown = new markdown.MarkdownPreviewCoordinator(request, () => {
    page.markdownDoc = page.markdown.doc || new markdown.MarkdownDoc();
    page.updateInlineImages();
  }, 0);
  t.after(() => { page.markdown.dispose(); assert.deepEqual(reads, []); assert.deepEqual(restored, []); });
  return { page, targets, opened };
}

function imageDocument() {
  const block = new markdown.MarkdownBlock();
  block.runs = [Object.assign(new markdown.MarkdownRun(), { image: true, text: 'saved', href: 'attachment:fixture.png' })];
  return { blocks: [block] };
}

test('review and restored editor resolve a Windows image path once through the same confirmed pin', t => {
  const { page, targets } = previewPage(t, async () => imageDocument());
  const saved = page.draftReview;
  const local = 'C:\\pictures\\草稿 🧪.png';
  saved.assets[0].selection.aliases = [local, 'fixture.png'];
  const href = 'attachment:' + encodeURIComponent(local);
  page.markdownDoc = imageDocument();
  page.markdownDoc.blocks[0].runs.push({ image: true, text: 'second', href });
  page.previewReviewBody = true;
  for (const editor of [false, true]) {
    if (editor) {
      page.draftsOpen = false; page.editorOpen = true; page.previewBody = true;
      page.editorAssets = [storedAssetView(saved.assets[0])];
      page.editorDraft = { current: saved.values, scope: saved.scope, confirmed: saved };
    }
    page.updateInlineImages();
    assert.equal(markdown.resolveMarkdownImage(href, page.markdownAssets).attachment_id, 'asset-1');
    assert.equal(targets.at(-1).length, 1);
    assert.deepEqual(JSON.parse(targets.at(-1)[0].request), { action: 'draft_asset_export', id: 'card-1',
      draft_id: 'draft-1', generation: '3', attachment_id: 'asset-1' });
  }
  page.editorAssets[0].sha256 = '0'.repeat(64);
  page.updateInlineImages();
  assert.equal(markdown.resolveMarkdownImage(href, page.markdownAssets).kind, 'not_imported');
  assert.deepEqual(targets.at(-1), []);
});

test('review renders only its pinned image and never acquires an editor or changes the saved input', async t => {
  const calls = [];
  const { page, targets, opened } = previewPage(t, async text => { calls.push(text); return imageDocument(); });
  const saved = page.draftReview, before = JSON.stringify(saved);
  page.studioDialogWidth = () => 670;
  assert.equal(page.bodyPreviewCanSplit(), true);
  page.studioDialogWidth = () => 669;
  assert.equal(page.bodyPreviewCanSplit(), false);
  page.toggleReviewBody(saved);
  await new Promise(resolve => setTimeout(resolve, 10));
  assert.deepEqual(calls, [saved.values.description.text]);
  assert.equal(page.markdown.scope, 'review:test-library:' + saved.request_sha256);
  const [target] = targets.at(-1);
  assert.deepEqual(JSON.parse(target.request), { action: 'draft_asset_export', id: 'card-1',
    draft_id: 'draft-1', generation: '3', attachment_id: 'asset-1' });
  assert.equal(target.sha256, saved.assets[0].sha256);
  assert.equal(target.byte_length, '12');
  page.openInlineImage('asset-1', saved);
  assert.equal(opened.length, 1);
  assert.equal(opened[0][0].name, 'fixture.png');
  assert.equal(opened[0][1], undefined);
  assert.equal(opened[0][2], saved);
  page.toggleReviewBody(saved);
  page.openInlineImage('asset-1', saved);
  assert.equal(opened.length, 1);
  assert.deepEqual(targets.at(-1), []);
  assert.equal(JSON.stringify(saved), before);
  assert.equal(page.description, 'unrelated live editor');
});

test('switching to a new generation invalidates a pending preview and all old controls, including empty text', async t => {
  let finish;
  const { page, targets, opened } = previewPage(t, () => new Promise(resolve => { finish = resolve; }));
  const old = page.draftReview;
  page.toggleReviewBody(old);
  await new Promise(resolve => setTimeout(resolve, 10));
  const next = fixture();
  next.generation = next.current_generation = '4';
  next.request_sha256 = 'd'.repeat(64); next.values.description.text = '  ';
  page.draftReview = next;
  page.reviewChanged();
  assert.equal(page.previewReviewBody, false);
  page.toggleReviewBody(old);
  assert.equal(page.previewReviewBody, false);
  page.toggleReviewBody(next);
  assert.equal(page.markdown.loading, false);
  page.openInlineImage('asset-1', old);
  assert.deepEqual(opened, []);
  finish(imageDocument());
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(page.markdown.doc, undefined);
  assert.ok(targets.every(rows => rows.length === 0));
  page.draftReview = undefined;
  page.reviewChanged();
  assert.equal(page.previewReviewBody, false);
});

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
  const asset = storedAssetView(record.assets[0]);
  assert.deepEqual(JSON.parse(page.attachmentReadRequest(asset, undefined, record)), {
    action: 'draft_asset_export', id: 'card-1', draft_id: 'draft-1', generation: '3', attachment_id: 'asset-1',
  });
  assert.throws(() => page.attachmentReadRequest({ ...asset, sha256: '0'.repeat(64) }, undefined, record),
    /DraftReviewAttachmentChanged/);
  page.draftReview = { ...record, generation: '4', current_generation: '4' };
  assert.throws(() => page.attachmentReadRequest(asset, undefined, record), /DraftReviewAttachmentChanged/);
});

function retired(record, repeated = false) {
  return { ...structuredClone(record), generation: '4', current_generation: '4',
    active: false, current_active: false, repeated };
}

test('confirmation retires exactly the reviewed generation and leaves other drafts available', async () => {
  const record = fixture(), sibling = fixture();
  sibling.scope.draft_id = 'other-draft';
  const { page, reads, dialogs } = harness(cmd => {
    if (cmd.action === 'draft_read') return { ok: true, drafts: [record] };
    assert.equal(cmd.action, 'draft_discard');
    assert.deepEqual(cmd, { action: 'draft_discard', id: 'card-1', draft_id: 'draft-1',
      generation: '3', operation: 'review-retire-operation' });
    return { ok: true, effect: 'committed', drafts: [retired(record)] };
  });
  page.draftReview = record;
  page.draftRecords = [record, sibling];
  page.confirmReviewedDraftRetirement(record);
  dialogs[0].primaryButton.action();
  assert.deepEqual(reads, []);
  page.confirmReviewedDraftRetirement(record);
  await dialogs[1].secondaryButton.action();
  assert.deepEqual(reads.map(cmd => cmd.action), ['draft_read', 'draft_discard']);
  assert.equal(page.draftReview, undefined);
  assert.equal(page.draftRecords.length, 1);
  assert.equal(page.draftRecords[0], sibling);
  assert.equal(page.draftReviewRetirements.length, 0);
  assert.equal(page.refreshes, 1);
});

test('retirement confirmation cannot follow a newer generation or a different library', async () => {
  const record = fixture();
  const { page, reads, dialogs } = harness(() => ({
    ok: true, drafts: [{ ...record, generation: '4', current_generation: '4' }],
  }));
  page.draftReview = record;
  page.confirmReviewedDraftRetirement(record);
  page.libraryScope = 'switched-library';
  await dialogs[0].secondaryButton.action();
  assert.deepEqual(reads, []);
  page.libraryScope = 'test-library';
  page.confirmReviewedDraftRetirement(record);
  await dialogs[1].secondaryButton.action();
  assert.deepEqual(reads.map(cmd => cmd.action), ['draft_read']);
  assert.equal(page.draftReviewRetirements.length, 0);
  assert.equal(page.refreshes, 1);
});

test('a lost retirement reply is verified by its original history operation without discarding again', async () => {
  const record = fixture();
  const { page, reads, restored } = harness(cmd => {
    if (cmd.action === 'draft_read') return { ok: true, drafts: [record] };
    if (cmd.action === 'draft_discard') throw new Error('Dropped committed reply');
    if (cmd.action === 'draft_read_history') {
      assert.deepEqual(cmd, { action: 'draft_read_history', id: 'card-1', draft_id: 'draft-1',
        generation: '4', draft_operation: 'review-retire-operation' });
      return { ok: true, drafts: [retired(record, true)] };
    }
    assert.equal(cmd.action, 'import_list');
    return { ok: true, imports: [] };
  });
  page.draftReview = record;
  page.draftRecords = [record];
  await page.retireReviewedDraft(record, page.libraryScope);
  const attempt = page.pendingReviewRetirement(record);
  assert.ok(attempt);
  await page.retireReviewedDraft(record, page.libraryScope);
  await page.inspectDraft(record, true);
  assert.equal(restored.length, 0);
  assert.deepEqual(reads.map(cmd => cmd.action), ['draft_read', 'draft_discard']);
  page.draftReview = undefined;
  await page.inspectReviewedDraftRetirement(attempt);
  assert.deepEqual(reads.map(cmd => cmd.action), ['draft_read', 'draft_discard', 'draft_read_history', 'import_list']);
  assert.equal(page.draftReviewRetirements.length, 0);
  assert.equal(page.draftRecords.length, 0);
});

test('missing retirement history returns to discovery while a foreign receipt stays unresolved', async () => {
  for (const history of [
    { ok: false, error: 'draft history missing' },
    { ok: true, drafts: [{ ...retired(fixture(), true), request_sha256: 'e'.repeat(64) }] },
  ]) {
    const record = fixture();
    const { page, reads } = harness(cmd => {
      if (cmd.action === 'draft_read') return { ok: true, drafts: [record] };
      if (cmd.action === 'draft_discard') return { ok: false, effect: 'unknown' };
      assert.equal(cmd.action, 'draft_read_history');
      return history;
    });
    page.draftReview = record;
    page.draftRecords = [record];
    await page.retireReviewedDraft(record, page.libraryScope);
    await page.inspectReviewedDraftRetirement(page.pendingReviewRetirement(record));
    assert.deepEqual(reads.map(cmd => cmd.action), ['draft_read', 'draft_discard', 'draft_read_history']);
    assert.equal(page.draftReviewRetirements.length, history.ok ? 1 : 0);
    assert.equal(page.draftRecords[0], record);
  }
});

test('staging cleanup resumes only after a verified retirement and with a current workspace', async () => {
  const record = fixture();
  let suspendDuringRead = true;
  const { page, reads } = harness(cmd => {
    if (cmd.action === 'draft_read') return { ok: true, drafts: [record] };
    if (cmd.action === 'draft_discard') return { ok: false, effect: 'committed' };
    if (cmd.action === 'draft_read_history') return { ok: true, drafts: [retired(record, true)] };
    if (cmd.action === 'import_list') {
      if (suspendDuringRead) page.foreground = false;
      return { ok: true, imports: [{ phase: 'ready' }] };
    }
    assert.equal(cmd.action, 'import_reconcile');
    assert.equal(cmd.id, 'card-1');
    assert.equal(cmd.draft_id, 'draft-1');
    return { ok: true, imports: [] };
  });
  page.draftReview = record;
  await page.retireReviewedDraft(record, page.libraryScope);
  const attempt = page.pendingReviewRetirement(record);
  await page.inspectReviewedDraftRetirement(attempt);
  assert.deepEqual(reads.map(cmd => cmd.action), ['draft_read', 'draft_discard', 'draft_read_history', 'import_list']);
  assert.equal(page.draftReviewRetirements.length, 1);
  page.foreground = true;
  suspendDuringRead = false;
  await page.inspectReviewedDraftRetirement(attempt);
  assert.deepEqual(reads.slice(4).map(cmd => cmd.action), ['draft_read_history', 'import_list', 'import_reconcile']);
  assert.equal(page.draftReviewRetirements.length, 0);
});
