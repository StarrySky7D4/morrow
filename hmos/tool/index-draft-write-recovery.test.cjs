'use strict';
// Exercise the page, editor coordinator and Workbench queue. The receiver controls where the reply is lost.
const assert = require('node:assert/strict');
const { test } = require('node:test');
const { harness, assertSourceUnchanged, plain, deferred, source } = require('./index-business-test-harness.cjs');

async function lost(t, committed) {
  const h = harness({ mode: 'edit' });
  t.after(() => { assertSourceUnchanged(); h.dispose(); });
  const p = h.page, owner = p.editorViewOwner;
  delete p.draftChanged;
  Object.assign(p, { draftRecords: [], refreshEditorAssets() {}, updateInlineImages() {} });
  let first = true, receipt, pending;
  h.setIntercept((wire, command, route) => {
    if (command.action === 'draft_save' && first) {
      first = false;
      pending = wire;
      if (committed) receipt = plain(route());
      throw Error('transport interrupted');
    }
    if (command.action === 'draft_inspect_write') {
      assert.deepEqual(command, { ...JSON.parse(pending), action: 'draft_inspect_write' });
      return { ok: true, effect: 'not_committed', drafts: receipt?.drafts || [] };
    }
    assert.equal(wire, pending);
    return route();
  });
  h.adopt('description', 'original request');
  await assert.rejects(h.draft.flush());
  p.draftChanged();
  assert.equal(p.pendingDraftWrite, pending);
  assert.ok(h.draft.unknown);
  assert.equal(h.draft.pending, pending);
  assert.equal(p.canRecoverDraftWrite(owner, pending), true);
  return { h, p, owner, pending, actions: () => h.nativeCalls.map(w => JSON.parse(w).action) };
}

test('check confirms a lost successful reply without reissuing, flushing later text, or saving the card', async t => {
  const { h, p, owner, pending, actions } = await lost(t, true);
  h.adopt('description', 'new input');
  await p.recoverDraftWrite('check', owner, pending);
  assert.equal(h.draft.unknown, false);
  assert.equal(p.pendingDraftWrite, undefined);
  assert.equal(h.draft.confirmed.values.description.text, 'original request');
  assert.equal(h.draft.current.description.text, 'new input');
  assert.ok(h.draft.dirty);
  await p.recoverDraftWrite('retry', owner, pending);
  assert.deepEqual(actions(), ['draft_save', 'draft_inspect_write']);
  assert.equal(p.draftWorking, false);
});

test('absence leaves the frozen request available exclusively for explicit retry', async t => {
  const { h, p, owner, pending, actions } = await lost(t, false);
  await p.recoverDraftWrite('check', owner, pending);
  assert.equal(p.draftStatus, '尚未确认原草稿，未重试写入。');
  assert.equal(p.pendingDraftWrite, pending);
  assert.equal(h.draft.pending, pending);
  assert.ok(h.draft.unknown);
  assert.deepEqual(actions(), ['draft_save', 'draft_inspect_write']);
  await p.recoverDraftWrite('retry', owner, pending);
  assert.deepEqual(actions(), ['draft_save', 'draft_inspect_write', 'draft_save']);
  assert.equal(h.nativeCalls.at(-1), pending);
  assert.equal(h.draft.unknown, false);
  assert.equal(p.pendingDraftWrite, undefined);
});

test('ArkUI recovery controls and submission guards observe the pending request even when status text stays mounted', () => {
  assert.match(source, /@State private pendingDraftWrite: string \| undefined/);
  assert.match(source, /if \(this\.pendingDraftWrite && [^\n]+\{\s*this\.DraftWriteRecovery\(this\.editorViewOwner, this\.pendingDraftWrite\)/);
  for (const action of ['save', 'discardDraft']) {
    const line = source.split('\n').find(text => text.includes('.onClick(() => this.' + action + '())'));
    assert.ok(line?.includes('.enabled(this.pendingDraftWrite === undefined &&'), action);
  }
});

test('a stale control, an overlaid dialog or an inspection in flight cannot issue a replacement write', async t => {
  const { h, p, owner, pending, actions } = await lost(t, false);
  await p.recoverDraftWrite('retry', owner, pending + ' ');
  await p.recoverDraftWrite('retry', owner + '-old', pending);
  for (const flag of ['draftRetiring', 'studioClosing', 'attachmentPreviewOpen', 'attachmentWorking', 'pasteWorking', 'businessWorking']) {
    p[flag] = true;
    await p.recoverDraftWrite('retry', owner, pending);
    p[flag] = false;
  }
  assert.deepEqual(actions(), ['draft_save']);
  const gate = deferred();
  h.setRawIntercept(async () => gate.promise);
  const checking = p.recoverDraftWrite('check', owner, pending);
  assert.ok(p.draftWorking);
  await p.recoverDraftWrite('retry', owner, pending);
  p.editorViewOwner = 'other';
  p.draftStatus = 'replacement';
  gate.resolve();
  await checking;
  assert.equal(p.draftStatus, 'replacement');
  assert.deepEqual(actions(), ['draft_save', 'draft_inspect_write']);
  assert.equal(h.draft.pending, pending);
});
