'use strict';
// Index sort actions and CardOrderPreferences with an in-memory ArkData store.
// Query results and drag hit testing are injected, so no native UI is required.
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const { member, source, deferred, settle } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function load(code, context = {}) {
  const result = ts.transpileModule(code, { reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  assert.deepEqual(result.diagnostics.filter(d => d.category === ts.DiagnosticCategory.Error), []);
  const exports = {};
  vm.runInNewContext(result.outputText, { exports, Error, ...context });
  return exports;
}
const model = name => fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/model/' + name + '.ets'), 'utf8');
const catalog = load(model('WorkspaceCatalog'));
const { QueryConditions } = load(model('QueryCoordinator'));
const order = load(model('CardOrder'), { require(name) { assert.equal(name, './WorkspaceCatalog'); return catalog; } });
const drag = source.match(/^class CardDrag \{[\s\S]*?^\}/m)?.[0];
assert.ok(drag);
const methods = ['canChangeCard', 'canSelectSort', 'canOrderCards', 'localizedSort', 'sortLabel', 'menuItem',
  'cardSortItems', 'selectCardSort', 'pageCards', 'visibleCards', 'cardViewToken', 'updateWorkspaceCards',
  'workspaceQueryPending', 'workspaceConditionsChanged', 'acceptWorkspaceQuery',
  'moveCard', 'canNudge', 'nudgeCard', 'beginCardDrag', 'ownsCardDrag',
  'matchingCardDrag', 'dropWorkspace', 'endCardDrag', 'leaveWorkspaceDrag', 'showCardInsertion', 'stopCardDragScroll'];
const { SortPage } = load(drag + '\nexport class SortPage {\n' + member('cardOrder', true) + '\n' +
  methods.map(name => member(name)).join('\n') + '\n}', {
  ...order, QueryConditions, util: { generateRandomUUID: () => 'local' }, DragResult: { DRAG_SUCCESSFUL: true, DRAG_FAILED: false }
});
const overview = order.cardOrderPage('概览'), projects = order.cardOrderPage('进行中');
function page(patch = {}) {
  const store = {
    raw: '', writes: 0, getSync() { return this.raw; }, putSync(key, value) { this.raw = value; },
    async put(key, value) { this.writes++; this.putSync(key, value); }, async flush() {}
  };
  let rows;
  const view = Object.assign(new SortPage(), {
    pageAlive: true, foreground: true, ready: true, builtinWritable: true, pending: '', orderStore: store,
    libraryScope: 'library-abc123', section: '概览', sort: '标题', filter: '全部', search: '', orderRevision: 0,
    queryPhase: 'ready', queryRefreshing: false, contentGeneration: 1, cardDragTimer: -1, queryIds: ['a', 'b'],
    cards: ['a', 'hidden', 'b'].map(id => ({ id, source: id + '-v1', category: '进行中' })),
    settingsSurfaceVisible: () => false, t: value => value,
    workspaceInsertion: () => ({ target: 'b', side: 'after' }), dragBounds: () => undefined,
    workspaceCards: {
      replace(section, items) { rows = items; }, totalCount: () => rows.length,
      indexOf: (section, id) => rows.findIndex(item => item.id === id), getData: index => ({ card: rows[index] })
    },
    ...patch
  });
  // Node lacks @Watch. Route sort changes through the real watcher, returning
  // the fixture's query state so the drag token follows both selection and rollback.
  let sort = view.sort;
  view.querySorts = [];
  view.queries = {
    select(conditions) {
      view.querySorts.push(conditions.sort);
      view.acceptWorkspaceQuery({ phase: view.queryPhase, refreshing: view.queryRefreshing, ids: view.queryIds });
    },
    invalidate() {}
  };
  view.keyboardMenuAnchor = '';
  view.queryNeedsRestore = view.queryPhase === 'loading';
  Object.defineProperty(view, 'sort', { get: () => sort, set(value) {
    if (sort !== value) { sort = value; view.workspaceConditionsChanged(); }
  } });
  view.updateWorkspaceCards();
  return view;
}
function drop(view, extraInfo) {
  let result;
  view.dropWorkspace({ getWindowX: () => 5, getWindowY: () => 5, setResult(value) { result = value; } },
    JSON.stringify({ extraInfo }));
  return result;
}

test('drag and nudge reorder visible slots on one page while keeping the shared title sort', async () => {
  const view = page(), a = view.cards[0];
  assert.equal(drop(view, view.beginCardDrag(a).extraInfo), true);
  await settle();
  assert.deepEqual(JSON.parse(view.orderStore.raw).orders[overview], ['b', 'hidden', 'a']);
  assert.equal(view.sortLabel(), '自定义顺序');
  assert.equal(view.sort, '标题');
  assert.deepEqual(view.querySorts, []);
  view.nudgeCard(a, -1);
  await settle();
  assert.deepEqual(JSON.parse(view.orderStore.raw).orders[overview], ['a', 'hidden', 'b']);
  view.section = '进行中';
  view.updateWorkspaceCards();
  assert.equal(view.sortLabel(), '标题');
  await view.selectCardSort('自定义顺序');
  assert.equal(view.sort, '默认顺序');
  assert.equal(view.cardOrder.manual(projects), true);
  await view.selectCardSort('收藏优先');
  assert.equal(view.sortLabel(), '收藏优先');
  assert.equal(view.cardOrder.manual(projects), false);
  assert.equal(view.cardOrder.manual(overview), true);
});

test('empty, pending, failed and read-only queries allow personal choices without moving cards', async () => {
  for (const state of [{ queryPhase: 'idle' }, { queryPhase: 'loading' }, { queryPhase: 'failed' },
    { queryRefreshing: true }, { builtinWritable: false }, { searchComposing: true }, { queryIds: [], cards: [] }]) {
    const view = page(state);
    assert.ok(view.cardSortItems().every(item => item.enabled));
    if (view.cards.length) {
      assert.equal(view.beginCardDrag(view.cards[0]).extraInfo, undefined);
      assert.equal(view.canNudge(view.cards[0], 1), false);
    }
    view.cardSortItems()[0].action();
    await settle();
    assert.deepEqual(JSON.parse(view.orderStore.raw).manual, [overview]);
    assert.equal(view.sortLabel(), '自定义顺序');
    view.cardSortItems().find(item => item.value === '标题排序').action();
    await settle();
    assert.equal(view.sortLabel(), '标题');
    assert.deepEqual(JSON.parse(view.orderStore.raw).manual, []);
  }
});

test('stale actions cannot change another section or library, and trash has no manual order', async () => {
  for (const patch of [{ section: '进行中' }, { libraryScope: 'library-xyz123' }, { busy: true },
    { pageAlive: false }, { foreground: false }, { pending: 'save' }, { detailId: 'a' }, { editorOpen: true },
    { draftsOpen: true }, { settingsSurfaceVisible: () => true }]) {
    const view = page(), [custom] = view.cardSortItems();
    Object.assign(view, patch);
    custom.action();
    await settle();
    assert.equal(view.orderStore.writes, 0);
    assert.equal(view.sort, '标题');
  }
  const trash = page({ section: '回收站' });
  assert.equal(trash.cardSortItems()[0].enabled, false);
  await trash.selectCardSort('自定义顺序');
  assert.equal(trash.sort, '标题');
  await trash.selectCardSort('收藏优先');
  assert.equal(trash.sort, '收藏优先');
  assert.equal(trash.orderStore.writes, 0);
});

test('an obsolete drag cannot commit after query, content or edit state changes', async () => {
  for (const patch of [{ search: 'next' }, { queryIds: ['b', 'a'] }, { contentGeneration: 2 },
    { queryRefreshing: true }, { dirty: true }, { pending: 'save' }, { draftRetirementUnknown: true }]) {
    const view = page(), drag = view.beginCardDrag(view.cards[0]);
    Object.assign(view, patch);
    assert.equal(drop(view, drag.extraInfo), false);
    await settle();
    assert.equal(view.orderStore.writes, 0);
    assert.equal(view.sortLabel(), '标题');
  }
});

test('preference restore and unfinished writes lock selection, then failed changes roll back', async () => {
  const view = page();
  const restoring = view.cardOrder.restore();
  assert.equal(view.canSelectSort(), false);
  await restoring;
  const flush = deferred();
  view.orderStore.flush = () => flush.promise;
  const pending = view.selectCardSort('自定义顺序');
  assert.equal(view.sortLabel(), '自定义顺序');
  assert.equal(view.canSelectSort(), false);
  await view.selectCardSort('收藏优先');
  assert.equal(view.orderStore.writes, 1);
  flush.reject(new Error('flush failed'));
  await pending;
  assert.equal(view.sortLabel(), '标题');
  assert.deepEqual(view.querySorts, ['最近添加', '标题排序']);
  assert.equal(view.orderStore.raw, '');
  assert.match(view.message, /卡片顺序未能保存/);
  assert.equal(view.canSelectSort(), true);
  await view.moveCard(view.cards[0], 'b', true, view.cardViewToken(), view.cardOrder.revision);
  assert.equal(view.orderStore.writes, 2);
  assert.equal(view.orderStore.raw, '');
  assert.equal(view.sortLabel(), '标题');
  assert.deepEqual(Array.from(view.visibleCards(), item => item.id), ['a', 'b']);
});

test('a late write failure does not roll back the newly active page or library', async () => {
  for (const patch of [{ section: '进行中' }, { libraryScope: 'library-xyz123' }]) {
    const view = page(), flush = deferred();
    view.orderStore.flush = () => flush.promise;
    const saving = view.selectCardSort('自定义顺序');
    Object.assign(view, patch, { sort: '收藏优先' });
    flush.reject(new Error('flush failed'));
    await saving;
    assert.equal(view.sortLabel(), '收藏优先');
    assert.equal(view.orderStore.raw, '');
  }
});
