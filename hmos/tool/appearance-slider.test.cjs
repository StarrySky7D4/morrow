'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { harness, settle } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/pages/AppearanceSlider.ets'), 'utf8');
const actualMethods = source.slice(source.indexOf('interface SliderFrame'), source.indexOf('  build() {'))
  .replace('@Component\nexport struct', 'export class').replace(/@(?:Prop|Watch\('[^']+'\)) /g, '') + '}' +
  '\nexport { sliderFrame };';
const result = ts.transpileModule(actualMethods, {
  reportDiagnostics: true, compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual((result.diagnostics || []).filter(d => d.category === ts.DiagnosticCategory.Error), []);

const SliderChangeMode = { Begin: 0, Moving: 1, End: 2, Click: 3 };
const { Begin, Moving, End, Click } = SliderChangeMode;
const exportsFromSource = {};
vm.runInNewContext(result.outputText, {
  exports: exportsFromSource, SliderChangeMode, CanvasRenderingContext2D: class {}, RenderingContextSettings: class {}
});

function slider(props) {
  const animations = [];
  const view = Object.assign(new exportsFromSource.AppearanceSlider(), {
    draw() {}, getUIContext: () => ({ createAnimator(config) {
      const animator = { config, play() {}, cancel() { this.onCancel?.(); } };
      animations.push(animator);
      return animator;
    } })
  }, props);
  view.aboutToAppear();
  view.ready = true;
  return { view, animations };
}

test('seven appearance styles keep the Flutter slider geometry and industrial marker', () => {
  const styles = ['flat', 'neumorphism', 'paper', 'clay', 'fluent', 'brutalist', 'industrial'];
  const frames = styles.map(name => exportsFromSource.sliderFrame(name, false));
  assert.deepEqual(frames.map(f => [f.thumb, f.radius, f.outline, f.track, f.roundness, f.activeGrowth]), [
    [20, 10, 0, 4, 1, 2], [20, 10, 1, 7, 1, 0], [20, 3, 1, 5, 1, 2], [22, 11, 1, 7, 1, 2],
    [20, 10, 1, 5, 1, 2], [20, 1, 2, 6, 0, 0], [20, 1, 1, 7, 0, 0]
  ]);
  assert.deepEqual(frames.filter(f => f.industrial), [frames.at(-1)]);
  const compact = exportsFromSource.sliderFrame('flat', true);
  assert.deepEqual([compact.thumb, compact.radius, compact.track], [12, 6, 3]);
});

test('style retargets from the displayed frame and settles when motion is reduced', () => {
  const { view, animations } = slider();
  view.visualStyle = 'industrial';
  view.styleChanged();
  assert.equal(animations[0].config.duration, 180);
  animations[0].onFrame(.5);
  assert.equal(view.frame.industrial, .875);
  const radius = view.frame.radius;
  view.visualStyle = 'paper';
  view.styleChanged();
  animations[0].onFinish();
  animations[1].onFrame(0);
  assert.equal(view.frame.radius, radius);
  view.motion = false;
  view.styleChanged();
  animations[1].onFrame(.8);
  assert.equal(view.frame.radius, 3);
  assert.equal(view.frame.industrial, 0);
  assert.equal(animations.length, 2);
});

test('the player slider previews across playback ticks, commits once on release and discards cancellation', () => {
  const committed=[];
  const { view } = slider({transport:true,value:1000,max:30000,onCommit:value=>committed.push(value)});
  assert.deepEqual([view.frame.thumb,view.frame.track,view.inset()],[8,2,10]);
  assert.equal(exportsFromSource.sliderFrame('neumorphism',false,true).track,6);
  view.change(1000,Begin);
  view.change(5000,Moving);
  view.value=1500;
  view.valueChanged();
  assert.equal(view.displayedValue,5000);
  view.change(5000,End);
  view.change(5000,End);
  assert.equal(view.displayedValue,1500);
  assert.deepEqual(committed,[5000]);
  view.change(1500,Begin);
  view.change(6000,Moving);
  view.cancelOrFinishChange();
  view.change(6000,End);
  view.change(1500,Begin);
  view.change(7000,Moving);
  view.aboutToDisappear();
  assert.deepEqual(committed,[5000]);
});

test('transport interruptions discard only the active preview and cannot commit a late release', () => {
  const events = [];
  const { view } = slider({ transport: true, value: 1000, max: 30000,
    onPreview: value => events.push(['preview', value]), onCommit: value => events.push(['commit', value]),
    onCancel: () => events.push(['cancel']) });
  view.change(1000, Begin);
  view.cancelOrFinishChange();
  assert.deepEqual(events, []);
  view.change(1300, Begin);
  view.change(2000, Moving);
  view.cancelOrFinishChange();
  view.cancelOrFinishChange();
  view.change(2400, End);
  assert.equal(view.displayedValue, 1000);
  assert.deepEqual(events, [['preview', 1300], ['preview', 2000], ['cancel']]);
  events.length = 0;
  view.change(2500, Click);
  view.change(2600, Begin);
  view.acceptInput = false;
  view.inputChanged();
  view.change(2700, End);
  view.acceptInput = true;
  view.change(3000, Begin);
  view.aboutToDisappear();
  view.change(3200, Moving);
  assert.deepEqual(events, [['preview', 2500], ['commit', 2500], ['preview', 2600], ['cancel'], ['preview', 3000], ['cancel']]);
});

test('a transport preview losing its input synchronously cannot turn into a click', () => {
  const events = [];
  const { view } = slider({ transport: true, value: 10,
    onPreview: () => { view.acceptInput = false; view.inputChanged(); },
    onCommit: () => events.push('commit'), onCancel: () => events.push('cancel') });
  view.change(20, Begin);
  assert.equal(view.displayedValue, 10);
  assert.deepEqual(events, ['cancel']);
});

test('global slider previews each move, then saves once at release or for a standalone key event', async () => {
  const h = harness();
  await h.boot();
  h.page.SettingsSlider('corner-radius', '圆角', () => h.page.radius, 32, v => { h.page.radius = v; }, { save: true });
  const { view } = slider(h.nodes.at(-1).args[0]);
  view.change(h.page.radius, Begin);
  view.change(11, Moving);
  view.change(13, Moving);
  assert.equal(h.page.radius, 13);
  assert.equal(h.counts().puts, 0);
  assert.equal(h.page.appearanceInputRevision, 2);
  view.change(13, End);
  view.change(13, End);
  await settle();
  assert.equal(h.counts().puts, 1);
  assert.equal(JSON.parse(h.backend.disk).radius, 13);
  view.change(14, Moving);
  await settle();
  assert.equal(h.counts().puts, 2);
  assert.equal(JSON.parse(h.backend.disk).radius, 14);
});

test('track taps and interruption commit once, and draft controls keep their changes local', async () => {
  const h = harness();
  await h.boot();
  h.page.theme = '自定义';
  h.page.SettingsSlider('theme-lightness', '自定义明暗', () => h.page.lightness, 100,
    v => { h.page.lightness = v; }, { save: true });
  const { view } = slider(h.nodes.at(-1).args[0]);
  view.change(h.page.lightness, Begin);
  view.change(43, Click);
  assert.equal(h.page.dark, true);
  assert.equal(h.counts().puts, 0);
  view.change(43, End);
  await settle();
  assert.equal(h.counts().puts, 1);
  view.change(43, Begin);
  view.change(62, Moving);
  assert.equal(h.page.dark, false);
  view.aboutToDisappear();
  view.change(62, End);
  await settle();
  assert.equal(h.counts().puts, 2);
  assert.equal(JSON.parse(h.backend.disk).lightness, 62);

  let blur = 12;
  h.page.SettingsSlider('component-blur', '模糊', () => blur, 40, v => { blur = v; }, { step: .4 });
  const draft = slider(h.nodes.at(-1).args[0]).view;
  assert.equal(draft.step, .4);
  draft.change(12, Begin);
  draft.change(12.4, Moving);
  draft.change(12.4, End);
  await settle();
  assert.equal(blur, 12.4);
  assert.equal(h.counts().puts, 2);
});
