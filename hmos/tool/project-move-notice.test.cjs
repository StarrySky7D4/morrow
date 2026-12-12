'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { actualMethod, harness, plain, settle, source } = require('./index-business-test-harness.cjs');
const methods = ['clearProjectMove', 'confirmProjectMove', 'projectMoveCurrent', 'projectMoveVisible', 'viewMovedProject',
  'cardMenu', 'cardFavoriteLabel', 'actionItem', 'workspaceQueryPending', 'workspaceSelectionChanged', 'workbenchMenuOpen']
  .map(name => actualMethod(name)).join('\n');
const code = ts.transpileModule('class Page { ' + methods + '\n}\nPage;', {
  reportDiagnostics: true, compilerOptions: { target: ts.ScriptTarget.ES2020 }
});
assert.deepEqual(code.diagnostics.map(d => d.messageText), []);
function setup(t, change = () => ({})) {
  const h = harness({ mode: 'edit' }), p = h.page;
  t.after(() => h.dispose());
  let clock = 5000;
  const timers = [], routes = [], sent = [];
  const Page = vm.runInNewContext(code.outputText, {
    Date: { now: () => clock }, validGeneration: h.m.validGeneration,
    setTimeout: (fn, delay) => timers.push({ fn, delay }), clearTimeout: () => {}
  });
  for (const name of Object.getOwnPropertyNames(Page.prototype)) {
    if (name !== 'constructor') p[name] = Page.prototype[name];
  }
  const card = { ...plain(p.cards[0]), category: '灵感', title: 'Plan', revision: '7' };
  Object.assign(p, { section: '灵感', filter: '全部', search: '', searchComposing: false, cards: [card],
    editorOpen: false, editorDraft: undefined, detailId: '', selected: '', dirty: false, message: '', projectNotice: null,
    projectNoticeTimer: -1, keyboardMenuAnchor: '', navigate: page => routes.push(page),
    workspaceCards: { indexOf: (page, id) => page === p.section && id === card.id ? 0 : -1 },
    canNudge: () => false, canConfigureMaterial: () => false });
  h.setIntercept((wire, cmd, route) => {
    if (cmd.action !== 'category') return route();
    sent.push(wire);
    const after = { ...card, source: card.source + 'ab', category: '进行中', stage: '计划中', revision: '8' };
    return { ok: true, error: '', effect: 'committed', receipt_revision: '8', cards: [after], ...change(after, sent.length) };
  });
  return { p, card, timers, routes, sent, advance: n => { clock += n; },
    async submit() { p.cardAction(card, 'category'); await settle(); await settle(); assert.equal(sent.length, 1); } };
}

test('only an explicit View navigates after a confirmed inbox move, once per operation', async t => {
  const { p, submit, timers, routes } = setup(t);
  await submit();
  const move = p.projectNotice;
  assert.equal(move?.title, 'Plan', p.message);
  assert.equal(timers[0].delay, 4000);
  assert.deepEqual(routes, []);
  p.viewMovedProject(move);
  p.viewMovedProject(move);
  assert.deepEqual(routes, ['进行中']);
  assert.equal(p.projectNotice, null);
  assert.match(source, /id\('workspace-project-view'\)\s+\.onClick\(\(\): void => this\.viewMovedProject\(move\)\)/);
});

function promoteFromMenu(p, card, section, anchor) {
  p.section = section;
  card.favorite = section === '收藏';
  p.keyboardMenuAnchor = anchor + card.id;
  const item = p.cardMenu(card).find(entry => entry.value === '转为项目');
  assert.ok(item?.enabled);
  item.action();
  assert.equal(p.keyboardMenuAnchor, '');
}

test('Overview and Favorites card menus offer View once without changing the current search', async t => {
  for (const [section, anchor] of [['概览', 'workbench-menu:card:'], ['收藏', 'card-context:']]) {
    const { p, card, routes, sent } = setup(t);
    p.search = 'Plan';
    promoteFromMenu(p, card, section, anchor);
    await settle(); await settle();
    assert.equal(sent.length, 1);
    assert.equal(p.section, section);
    assert.deepEqual(routes, []);
    const move = p.projectNotice;
    assert.equal(move?.section, section);
    assert.ok(p.projectMoveVisible(move));
    assert.equal(p.cards[0].favorite, section === '收藏');
    p.keyboardMenuAnchor = 'card-context:' + card.id;
    p.viewMovedProject(move);
    assert.deepEqual(routes, []);
    p.keyboardMenuAnchor = '';
    p.viewMovedProject(move);
    assert.deepEqual(routes, ['进行中']);
    assert.equal(p.search, 'Plan');
  }
});

test('a menu move cannot announce success on a different page or after a new selection', async t => {
  for (const section of ['概览', '收藏']) {
    const { p, card, sent } = setup(t);
    promoteFromMenu(p, card, section, 'card:');
    if (section === '概览') p.section = '灵感';
    else p.workspaceSelectionChanged();
    await settle(); await settle();
    assert.equal(sent.length, 1);
    assert.equal(p.cards[0].category, '进行中');
    assert.equal(p.projectNotice, null);
  }
});

test('a category change in details does not produce a workspace View action', async t => {
  const { p, card, submit } = setup(t);
  p.section = '概览';
  p.detailId = card.id;
  await submit();
  assert.equal(p.projectNotice, null);
});

test('no success for a refusal, conflicting revision, changed category or visible undo', async t => {
  for (const change of [
    () => ({ ok: false, effect: 'not_committed', error: 'conflict' }),
    () => ({ receipt_revision: '9' }), () => ({ effect: 'unknown' }),
    card => ({ cards: [{ ...card, category: '灵感' }] }),
    card => ({ cards: [{ ...card, deleted: true }] })
  ]) {
    const { p, submit } = setup(t, change);
    await submit();
    assert.equal(p.projectNotice, null);
  }
  const state = setup(t);
  state.p.deleteNotice = { title: 'Undo' };
  await state.submit();
  assert.equal(state.p.projectNotice, null);
});

test('a lost response requires explicit replay of the original wire', async t => {
  const { p, submit, sent } = setup(t, (_, n) => n === 1 ? { ok: false, effect: 'unknown', error: 'timeout' } : {});
  await submit();
  assert.equal(p.projectNotice, null);
  await p.retry();
  assert.equal(p.projectNotice?.title, 'Plan', p.message);
  assert.deepEqual(sent, [sent[0], sent[0]]);
});

test('changed workspace, overlays, new cards and expiry invalidate an old View click', async t => {
  const { p, submit, timers, routes, advance } = setup(t);
  await submit();
  const move = p.projectNotice;
  assert.ok(move);
  for (const [name, value] of Object.entries({ workspaceSelectionEpoch: 99, libraryScope: 'other', section: '实验',
    foreground: false, settingsOpen: true, busy: true, message: 'other', pending: 'new', deleteNotice: {}, cards: [] })) {
    const old = p[name]; p[name] = value; p.viewMovedProject(move); p[name] = old;
  }
  advance(4000);
  p.viewMovedProject(move);
  assert.deepEqual(routes, []);
  p.projectNotice = { ...move, operation: 'new' };
  timers[0].fn();
  assert.equal(p.projectNotice.operation, 'new');
});
