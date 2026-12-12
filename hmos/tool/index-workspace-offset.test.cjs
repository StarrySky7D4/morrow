'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member, source } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const layoutFrame = source.match(/^class AfterLayoutFrame extends FrameCallback \{\r?\n[\s\S]*?^\}/m)?.[0];
assert.ok(layoutFrame);
const methods = ['acceptWorkspaceQuery', 'rememberWorkspace', 'restoreWorkspace', 'workspaceHasRestorableLayout',
  'cancelWorkspaceRestore', 'workspaceQueryPending', 'updateWorkspaceCards', 'navigate', 'animateWorkspacePanels',
  'revealWorkspace', 'stopWorkspaceReveal', 'workspaceFooterInset', 'quickCaptureBottom', 'visibleCards'].map(name => member(name));
const motionChanged = member('textureMotionChanged', true);
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const dataSource = readFileSync(join(__dirname, '../entry/src/main/ets/model/CardDataSource.ets'), 'utf8');
const compiled = ts.transpileModule(dataSource + '\n' + layoutFrame + '\nexport class WorkspaceView {\n' +
  [motionChanged, ...methods].join('\n') + '\n}', {
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS, experimentalDecorators: true },
  reportDiagnostics: true
});
assert.deepEqual(compiled.diagnostics.filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
const exportsObject = {};
vm.runInNewContext(compiled.outputText, {
  exports: exportsObject, FrameCallback: class {}, Observed: type => type, cardOrderPage: section => section
});

test('visible footer reserves its own height inside the quick capture tail, keyboard restores the full viewport', () => {
  const view = new exportsObject.WorkspaceView();
  for (const height of [56, 58.5, 94, 102]) {
    view.workspaceFooterHeight = height;
    view.workspaceKeyboardVisible = false;
    assert.equal(view.workspaceFooterInset(), height + 8);
    assert.equal(view.quickCaptureBottom() + view.workspaceFooterInset(), Math.max(94, height + 8));
    view.workspaceKeyboardVisible = true;
    assert.equal(view.workspaceFooterInset(), 0);
    assert.equal(view.quickCaptureBottom(), 94);
  }
});

test('results and pending views share one viewport above the dock, including the drag target', () => {
  const body = source.slice(source.indexOf('  private WorkspaceViewport()'), source.indexOf('  WorkspaceFooterOverlay()'));
  assert.equal(body.match(/\.id\([^\n]*'workspace-scroll'/g)?.length, 2);
  assert.doesNotMatch(body, /bottom: this\.workspaceFooterInset/);
  assert.match(body, /Stack\([\s\S]*?Scroll\(this\.workspaceScroller\)[\s\S]*?\.onDrop\([\s\S]*?if \(this\.workspaceQueryPending\(\)\)[\s\S]*?Scroll\(\)[\s\S]*?\.layoutWeight\(1\)\.width\('100%'\)/);
  assert.match(body, /Column\(\) \{\s*this\.WorkspaceViewport\(\)\s*this\.WorkspaceFooterOverlay\(\)/);
  assert.match(source, /\.visibility\(this\.workspaceKeyboardVisible \? Visibility\.None : Visibility\.Visible\)/);
});

function viewport() {
  const frames = [];
  const scrolls = [];
  const memberships = [];
  const animators = [];
  const card = { id: 'card', revision: '1' };
  const workspaceCards = new exportsObject.CardDataSource();
  workspaceCards.replace('概览', [card]);
  const view = Object.assign(new exportsObject.WorkspaceView(), {
    section: '概览', libraryScope: 'original', pageAlive: true, foreground: true, settingsOpen: false, queryPhase: 'ready',
    queryNeedsRestore: false, queryRefreshing: false, queryIds: ['card'], workspaceRestoreEpoch: 0,
    workspaceOffsets: new Map(), restoringWorkspace: false, currentOffset: 487,
    workspaceCards, workspaceResultScope: 'original:概览', keyboardMenuAnchor: '', workspaceRevealOpacity: 1,
    finishGlassPaint() {},
    visibleCards: () => view.queryIds.length ? [card] : [],
    pageCards: () => [card],
    cardViewToken: () => 'token',
    cardOrder: { setView: (_page, _all, visible) => memberships.push([...visible]) },
    workspaceScroller: {
      currentOffset: () => ({ yOffset: view.currentOffset }),
      scrollTo: ({ yOffset }) => { scrolls.push(yOffset); view.currentOffset = yOffset; }
    },
    getUIContext: () => ({
      postFrameCallback: frame => frames.push(frame),
      createAnimator(options) {
        const animator = {
          options, playing: false, canceled: false,
          play() { this.playing = true; },
          cancel() { this.canceled = true; this.onFrame(1); this.onCancel(); }
        };
        animators.push(animator);
        return animator;
      }
    })
  });
  return { view, frames, scrolls, memberships, animators };
}

const loading = { phase: 'loading', ids: [], refreshing: false };
const ready = { phase: 'ready', ids: ['card'], refreshing: false };

test('all six workbench sections keep their scroll positions across a full round trip', () => {
  const { view, frames } = viewport();
  view.refreshWorkspaceCovers = () => {};
  const sections = ['概览', '灵感', '进行中', '实验', '收藏', '回收站'];
  const visit = section => {
    view.navigate(section);
    if (section !== '回收站') {
      view.acceptWorkspaceQuery(loading);
      view.acceptWorkspaceQuery(ready);
    }
    for (const frame of frames.splice(0)) frame.onIdle(0);
  };
  for (const [index, section] of sections.entries()) {
    if (index) visit(section);
    view.currentOffset = 487 + index * 20;
  }
  for (const [index, section] of sections.entries()) {
    visit(section);
    assert.equal(view.currentOffset, 487 + index * 20, section);
  }
});

test('trash searches the same text fields and all attachment names as the live query', () => {
  const card = { title: 'Alpha', description: 'Beta', hypothesis: '假设', conclusion: '结果',
    deleted: true, favorite: false, assets: [{ name: '图像.png' }, { name: 'CaseStudy.PDF' }] };
  const view = Object.assign(new exportsObject.WorkspaceView(), {
    section: '回收站', sort: '默认顺序', cards: [
      { ...card, id: 'live', deleted: false },
      { ...card, id: 'text', title: 'Zeta', assets: [] },
      { ...card, id: 'files', favorite: true }
    ]
  });
  const ids = search => {
    view.search = search;
    return Array.from(view.visibleCards(), item => item.id);
  };
  assert.deepEqual(ids(''), ['text', 'files']);
  assert.deepEqual(ids('casestudy.pdf'), ['files']);
  assert.deepEqual(ids('alpha BETA'), ['files']);
  assert.deepEqual(ids('假设 结果'), ['text', 'files']);
  assert.deepEqual(ids('结果 图像'), ['files']);
  assert.deepEqual(ids('missing'), []);
  view.sort = '标题';
  assert.deepEqual(ids('beta'), ['files', 'text']);
  view.sort = '收藏优先';
  assert.deepEqual(ids('beta'), ['files', 'text']);
});

test('overview category and time use Flutter wrap spacing on both axes', () => {
  const category = source.indexOf('Text(this.t(c.category))', source.indexOf('  IdeaCard('));
  const wrap = source.slice(source.lastIndexOf('Flex(', category), category);
  assert.match(wrap, /wrap: FlexWrap\.Wrap/);
  assert.match(wrap, /main: LengthMetrics\.vp\(12\),\s*cross: LengthMetrics\.vp\(12\)/);
});

test('choosing a section releases workspace typing before changing category and preserves both inputs', () => {
  for (const id of ['workbench-search', 'quick-capture-input', 'card-open:one', '']) {
    for (const section of ['概览', '实验']) {
      const { view } = viewport();
      const context = view.getUIContext();
      const released = [];
      context.getFocusController = () => ({ clearFocus: () => released.push(view.section) });
      view.getUIContext = () => context;
      Object.assign(view, { workbenchFocusedId: id, search: '可继续搜索', capture: '留在输入框里', filter: '有待办' });
      view.navigate(section);
      assert.deepEqual(released, id === 'quick-capture-input' || id === 'workbench-search' ? ['概览'] : []);
      assert.equal(view.section, section);
      assert.equal(view.filter, '全部');
      assert.equal(view.search, '可继续搜索');
      assert.equal(view.capture, '留在输入框里');
    }
  }
});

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

test('section changes start a 180 ms reveal without restarting it for same-page updates', () => {
  const { view, animators } = viewport();
  view.navigate('概览');
  assert.equal(animators.length, 0);
  view.navigate('进行中');
  const [first] = animators;
  assert.equal(first.options.duration, 180);
  assert.equal(first.options.easing, 'linear');
  assert.equal(first.playing, true);
  assert.equal(view.workspaceRevealOpacity, 0);
  first.onFrame(0.4);
  view.acceptWorkspaceQuery(loading);
  view.acceptWorkspaceQuery(ready);
  view.navigate('进行中');
  assert.equal(animators.length, 1);
  assert.equal(view.workspaceRevealOpacity, 0.4);

  view.navigate('收藏');
  const second = animators[1];
  assert.ok(second.playing && first.canceled);
  assert.equal(view.workspaceRevealOpacity, 0);
  first.onFrame(0.8);
  first.onFinish();
  assert.equal(view.workspaceRevealOpacity, 0);
  second.onFinish();
  assert.equal(view.workspaceRevealOpacity, 1);
  assert.equal(view.workspaceRevealAnimator, undefined);
});

test('reduced motion and a detached or background view settle at full opacity', () => {
  const { view: reduced, animators: reducedAnimators } = viewport();
  reduced.navigate('进行中');
  reducedAnimators[0].onFrame(0.4);
  reduced.textureMotionChanged(true);
  assert.equal(reducedAnimators[0].canceled, true);
  assert.equal(reduced.workspaceRevealOpacity, 1);
  reduced.navigate('收藏');
  assert.equal(reducedAnimators.length, 1);

  for (const state of [{ pageAlive: false }, { foreground: false }]) {
    const { view, animators } = viewport();
    view.navigate('进行中');
    const [first] = animators;
    first.onFrame(0.4);
    Object.assign(view, state);
    view.navigate('收藏');
    assert.equal(view.section, '收藏');
    assert.equal(animators.length, 1);
    assert.equal(first.canceled, true);
    first.onFrame(0.2);
    assert.equal(view.workspaceRevealOpacity, 1);
  }
});
