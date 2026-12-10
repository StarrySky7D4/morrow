'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const path = require('node:path');
const source = fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/SettingsPageTransition.ets'), 'utf8');
const start = source.indexOf('export struct SettingsPageTransition');
const routeMotion = source.slice(source.indexOf('export const settingsRouteDuration'), source.indexOf('@Component'));
const core = source.slice(start, source.indexOf('  build() {'))
  .replace('export struct', 'export class')
  .replace(/@Prop |@Watch\('\w+'\) |@StorageProp\('[^']+'\) |@State |@BuilderParam /g, '') + '}';

function compile(input, context) {
  const output = ts.transpileModule(input, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
    reportDiagnostics: true
  });
  assert.deepEqual((output.diagnostics || []).filter(d => d.category === ts.DiagnosticCategory.Error), []);
  vm.runInNewContext(output.outputText, context);
  return context.exports;
}

function fixture(options = {}) {
  const calls = [], animators = [], curves = [];
  const context = { exports: {}, curves: { cubicBezierCurve(...points) {
    curves.push(points);
    return { interpolate: fraction => points[0] === .55 ? fraction ** 3 : 1 - (1 - fraction) ** 3 };
  } } };
  const { SettingsPageTransition } = compile(routeMotion + core, context);
  const view = new SettingsPageTransition();
  view.onSwitching = busy => calls.push(['busy', busy]);
  view.onPaneChanged = visible => calls.push(['settings-visible', visible]);
  view.getUIContext = () => ({
    getFocusController: () => ({ clearFocus: () => calls.push(['clear-focus']) }),
    createAnimator(params) {
      if (options.fail) throw new Error('animated UI unavailable');
      const animator = {
        params, play() { calls.push(['play']); },
        cancel() { calls.push(['cancel']); this.onCancel?.(); }
      };
      animators.push(animator);
      return animator;
    }
  });
  view.aboutToAppear();
  return { view, calls, animators, curves };
}

function panelFixture(expanded) {
  const panelSource = fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/CollapsiblePanel.ets'), 'utf8');
  const panelCore = panelSource.slice(panelSource.indexOf('export struct CollapsiblePanel'), panelSource.indexOf('  build() {'))
    .replace('export struct', 'export class').replace(/@Prop |@Watch\('sync'\) |@State |@BuilderParam /g, '') + '}';
  const curves = [], animations = [];
  const { CollapsiblePanel } = compile(panelCore, { exports: {}, curves: { cubicBezierCurve(...points) {
    curves.push(points);
    return { interpolate: fraction => fraction };
  } } });
  const view = new CollapsiblePanel();
  view.expanded = expanded;
  view.getUIContext = () => ({ createAnimator(config) {
    const animator = { config, play() {}, cancel() { this.onCancel?.(); } };
    animations.push(animator);
    return animator;
  } });
  view.aboutToAppear();
  return { view, curves, animations };
}

test('workspace panel follows the Flutter curves and reverses from its current extent', () => {
  const { view, curves, animations } = panelFixture(false);
  assert.deepEqual(curves, [[.645, .045, .355, 1], [0, 0, .58, 1]]);
  assert.equal(view.widthFraction(), 0);
  view.expanded = true;
  view.sync();
  assert.equal(animations[0].config.duration, 300);
  animations[0].onFrame(.4);
  view.expanded = false;
  view.sync();
  assert.equal(animations[1].config.begin, .4);
  assert.equal(animations[1].config.duration, 88);
  animations[0].onFrame(.9);
  animations[0].onFinish();
  assert.equal(view.widthFraction(), .4);
  animations[1].onFinish();
  assert.equal(view.widthFraction(), 0);
});

test('reduced motion settles an active workspace panel and disposal retires its animation callbacks', () => {
  const { view, animations } = panelFixture(true);
  view.expanded = false;
  view.sync();
  assert.equal(animations[0].config.duration, 220);
  animations[0].onFrame(.6);
  view.animate = false;
  view.sync();
  animations[0].onFinish();
  assert.equal(view.progress, 0);
  view.expanded = true;
  view.sync();
  assert.equal(view.progress, 1);
  assert.equal(animations.length, 1);
  view.animate = true;
  view.expanded = false;
  view.sync();
  animations[1].onFrame(.5);
  view.aboutToDisappear();
  animations[1].onFrame(.2);
  animations[1].onFinish();
  assert.equal(view.progress, .5);
});

