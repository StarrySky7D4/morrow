'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const { harness, deferred, plain, source } = require('./index-business-test-harness.cjs');

function editor(t, existing = false) {
  const h = harness(existing ? { mode: 'edit' } : {});
  t.after(() => h.dispose());
  const p = h.page;
  Object.assign(p, { libraryScope: 'lib', section: '概览', draftListEpoch: 0, settingsOpen: false,
    captureEpoch: 0, quickCapturePhase: '', loadImports: async () => true });
  delete p.loadDrafts;
  if (!existing) {
    h.draft.dispose();
    Object.assign(p, { editorOpen: false, editorDraft: undefined, editorViewVisible: false, editorViewRevoked: true });
    assert.equal(p.newCard(), true);
    p.editorLeaseMounted(p.editorViewOwner);
  }
  const writer = p.editorDraft;
  let closing;
  const keep = p.keepDraftAndClose.bind(p);
  p.keepDraftAndClose = (...args) => (closing = keep(...args));
  h.setIntercept(async (_wire, request, route) => request.action === 'draft_list' ?
    { ok: true, error: '', drafts: writer.confirmed ? [plain(writer.confirmed)] : [] } : route());
  return { ...h, p, writer,
    close(announce = false) { p.closeEditor(announce); return closing; },
    writes: () => h.nativeCalls.map(w => JSON.parse(w)).filter(r => r.action === 'draft_save') };
}

test('dialog close journals an empty new card exactly once without announcing an explicit Keep', async t => {
  const { p, writer, writes, close } = editor(t);
  await close();
  assert.equal(p.editorOpen, false);
  assert.equal(p.message, '');
  assert.equal(writes().length, 1);
  assert.equal(writer.confirmed.values.title.text, '');
  assert.equal(writer.confirmed.scope.source_kind, 1);
  assert.equal(p.draftRecords[0].scope.draft_id, writer.confirmed.scope.draft_id);
  assert.ok(writer.disposed);
});

test('explicit Keep confirms only a durable draft and a normal close retains later edits', async t => {
  assert.match(source, /id\('editor-keep-draft'\)[^\n]*this\.closeEditor\(true\)/);
  for (const announce of [false, true]) {
    const { p, writer, writes, close, adopt } = editor(t);
    adopt('title', 'First edit');
    await writer.flush();
    const revoke = p.revokeEditorView;
    p.revokeEditorView = async draft => {
      const next = draft.current;
      next.description.text = 'Last input before detachment';
      draft.update(next);
      return revoke(draft);
    };
    await close(announce);
    assert.equal(p.editorOpen, false);
    assert.equal(p.message, announce ? '草稿已保留' : '');
    assert.equal(writes().length, 2);
    assert.equal(p.draftRecords[0].values.description.text, 'Last input before detachment');
    assert.equal(p.draftRecords[0].values.title.text, 'First edit');
  }
});

test('unchanged existing card has no publication to acknowledge even after explicit Keep', async t => {
  const { p, writes, close, writer } = editor(t, true);
  assert.equal(writer.confirmed, undefined);
  await close(true);
  assert.equal(p.editorOpen, false);
  assert.equal(p.message, '');
  assert.equal(writes().length, 0);
});

test('unknown save retains the frozen request and blocks dismissal without replay', async t => {
  const h = editor(t);
  h.setIntercept(async (_, req, route) => req.action === 'draft_save' ?
    { ok: false, error: 'uncertain', effect: 'unknown' } : route());
  await h.close();
  const pending = h.writer.pending;
  assert.ok(h.writer.unknown && pending);
  assert.ok(h.p.editorOpen);
  assert.match(h.p.message, /最新输入尚未保留/);
  await h.close(true);
  assert.equal(h.writer.pending, pending);
  assert.equal(h.writes().length, 1);
  assert.ok(h.p.editorOpen);
});

test('a list failure cannot claim an unused existing editor was saved', async t => {
  const h = editor(t, true);
  h.setIntercept(async (_, req, route) => req.action === 'draft_list' ? { ok: false, error: 'offline' } : route());
  await h.close(true);
  assert.equal(h.p.message, '草稿列表未能刷新。');
  assert.equal(h.writes().length, 0);
});

test('stale reads cannot replace newer drafts or report errors into another visit', async t => {
  for (const change of ['library', 'visit', 'publish', 'next read', 'disposed']) {
    const h = editor(t), started = deferred(), answer = deferred();
    const p = h.p;
    let first = true;
    h.setIntercept(async (_, req, route) => {
      if (req.action !== 'draft_list') return route();
      if (!first) return { ok: true, drafts: ['new'], error: '' };
      first = false;
      started.resolve();
      return answer.promise;
    });
    const closing = h.close();
    await started.promise;
    assert.equal(p.editorOpen, false);
    let newer;
    if (change === 'library') p.libraryScope = 'other';
    if (change === 'visit') {
      p.editorViewOwner = 'replacement'; p.editorDraft = { disposed: true };
      p.editorOpen = true; p.draftWorking = true;
    }
    if (change === 'publish') p.draftRecords = ['new'];
    if (change === 'next read') newer = p.loadDrafts();
    if (change === 'disposed') p.pageAlive = false;
    answer.resolve(change === 'next read' || change === 'disposed' ?
      { ok: false, error: 'late' } : { ok: true, error: '', drafts: ['stale'] });
    await closing;
    await newer;
    assert.equal(p.message, '');
    assert.ok(!p.draftRecords.includes('stale'));
    if (change === 'next read' || change === 'publish') assert.equal(p.draftRecords[0], 'new');
    if (change === 'visit') assert.equal(p.draftWorking, true);
  }
});
