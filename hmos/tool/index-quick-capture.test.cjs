'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const { harness, deferred, settle } = require('./index-business-test-harness.cjs');

function workbench(t, section, options = {}) {
  const h = harness(options);
  t.after(() => h.dispose());
  h.draft.dispose();
  h.enableActualLifecycle();
  Object.assign(h.page, {
    editorOpen: false, editorDraft: undefined, editorViewVisible: false, editorViewRevoked: true,
    section, filter: '有待办', search: 'old query', sort: '标题', libraryScope: 'library-a', capture: '', captureComposing: false,
    captureEpoch: 0, quickCapturePhase: '', settingsOpen: false, musicView: { lyricsOpen: false },
    loadImports: async () => true
  });
  delete h.page.inputReadyFor;
  return h;
}

function requests(h, action) {
  return h.nativeCalls.map(wire => JSON.parse(wire)).filter(request => request.action === action);
}

function mountedCreation(h, proposal) {
  const page = h.page;
  assert.equal(page.newCard(undefined, proposal, proposal ? 'Reviewed proposal' : ''), true);
  page.editorLeaseMounted(page.editorViewOwner);
  if (!proposal) h.adopt('title', 'A brand new card');
}

test('confirmed creation from the editor or a reviewed Codex proposal clears only the opening search and filter', async t => {
  for (const proposal of [undefined, { body: 'A proposed note', todos: [] }]) {
    const h = workbench(t, '进行中'), page = h.page;
    page.filter = '已完成';
    page.captureChanged('Separate quick note');
    mountedCreation(h, proposal);
    const issued = deferred(), receipt = deferred();
    h.setIntercept(async (wire, request, route) => {
      if (request.action === 'editor_intent_close') { issued.resolve(); await receipt.promise; }
      return route();
    });
    const before = Date.now();
    const saving = page.save();
    await issued.promise;
    assert.equal(page.search, 'old query');
    assert.equal(page.filter, '已完成');
    receipt.resolve();
    await saving;
    assert.equal(requests(h, 'editor_save').length, 1);
    const created = JSON.parse(requests(h, 'editor_save')[0].editor_save.request_json).business.created_at_unix_ms;
    assert.match(created, /^[1-9][0-9]+$/);
    assert.ok(Number(created) >= before && Number(created) <= Date.now());
    assert.equal(page.businessSession.phase, 'closed', page.message);
    assert.equal(page.editorOpen, false);
    assert.equal(page.search, '');
    assert.equal(page.filter, '全部');
    assert.equal(page.section, '进行中');
    assert.equal(page.sort, '标题');
    assert.equal(page.capture, 'Separate quick note');
    assert.equal(page.creationQuery, undefined);
  }
});

test('a failed title check and an uncertain new-card save keep the opening search and filter intact', async t => {
  const h = workbench(t, '概览'), page = h.page;
  assert.equal(page.newCard(), true);
  page.editorLeaseMounted(page.editorViewOwner);
  await page.save();
  assert.equal(requests(h, 'editor_save').length, 0);
  assert.equal(page.filter, '有待办');
  assert.equal(page.search, 'old query');
  h.adopt('title', 'Pending save');
  h.setIntercept((wire, request, route) => request.action === 'editor_save'
    ? { ok: false, error: 'missing reply', effect: 'unknown', receipt_revision: '' } : route());
  await page.save();
  assert.equal(page.businessSession.businessUnknown, true);
  assert.equal(page.editorOpen, true);
  assert.equal(page.search, 'old query');
  assert.equal(page.filter, '有待办');
});

test('new-card completion preserves a newer search, composition, changed filter, navigation or library', async t => {
  for (const change of ['search', 'compose', 'filter', 'section', 'library']) {
    const h = workbench(t, '概览'), page = h.page;
    mountedCreation(h);
    h.setIntercept((wire, request, route) => {
      if (request.action === 'editor_save') {
        if (change === 'search') {
          page.workspaceSearchChanged('another query');
          page.workspaceSearchChanged('old query');
        } else if (change === 'compose') {
          page.workspaceSearchChanged('old query', { value: 'xiang', offset: 0 });
        } else if (change === 'library') {
          page.libraryScope = 'library-b';
        } else {
          const original = page[change];
          page[change] = change === 'filter' ? '含附件' : '灵感';
          page.workspaceSelectionChanged();
          page[change] = original;
          page.workspaceSelectionChanged();
        }
      }
      return route();
    });
    await page.save();
    assert.equal(page.businessSession.phase, 'closed', page.message);
    assert.equal(page.filter, '有待办', change);
    assert.equal(page.search, 'old query', change);
    if (change === 'compose') assert.equal(page.searchComposing, true);
  }
});

