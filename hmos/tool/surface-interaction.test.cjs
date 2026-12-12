'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/pages/SurfaceInteraction.ets'), 'utf8').replace(/\r\n/g, '\n');
const code = ts.transpileModule(source.slice(source.indexOf('const easing'), source.indexOf('  @Builder\n'))
  .replace('export struct', 'export class').replace(/@(?:Component|Prop|Watch\('[^']+'\)|State|BuilderParam)\s+/g, '') + '}',
  { compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS } }).outputText;

function mount() {
  const exports = {}, frames = [], controls = [];
  vm.runInNewContext(code, {
    exports, curves: { cubicBezierCurve(...values) { controls.push(values); return { interpolate: t => t }; } },
    MouseButton: { Left: 'left', Right: 'right' }, MouseAction: { Press: 'down', Move: 'move', Release: 'up' },
    SourceType: { Mouse: 'mouse' }, TouchType: { Down: 'down', Move: 'move', Up: 'up', Cancel: 'cancel' }
  });
  const view = new exports.SurfaceInteraction();
  view.getUIContext = () => ({ createAnimator(config) {
    const frame = { config, play() {}, cancel() { this.cancelled = true; this.onFinish(); } };
    frames.push(frame);
    return frame;
  } });
  const point = (id, windowX = 100, windowY = 200) => ({ id, windowX, windowY, x: 0, y: 0 });
  const touch = (type, ...changedTouches) => view.touch({ type, source: 'touch', changedTouches });
  const mouse = (action, button = 'left', windowX = 100, windowY = 200) =>
    view.mouse({ action, button, windowX, windowY, x: 0, y: 0 });
  const finish = () => view.animator?.onFinish();
  return { view, touch, point, mouse, frames, finish, controls };
}

test('primary touch shrinks around center and releases after 18 vp of motion in window space', () => {
  const { view, touch, point, frames, controls, finish } = mount();
  touch('down', point(9)); finish();
  assert.deepEqual(controls, [[.215, .61, .355, 1]]);
  assert.equal(frames[0].config.duration, 150);
  assert.equal(view.pressScale, .988);
  touch('move', point(9, 118)); finish();
  assert.equal(view.pressScale, .988, '18 vp is still a press');
  touch('move', point(9, 113, 213)); finish();
  assert.equal(view.pressScale, 1);
  touch('move', point(9)); touch('up', point(9));
  assert.equal(frames.length, 2, 'a scrolling pointer cannot reclaim its press');
  assert.match(source, /centerX: '50%', centerY: '50%'/);
});

test('secondary fingers and synthesized mouse touch events never replace or release the tracked pointer', () => {
  const { view, point, touch, mouse, finish, frames } = mount();
  view.touch({ source: 'mouse', type: 'down', changedTouches: [point(3)] });
  assert.equal(frames.length, 0);
  touch('down', point(1)); finish();
  touch('down', point(2));
  touch('move', point(2, 600));
  touch('cancel', point(2));
  touch('up', point(2));
  mouse('down'); mouse('up'); finish();
  assert.equal(view.pressScale, .988);
  touch('move', point(2), point(1, 100, 230)); finish();
  assert.equal(view.pressScale, 1);
  touch('down', point(3)); finish(); touch('cancel'); finish();
  assert.equal(view.pressScale, 1);
  touch('down', point(4)); finish(); touch('up', point(4)); finish();
  assert.equal(view.pressScale, 1);
});

test('hover lifts without widening the row and secondary clicks never press the card', () => {
  const { view, mouse, finish, frames } = mount();
  view.hover(true); finish();
  assert.equal(view.lift, 1);
  assert.equal(view.pressScale, 1);
  assert.deepEqual({ ...view.shadows()[0] }, {
    radius: 8, offsetX: 0, offsetY: 3, color: '#14000000', blurStyle: 'normal'
  });
  mouse('down', 'right'); mouse('up', 'right');
  assert.equal(frames.length, 1);
  mouse('down'); finish();
  assert.equal(view.pressScale, .988);
  assert.equal(view.lift, 0);
  mouse('up', 'right'); finish();
  assert.equal(view.pressScale, .988);
  mouse('up'); finish();
  assert.equal(view.pressScale, 1);
  assert.equal(view.lift, 1);
  mouse('down'); finish();
  mouse('move', 'left', 119); finish();
  assert.equal(view.pressScale, 1);
  mouse('down'); finish();
  view.hover(false); finish();
  assert.equal(view.lift, 0);
  assert.equal(view.pressScale, 1);
  assert.equal(view.pointer, undefined);
  assert.match(source, /translate\(\{ y: -2 \* this\.lift \}\)/);
});

test('a reversed animation starts at the displayed pose and retired frames cannot win', () => {
  const { view, frames, mouse, finish } = mount();
  view.hover(true); finish();
  mouse('down');
  frames[1].onFrame(.5);
  assert.equal(view.pressScale, .994);
  assert.equal(view.lift, .5);
  mouse('up');
  assert.ok(frames[1].cancelled);
  frames[1].onFrame(.9); frames[1].onFinish();
  assert.equal(view.pressScale, .994);
  assert.equal(view.lift, .5);
  frames[2].onFrame(.5);
  assert.equal(view.pressScale, .997);
  assert.equal(view.lift, .75);
  finish();
  assert.equal(view.lift, 1);
  assert.equal(view.pressScale, 1);
});

test('motion suppression, identity replacement and unmount drop press, hover and stale callbacks', () => {
  const { view, frames, touch, point, finish } = mount();
  assert.match(source, /@Watch\('reset'\) active/);
  assert.match(source, /@Watch\('reset'\) identity/);
  for (const field of ['active', 'identity', 'unmount']) {
    view.hover(true); finish();
    touch('down', point(7));
    const stale = frames.at(-1);
    stale.onFrame(.5);
    if (field === 'unmount') view.aboutToDisappear();
    else { view[field] = field === 'active' ? false : 'new-card'; view.reset(); }
    stale.onFrame(.95); stale.onFinish();
    assert.equal(view.pointer, undefined);
    assert.equal(view.pressScale, 1);
    assert.equal(view.lift, 0);
    if (field === 'active') {
      view.hover(true); touch('down', point(8));
      assert.equal(view.animator, undefined);
      view.active = true;
      view.reset();
    }
  }
});

test('only the visual child moves, with no gesture or hit target on the shadow', () => {
  assert.equal(source.match(/this\.content\(\)/g).length, 1);
  assert.doesNotMatch(source, /stopPropagation|\.gesture\(|\.onClick\(|\.onDragStart\(|\.border\(/);
  assert.match(source, /GlassShadows\([\s\S]*?\.hitTestBehavior\(HitTestMode\.None\)/);
  assert.match(source, /\.id\(this\.surfaceId\)[\s\S]*?\.scale\([\s\S]*?\.translate\([\s\S]*?\n    \}\.width\('100%'\)[\s\S]*?\.onHover/);
});
