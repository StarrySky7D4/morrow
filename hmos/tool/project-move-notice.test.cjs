'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { actualMethod, harness, plain, settle, source } = require('./index-business-test-harness.cjs');
const methods = ['clearProjectMove', 'confirmProjectMove', 'projectMoveCurrent', 'projectMoveVisible', 'viewMovedProject']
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
    projectNoticeTimer: -1, workbenchMenuOpen: () => false, navigate: page => routes.push(page) });
  h.setIntercept((wire, cmd, route) => {
    if (cmd.action !== 'category') return route();
    sent.push(wire);
    const after = { ...card, source: card.source + 'ab', category: '进行中', stage: '计划中', revision: '8' };
    return { ok: true, error: '', effect: 'committed', receipt_revision: '8', cards: [after], ...change(after, sent.length) };
  });
  return { p, timers, routes, sent, advance: n => { clock += n; },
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