test('returning through the draft journal and editing existing cards do not reset a workspace query', async t => {
  const h = workbench(t, '概览'), page = h.page;
  mountedCreation(h);
  const draft = page.editorDraft;
  await page.keepDraftAndClose();
  assert.equal(page.editorOpen, false);
  assert.equal(page.filter, '有待办');
  assert.equal(page.search, 'old query');
  page.restoreDraft(JSON.parse(JSON.stringify(draft.confirmed)));
  page.editorLeaseMounted(page.editorViewOwner);
  await page.save();
  assert.equal(page.businessSession.phase, 'closed', page.message);
  assert.equal(page.filter, '有待办');
  assert.equal(page.search, 'old query');

  const edit = harness({ mode: 'edit' });
  t.after(() => edit.dispose());
  edit.enableActualLifecycle();
  Object.assign(edit.page, { section: '概览', filter: '含附件', search: 'same card' });
  await edit.page.save();
  assert.equal(edit.page.businessSession.phase, 'closed', edit.page.message);
  assert.ok(!Object.hasOwn(JSON.parse(requests(edit, 'editor_save')[0].editor_save.request_json).business, 'created_at_unix_ms'));
  assert.equal(edit.page.search, 'same card');
  assert.equal(edit.page.filter, '含附件');
});

async function mountedCapture(h, input) {
  h.page.captureChanged(input);
  const running = h.page.captureIdea();
  await settle();
  assert.equal(h.page.quickCapturePhase, 'saving');
  assert.equal(h.page.editorViewRevoked, true);
  assert.equal(h.page.editorTitleFocusOwner, '');
  assert.equal(requests(h, 'editor_intent_prepare').length, 0);
  h.page.editorLeaseMounted(h.page.editorViewOwner);
  return { running };
}

test('read-only workbench preserves quick input and cannot allocate a new card or commit a draft', async t => {
  const h = workbench(t, '概览');
  h.page.captureChanged('未保存的念头');
  h.page.builtinWritable = false;
  assert.equal(h.page.canCaptureIdea(), false);
  await h.page.captureIdea();
  assert.equal(h.page.newCard(), false);
  assert.equal(h.page.editorOpen, false);
  await h.page.save();
  assert.match(h.page.message, /工作台插件/);
  assert.equal(h.page.capture, '未保存的念头');
  assert.equal(requests(h, 'draft_save').length, 0);
  assert.equal(requests(h, 'editor_intent_prepare').length, 0);
  h.page.builtinWritable = true;
  assert.equal(h.page.canCaptureIdea(), true);
});

test('quick capture validates committed input before allocating a draft', async t => {
  const h = workbench(t, '概览');
  h.page.captureChanged('   ');
  await h.page.captureIdea();
  h.page.captureChanged('候选', { value: '未上屏', offset: 0 });
  await h.page.captureIdea();
  assert.equal(h.events.filter(e => e.kind === 'field').length, 0);
  h.page.captureChanged('字'.repeat(61));
  await h.page.captureIdea();
  assert.equal(h.page.capture.length, 61);
  assert.match(h.page.message, /60/);
  assert.equal(h.page.editorOpen, false);
  assert.equal(requests(h, 'draft_save').length, 0);
});

test('late validation does not consume an edited-away-and-back input', async t => {
  const pendingCheck = deferred();
  const h = workbench(t, '概览', { fieldIntercept: () => pendingCheck.promise });
  h.page.captureChanged('同一段文字');
  const original = h.page.captureIdea();
  h.page.captureChanged('重新输入');
  h.page.captureChanged('同一段文字');
  pendingCheck.resolve();
  await original;
  assert.equal(h.page.editorOpen, false);
  assert.equal(h.page.capture, '同一段文字');
  assert.equal(requests(h, 'draft_save').length, 0);
});

