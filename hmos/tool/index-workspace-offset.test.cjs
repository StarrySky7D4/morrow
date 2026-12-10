'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member, source } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const layoutFrame = source.match(/^class AfterLayoutFrame extends FrameCallback \{\r?\n[\s\S]*?^\}/m)?.[0];
assert.ok(layoutFrame);
const methods = ['acceptWorkspaceQuery', 'rememberWorkspace', 'restoreWorkspace', 'workspaceHasRestorableLayout',
  'cancelWorkspaceRestore'].map(name => member(name));
const compiled = ts.transpileModule(layoutFrame + '\nexport class WorkspaceView {\n' + methods.join('\n') + '\n}', {
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
  reportDiagnostics: true
});
assert.deepEqual(compiled.diagnostics.filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
const exportsObject = {};
vm.runInNewContext(compiled.outputText, { exports: exportsObject, FrameCallback: class {} });

function viewport() {
  const frames = [];
  const scrolls = [];
  const view = Object.assign(new exportsObject.WorkspaceView(), {
    section: '概览', libraryScope: 'original', pageAlive: true, settingsOpen: false, queryPhase: 'ready',
    queryNeedsRestore: false, queryRefreshing: false, queryIds: ['card'], workspaceRestoreEpoch: 0,
    workspaceOffsets: new Map(), restoringWorkspace: false, currentOffset: 487,
    workspaceCards: { totalCount: () => view.queryIds.length },
    workspaceScroller: {
      currentOffset: () => ({ yOffset: view.currentOffset }),
      scrollTo: ({ yOffset }) => { scrolls.push(yOffset); view.currentOffset = yOffset; }
    },
    getUIContext: () => ({ postFrameCallback: frame => frames.push(frame) }),
    updateWorkspaceCards() { if (this.queryIds.length === 0) this.currentOffset = 0; }
  });
  return { view, frames, scrolls };
}

const loading = { phase: 'loading', ids: [], refreshing: false };
const ready = { phase: 'ready', ids: ['card'], refreshing: false };

test('a query remembers the last card position across pending, empty and failed layouts', () => {
  const { view, frames, scrolls } = viewport();
  view.acceptWorkspaceQuery(loading);
  assert.equal(view.currentOffset, 0);
  assert.equal(view.workspaceOffsets.get('概览'), 487);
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