test('a vertical panel measures its retained child even while collapsed', () => {
  const {view,animations}=panelFixture(false);
  view.vertical=true;
  view.measureContent({height:180});
  assert.equal(view.contentHeight,180);
  assert.equal(view.widthFraction(),0);
  view.expanded=true;
  view.sync();
  animations[0].onFrame(.6);
  view.measureContent({height:220});
  view.measureContent({height:NaN});
  assert.equal(view.contentHeight * view.widthFraction(),132);
});

test('settings fades through one transparent midpoint with the Flutter curves and offsets', () => {
  const { view, calls, animators, curves } = fixture();
  assert.deepEqual(curves, [[.215, .61, .355, 1], [.55, .055, .675, .19]]);
  view.showSettings = true;
  view.sync();
  const [animation] = animators;
  assert.equal(animation.params.duration, 320);
  assert.equal(animation.params.begin, 0);
  assert.equal(animation.params.end, 1);
  animation.onFrame(.25);
  assert.ok(view.paneOpacity() > 0 && view.paneOffset() < 0);
  assert.deepEqual(calls, [['busy', true], ['play']]);
  animation.onFrame(.5);
  assert.equal(view.paneOpacity(), 0);
  assert.equal(view.paneOffset(), 12);
  animation.onFrame(.75);
  assert.ok(view.paneOpacity() > 0 && view.paneOffset() > 0);
  animation.onFinish();
  assert.equal(view.progress, 1);
  assert.equal(view.paneOpacity(), 1);
  assert.deepEqual(calls, [['busy', true], ['play'], ['clear-focus'], ['settings-visible', true], ['busy', false]]);
});

test('settings opened directly over the workbench crossfade without translating either pane', () => {
  const { view, animators } = fixture();
  view.crossfade = true;
  view.showSettings = true;
  view.sync();
  const [push] = animators;
  assert.equal(push.params.duration, 220);
  push.onFrame(.125);
  const early = view.paneOpacity(true);
  assert.ok(early > 0 && early < .5);
  assert.equal(view.settingsVisible(), false);
  assert.equal(view.panePaints(true), true);
  assert.equal(view.panePaints(false), true);
  assert.equal(view.paneOpacity(false), 1 - early);
  assert.equal(view.paneOffset(true), 0);
  assert.equal(view.paneOffset(false), 0);
  push.onFrame(.5);
  assert.equal(view.settingsVisible(), true);
  view.showSettings = false;
  view.sync();
  assert.equal(animators[1].params.begin, .5);
  assert.equal(animators[1].params.duration, 110);
  push.onFrame(.9);
  assert.equal(view.progress, .5);
  animators[1].onFrame(.125);
  assert.equal(view.paneOpacity(true), early);
  animators[1].onFinish();
  assert.equal(view.panePaints(true), false);
  assert.equal(view.panePaints(false), true);
});

test('native destination pop retraces the push curve for both the upper and lower routes', () => {
  const input = fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/SettingsDestination.ets'), 'utf8');
  const model = input.slice(input.indexOf('export struct'), input.indexOf('  build() {'))
    .replace('export struct', 'export class').replace(/@Prop |@State |@BuilderParam /g, '') + '}';
  const NavigationOperation = { PUSH: 1, POP: 2 };
  const { SettingsDestination } = compile(model, { exports: {}, settingsRouteDuration: 220, Curve: { Linear: 0 }, NavigationOperation });
  const view = new SettingsDestination();
  for (const [operation, entering, from, to] of [
    [NavigationOperation.PUSH, true, 0, 1],
    [NavigationOperation.PUSH, false, 1, 2],
    [NavigationOperation.POP, true, 2, 1],
    [NavigationOperation.POP, false, 1, 0]
  ]) {
    const [fade] = view.fade(operation, entering);
    assert.equal(view.fadeProgress, from);
    assert.equal(fade.duration, 220);
    assert.equal(fade.curve, 0);
    fade.event();
    assert.equal(view.fadeProgress, to);
  }
});