test('quick capture directly saves a project through the original draft and intent close', async t => {
  const h = workbench(t, '进行中');
  const { running } = await mountedCapture(h, '  项目 🧪  ');
  await h.page.captureIdea();
  await running;
  const publication = requests(h, 'draft_save');
  assert.equal(publication.length, 1);
  assert.equal(publication[0].draft.values.title.text, '项目 🧪');
  assert.equal(publication[0].draft.values.description.text, '从一个小小的念头开始。');
  assert.equal(publication[0].draft.values.category, '进行中');
  assert.equal(publication[0].draft.values.stage, '推进中');
  assert.equal(publication[0].draft.values.todos.text, '');
  assert.equal(requests(h, 'editor_save').length, 1);
  assert.equal(JSON.parse(requests(h, 'editor_save')[0].editor_save.request_json).business.color, 0xff9d87d4);
  assert.match(JSON.parse(requests(h, 'editor_save')[0].editor_save.request_json).business.created_at_unix_ms, /^[1-9][0-9]+$/);
  assert.equal(requests(h, 'editor_intent_close').length, 1);
  assert.equal(h.page.editorOpen, false);
  assert.equal(h.page.capture, '');
  assert.equal(h.page.search, '');
  assert.equal(h.page.filter, '全部');
  assert.equal(h.page.message, '');
});

test('a confirmed quick capture still reports a failed workspace read without resubmitting the save', async t => {
  const h = workbench(t, '概览');
  h.setIntercept((_, command, run) => {
    if (command.action === 'list' && command.id) {
      return { ok: false, effect: 'not_committed', error: 'controlled read failure', cards: [] };
    }
    return run();
  });
  const { running } = await mountedCapture(h, '保留已提交的记录');
  await running;
  assert.equal(requests(h, 'editor_save').length, 1);
  assert.equal(requests(h, 'editor_intent_close').length, 1);
  assert.equal(requests(h, 'list').filter(command => command.id).length, 1);
  assert.equal(h.page.editorOpen, false);
  assert.equal(h.page.capture, '');
  assert.match(h.page.message, /已确认的保存保持成立，列表刷新失败/);
});

test('the new-card category selector preserves experiment input and writes the Flutter draft stage', async t => {
  const h = workbench(t, '进行中'), page = h.page;
  page.locale = 'en';
  assert.equal(page.newCard(), true);
  const owner = page.editorViewOwner;
  page.editorLeaseMounted(owner);
  assert.deepEqual(Array.from(page.categoryOptions(), option => option.value), ['Inbox', 'Projects', 'Lab']);
  assert.equal(page.editorDraft.current.category, '进行中');
  assert.equal(page.editorDraft.current.stage, '推进中');
  page.chooseDraftCategory('previous-editor', 2);
  page.chooseDraftCategory(owner, 9);
  assert.equal(page.editorDraft.current.category, '进行中');
  page.chooseDraftCategory(owner, 2);
  assert.equal(page.editorDraft.current.stage, '待验证');
  h.adopt('hypothesis', 'Test hypothesis 🧪');
  h.adopt('conclusion', 'An observation');
  page.leaseFocusChanged(owner, 'hypothesis', true);
  page.chooseDraftCategory('previous-editor', 1);
  assert.equal(page.lastDraftField, 'hypothesis');
  assert.equal(page.editorFieldFocused(owner, 'hypothesis'), true);
  page.chooseDraftCategory(owner, 1);
  assert.equal(page.lastDraftField, 'description');
  assert.equal(page.editorFieldFocused(owner, 'hypothesis'), false);
  assert.equal(page.draftFocusedFields.size, 0);
  assert.equal(page.editorDraft.current.stage, '推进中');
  assert.equal(await page.flushDraft(), true);
  const values = requests(h, 'draft_save').at(-1).draft.values;
  assert.equal(values.category, '进行中');
  assert.equal(values.stage, '推进中');
  assert.equal(values.hypothesis.text, 'Test hypothesis 🧪');
  assert.equal(values.conclusion.text, 'An observation');
});

test('leaving Lab keeps the paste target when the field stays visible', t => {
  const h = workbench(t, '实验'), page = h.page;
  assert.equal(page.newCard(), true);
  const owner = page.editorViewOwner;
  page.editorLeaseMounted(owner);
  for (const name of ['title', 'description', 'todos']) {
    page.chooseDraftCategory(owner, 2);
    page.focusDraftField(name);
    page.chooseDraftCategory(owner, 0);
    assert.equal(page.lastDraftField, name);
    assert.deepEqual([...page.draftFocusedFields], [name]);
  }
});

