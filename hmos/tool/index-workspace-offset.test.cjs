'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member, source } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const layoutFrame = source.match(/^class AfterLayoutFrame extends FrameCallback \{\r?\n[\s\S]*?^\}/m)?.[0];
assert.ok(layoutFrame);
const methods = ['acceptWorkspaceQuery', 'rememberWorkspace', 'restoreWorkspace', 'workspaceHasRestorableLayout',
  'cancelWorkspaceRestore', 'workspaceQueryPending', 'updateWorkspaceCards'].map(name => member(name));
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const dataSource = readFileSync(join(__dirname, '../entry/src/main/ets/model/CardDataSource.ets'), 'utf8');
const compiled = ts.transpileModule(dataSource + '\n' + layoutFrame + '\nexport class WorkspaceView {\n' + methods.join('\n') + '\n}', {
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS, experimentalDecorators: true },
  reportDiagnostics: true
});
assert.deepEqual(compiled.diagnostics.filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
const exportsObject = {};
vm.runInNewContext(compiled.outputText, {
  exports: exportsObject, FrameCallback: class {}, Observed: type => type, cardOrderPage: section => section
});

function viewport() {
  const frames = [];
  const scrolls = [];
  const memberships = [];
  const card = { id: 'card', revision: '1' };
  const workspaceCards = new exportsObject.CardDataSource();
  workspaceCards.replace('概览', [card]);
  const view = Object.assign(new exportsObject.WorkspaceView(), {
    section: '概览', libraryScope: 'original', pageAlive: true, settingsOpen: false, queryPhase: 'ready',
    queryNeedsRestore: false, queryRefreshing: false, queryIds: ['card'], workspaceRestoreEpoch: 0,
    workspaceOffsets: new Map(), restoringWorkspace: false, currentOffset: 487,
    workspaceCards, workspaceResultScope: 'original:概览', keyboardMenuAnchor: '',
    visibleCards: () => view.queryIds.length ? [card] : [],
    pageCards: () => [card],
    cardViewToken: () => 'token',
    cardOrder: { setView: (_page, _all, visible) => memberships.push([...visible]) },
    workspaceScroller: {
      currentOffset: () => ({ yOffset: view.currentOffset }),
      scrollTo: ({ yOffset }) => { scrolls.push(yOffset); view.currentOffset = yOffset; }
    },
    getUIContext: () => ({ postFrameCallback: frame => frames.push(frame) })
  });
  return { view, frames, scrolls, memberships };
}

const loading = { phase: 'loading', ids: [], refreshing: false };
const ready = { phase: 'ready', ids: ['card'], refreshing: false };

test('a query remembers the last card position across pending, empty and failed layouts', () => {
  const { view, frames, scrolls } = viewport();
  view.acceptWorkspaceQuery(loading);
  assert.equal(view.workspaceOffsets.get('概览'), 487);
  view.currentOffset = 0; // The native scroller lays out the short status page.
  view.acceptWorkspaceQuery({ ...loading, phase: 'failed' });
  view.acceptWorkspaceQuery({ ...loading, phase: 'ready' });
  view.rememberWorkspace();
  view.acceptWorkspaceQuery(loading);
  assert.equal(frames.length, 0);
  view.acceptWorkspaceQuery(ready);
  assert.equal(frames.length, 1);
  assert.deepEqual(scrolls, []);
  frames.shift().onIdle(0);
  assert.deepEqual(scrolls, [487]);
  assert.equal(view.queryNeedsRestore, false);
});

test('a refresh of the same results keeps the existing viewport without jumping', () => {
  const { view, frames, scrolls } = viewport();
  view.acceptWorkspaceQuery({ ...ready, phase: 'loading', refreshing: true });
  view.acceptWorkspaceQuery(ready);
  assert.equal(view.currentOffset, 487);
  assert.equal(frames.length, 0);
  assert.deepEqual(scrolls, []);
});

test('an idle callback cannot apply its old workbench position to another library', () => {
  const { view, frames, scrolls } = viewport();
  view.acceptWorkspaceQuery(loading);
  view.acceptWorkspaceQuery(ready);
  view.libraryScope = 'different';
  frames.shift().onIdle(0);
  assert.deepEqual(scrolls, []);
  assert.equal(view.restoringWorkspace, false);
});

test('blocking queries retain the keyed row for layout without publishing old membership', () => {
  const { view, memberships } = viewport();
  const row = view.workspaceCards.getData(0);
  view.keyboardMenuAnchor = 'card:card';
  view.acceptWorkspaceQuery(loading);
  assert.equal(view.workspaceQueryPending(), true);
  assert.equal(view.keyboardMenuAnchor, '');
  assert.equal(view.workspaceCards.getData(0), row);
  assert.deepEqual(memberships.at(-1), []);
  view.acceptWorkspaceQuery(ready);
  assert.equal(view.workspaceQueryPending(), false);
  assert.equal(view.workspaceCards.getData(0), row);
  assert.deepEqual(memberships.at(-1), ['card']);
});

test('empty or failed results discard retained rows', () => {
  for (const phase of ['ready', 'failed']) {
    const { view } = viewport();
    view.acceptWorkspaceQuery(loading);
    view.acceptWorkspaceQuery({ ...loading, phase });
    assert.equal(view.workspaceQueryPending(), false);
    assert.equal(view.workspaceCards.totalCount(), 0);
  }
});

test('retained rows never follow a pending query across a section or library change', () => {
  for (const scope of [{ section: '进行中' }, { libraryScope: 'different' }]) {
    const { view } = viewport();
    view.acceptWorkspaceQuery(loading);
    assert.equal(view.workspaceCards.totalCount(), 1);
    Object.assign(view, scope);
    view.acceptWorkspaceQuery(loading);
    assert.equal(view.workspaceCards.totalCount(), 0);
  }
});