test('reversing before the midpoint keeps the original pane focus', () => {
  const { view, calls, animators } = fixture();
  view.showSettings = true;
  view.sync();
  animators[0].onFrame(.3);
  view.showSettings = false;
  view.sync();
  animators[1].onFinish();
  assert.equal(view.settingsVisible(), false);
  assert.ok(!calls.some(([name]) => name === 'clear-focus' || name === 'settings-visible'));
});

test('settings remains mounted after its first visit until an idle memory notification', () => {
  const { view, animators } = fixture();
  assert.equal(view.settingsVisited, false);
  view.showSettings = true;
  view.sync();
  assert.equal(view.settingsVisited, true);
  animators[0].onFinish();
  view.releaseHiddenSettings();
  assert.equal(view.settingsVisited, true);
  view.showSettings = false;
  view.sync();
  animators[1].onFrame(.25);
  view.releaseHiddenSettings();
  assert.equal(view.settingsVisited, true);
  animators[1].onFinish();
  assert.equal(view.settingsVisited, true);
  view.releaseHiddenSettings();
  assert.equal(view.settingsVisited, false);
  view.showSettings = true;
  view.sync();
  assert.equal(view.settingsVisited, true);
});

test('appearance previews keep separate native content while their panes trade visibility', () => {
  const input = fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/AppearancePreview.ets'), 'utf8');
  const model = input.slice(input.indexOf('export struct'), input.indexOf('  build() {'))
    .replace('export struct', 'export class').replace(/@Prop |@Watch\('\w+'\) /g, '') + '}';
  const bound = new Map();
  const { AppearancePreview } = compile(model, {
    exports: {}, NodeContent: class {},
    native: { renderPreview: (slot, title) => bound.set(slot, title), releasePreview: slot => bound.delete(slot) }
  });
  const rail = Object.assign(new AppearancePreview(), { attached: true, title: 'rail' });
  const settings = Object.assign(new AppearancePreview(), { attached: true, title: 'settings', active: false });
  rail.updatePreview();
  settings.updatePreview();
  assert.equal(bound.size, 1);
  rail.active = false;
  settings.active = true;
  settings.updatePreview();
  assert.equal(bound.size, 2);
  assert.equal(bound.get(rail.content), 'rail');
  assert.equal(bound.get(settings.content), 'settings');
  settings.aboutToDisappear();
  assert.equal(bound.get(rail.content), 'rail');
  assert.equal(bound.has(settings.content), false);
});

test('reverse starts at the current frame and ignores superseded callbacks', () => {
  const { view, animators } = fixture();
  view.showSettings = true;
  view.sync();
  animators[0].onFrame(.625);
  view.showSettings = false;
  view.sync();
  assert.equal(animators[1].params.duration, 200);
  assert.equal(animators[1].params.begin, .625);
  assert.equal(animators[1].params.end, 0);
  animators[0].onFrame(1);
  animators[0].onFinish();
  assert.equal(view.progress, .625);
  assert.equal(view.switching, true);
  animators[1].onFinish();
  assert.equal(view.progress, 0);
  assert.equal(view.switching, false);
});

test('system motion changes immediately settle while the old animation is invalidated', () => {
  const { view, animators } = fixture();
  view.showSettings = true;
  view.sync();
  animators[0].onFrame(.4);
  view.animate = false;
  view.sync();
  animators[0].onFrame(.9);
  assert.equal(view.progress, 1);
  assert.equal(view.switching, false);
  view.showSettings = false;
  view.sync();
  assert.equal(view.progress, 0);
  assert.equal(animators.length, 1);
});