test('restored new-card drafts preserve whether they started in Favorites', async t => {
  for (const [startedIn, reopenedIn, favorite] of [['收藏', '概览', true], ['概览', '收藏', undefined]]) {
    const h = workbench(t, startedIn), page = h.page;
    assert.equal(page.newCard(), true);
    assert.equal(page.editorTitleFocusOwner, page.editorViewOwner);
    page.editorLeaseMounted(page.editorViewOwner);
    h.adopt('title', 'Keep the original creation intent');
    const writer = page.editorDraft;
    await page.keepDraftAndClose();
    assert.equal(page.editorOpen, false);
    assert.equal(requests(h, 'draft_save').length, 1);
    assert.equal(requests(h, 'draft_save')[0].draft.values.initial_favorite, favorite);

    page.section = reopenedIn;
    page.restoreDraft(JSON.parse(JSON.stringify(writer.confirmed)));
    assert.equal(page.editorTitleFocusOwner, '');
    page.editorLeaseMounted(page.editorViewOwner);
    assert.equal(page.editorDraft.current.initial_favorite, favorite);
    await page.save();
    const saved = requests(h, 'editor_save');
    assert.equal(saved.length, 1, page.message);
    assert.equal(JSON.parse(saved[0].editor_save.request_json).business.favorite, favorite);
    assert.equal(JSON.parse(saved[0].editor_save.request_json).business.color, 0xff9d87d4);
    assert.equal(page.businessSession.confirmed.historical_card.favorite, favorite ?? false);
    assert.equal(requests(h, 'draft_save').length, 1);
  }
});

test('translated stage choices dispatch the canonical stage and keep the original card revision', t => {
  const h = workbench(t, '进行中'), page = h.page;
  page.locale = 'en';
  const card = { id: 'localized-stage-card', source: 'source-1', category: '进行中', stage: '计划中', deleted: false };
  page.cards = [card];
  const submitted = [];
  page.submit = command => submitted.push(command);
  assert.deepEqual(Array.from(page.stageOptions(card.category), option => option.value), ['Planned', 'In progress', 'Completed']);
  const menu = page.cardStageItems(card);
  assert.deepEqual(Array.from(menu, item => item.value), ['Planned', 'In progress', 'Completed']);
  assert.ok(menu.every(item => item.enabled));
  menu[0].action();
  page.chooseCardStage(card, -1);
  menu[1].action();
  assert.equal(submitted.length, 1);
  assert.equal(submitted[0].stage, '推进中');
  assert.equal(submitted[0].source, card.source);
  page.cards = [{ ...card, source: 'source-2' }];
  menu[2].action();
  assert.equal(submitted.length, 1);
});

test('uncertain favorite save retains its original request and opens its existing draft for review', async t => {
  const h = workbench(t, '收藏');
  h.setIntercept((wire, request, route) => request.action === 'editor_save'
    ? { ok: false, error: 'simulated missing result', effect: 'unknown', receipt_revision: '' }
    : route());
  const { running } = await mountedCapture(h, '保留这条记录');
  await running;
  const submitted = JSON.parse(requests(h, 'editor_save')[0].editor_save.request_json);
  assert.equal(requests(h, 'draft_save')[0].draft.values.initial_favorite, true);
  assert.equal(submitted.business.favorite, true);
  assert.equal(submitted.business.category, '灵感');
  assert.equal(h.page.quickCapturePhase, '');
  assert.equal(h.page.editorOpen, true);
  assert.equal(h.page.editorDraft.confirmed.values.title.text, '保留这条记录');
  assert.equal(h.page.capture, '保留这条记录');
  assert.equal(h.page.search, 'old query');
  assert.equal(h.page.businessSession.businessUnknown, true);
  await h.page.captureIdea();
  assert.equal(requests(h, 'editor_save').length, 1);
  assert.equal(requests(h, 'editor_intent_close').length, 0);
});

test('a confirmed favorite save preserves newer quick-input and search edits', async t => {
  const h = workbench(t, '收藏');
  const issued = deferred();
  const receipt = deferred();
  h.setIntercept(async (wire, request, route) => {
    if (request.action === 'editor_save') { issued.resolve(); await receipt.promise; }
    return route();
  });
  const { running } = await mountedCapture(h, '原始内容');
  await issued.promise;
  h.page.captureChanged('下一条内容');
  h.page.search = 'new query';
  receipt.resolve();
  await running;
  assert.equal(h.page.editorOpen, false);
  assert.equal(h.page.businessSession.confirmed.historical_card.favorite, true);
  assert.equal(h.page.businessSession.confirmed.revision, '1');
  assert.equal(h.page.capture, '下一条内容');
  assert.equal(h.page.search, 'new query');
  assert.equal(h.page.filter, '有待办');
});