test('renderer failure falls back to the destination and disposal rejects late frame updates', () => {
  const broken = fixture({ fail: true });
  broken.view.showSettings = true;
  broken.view.sync();
  assert.equal(broken.view.progress, 1);
  assert.equal(broken.view.switching, false);
  const alive = fixture();
  alive.view.showSettings = true;
  alive.view.sync();
  alive.animators[0].onFrame(.4);
  alive.view.aboutToDisappear();
  alive.animators[0].onFrame(.9);
  alive.animators[0].onFinish();
  assert.equal(alive.view.progress, .4);
});

test('settings root and material catalog restore their own positions across subpages', () => {
  const jobs = new Map(), changes = [];
  let nextTimer = 0, currentY = 147;
  let materialIds = ['navigation', 'search', 'hero'];
  const context = { exports: {}, setTimeout(work) { jobs.set(++nextTimer, work); return nextTimer; },
    clearTimeout(timer) { jobs.delete(timer); }, ScrollAlign: { START: 'start' }, LengthMetrics: { vp: value => value } };
  const boundary = ['settingsDestinationShown', 'rememberSettingsScroll', 'restoreSettingsScroll', 'materialListIndexChanged']
    .map(name => member(name)).join('\n');
  const { Page } = compile('export class Page {\n' + boundary + '\n}', context);
  const page = Object.assign(new Page(), { settingsOpen: true, pageAlive: true, settingsPage: '设置',
    settingsShown: '设置', settingsPaneVisible: true, rememberPaneFocus() {}, restorePaneFocus() {},
    settingsScrollTimer: -1, settingsRootOffset: 0, materialListOffset: 0, settingsTransitionBusy: false,
    materialListTopIndex: 0, materialListTopId: '', materialListTopInset: 0,
    materialCatalogIds: () => materialIds,
    settingsRootScroller: { currentOffset: () => ({ yOffset: currentY }), scrollTo: target => changes.push(['home', target.yOffset]) },
    materialListScroller: { currentOffset: () => ({ yOffset: currentY }), scrollTo: target => changes.push(['list', target.yOffset]),
      getItemRect: index => ({ index, y: -17, height: 72 }),
      scrollToIndex: (index, _, align, options) => changes.push([index, align, options.extraOffset]) }
  });
  function frame() { for (const [timer, job] of jobs) { jobs.delete(timer); job(); } }
  page.rememberSettingsScroll();
  page.settingsPage = '字体设置';
  page.settingsDestinationShown('设置');
  page.settingsDestinationShown('字体设置');
  frame();
  assert.deepEqual(changes, []);
  page.settingsPage = '设置';
  page.settingsDestinationShown('设置');
  currentY = 0;
  page.rememberSettingsScroll();
  frame();
  assert.deepEqual(changes, [['home', 147]]);
  page.settingsOpen = false;
  page.rememberSettingsScroll();
  page.settingsOpen = true;
  page.restoreSettingsScroll();
  page.settingsTransitionBusy = true;
  frame();
  page.rememberSettingsScroll();
  assert.equal(page.settingsRootOffset, 147);
  assert.deepEqual(changes, [['home', 147], ['home', 147]]);
  page.settingsTransitionBusy = false;
  page.settingsPage = '组件与卡片';
  page.settingsDestinationShown('组件与卡片');
  frame();
  currentY = 399;
  page.rememberSettingsScroll();
  for (const route of ['材质 / 首页引导', '组件与卡片', '设置']) {
    page.settingsPage = route;
    page.settingsDestinationShown(route);
    currentY = 0;
    page.rememberSettingsScroll();
    frame();
  }
  assert.deepEqual(changes.slice(2), [['list', 0], ['list', 399], ['home', 147]]);
  page.settingsPage = '组件与卡片';
  page.settingsShown = '组件与卡片';
  currentY = 199;
  page.materialListIndexChanged(2);
  assert.equal(page.materialListTopId, 'search');
  page.settingsPage = '材质 / 搜索框';
  page.settingsDestinationShown('材质 / 搜索框');
  frame();
  materialIds = ['hero', 'navigation', 'search'];
  page.settingsPage = '组件与卡片';
  page.settingsDestinationShown('组件与卡片');
  page.materialListIndexChanged(1);
  frame();
  assert.deepEqual(changes.at(-1), [3, 'start', 17]);
});
