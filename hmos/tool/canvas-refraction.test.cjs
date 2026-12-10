'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const ets = path.join(__dirname, '../entry/src/main/ets');
function evaluate(source, context = {}) {
  const result = ts.transpileModule(source, { reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS } });
  assert.deepEqual((result.diagnostics ?? []).filter(d => d.category === ts.DiagnosticCategory.Error), []);
  const exports = {};
  vm.runInNewContext(result.outputText, { exports, ...context });
  return exports;
}
const modelSource = readFileSync(path.join(ets, 'model/CanvasRefraction.ets'), 'utf8');
const model = evaluate(modelSource);
const nextTick = () => new Promise(resolve => setImmediate(resolve));

test('the canvas edge samples inward with the Flutter light and preserves its live center', () => {
  const width = 440, height = 700;
  const { positions, samples, indices, coverage } =
    model.refractionMesh(width, height, model.canvasLiquidRadius, 4, model.restingRefractionLight);
  const row = 38 / height;
  const at = x => samples[positions.findIndex(p => p.x === x && p.y === row)].x * width;
  const facing = .649 / Math.hypot(.649, .799);
  assert.ok(Math.abs(at(0) - 4 * (1 + .1 * facing)) < 1e-9);
  assert.equal(at(1), width - 4);
  assert.equal(at(38 / width), 38);
  const alphaAt = x => coverage[positions.findIndex(p => p.x === x / width && p.y === row)];
  assert.equal(alphaAt(0), 1);
  assert.ok(alphaAt(16) > 0 && alphaAt(16) < 1);
  assert.equal(alphaAt(18), 0);
  assert.ok(positions.length < 2000, 'a wide uninterrupted center does not need a dense mesh');
  const center = { x: .5, y: .5 };
  for (let i = 0; i < indices.length; i += 3) {
    const triangle = indices.slice(i, i + 3).map(index => positions[index]);
    const [a, b, c] = triangle;
    const sign = (p, q) => (center.x - q.x) * (p.y - q.y) - (p.x - q.x) * (center.y - q.y);
    assert.equal(sign(a, b) >= 0 && sign(b, c) >= 0 && sign(c, a) >= 0 ||
      sign(a, b) <= 0 && sign(b, c) <= 0 && sign(c, a) <= 0, false, 'the live center must be uncovered');
  }
});

test('media frame pulses coalesce and a paused video publishes its final frame', () => {
  const scheduled = new Map(), received = [];
  let now = 1000, serial = 0;
  const { RefractionMotion } = evaluate(modelSource, {
    Date: { now: () => now },
    setTimeout(fn, delay) { scheduled.set(++serial, { fn, delay }); return serial; },
    clearTimeout(id) { scheduled.delete(id); }
  });
  const tick = () => {
    assert.equal(scheduled.size, 1);
    const [id, { fn, delay }] = scheduled.entries().next().value;
    scheduled.delete(id);
    now += delay;
    fn();
  };
  const motion = new RefractionMotion(() => true);
  const stop = motion.subscribe(() => received.push(now));
  motion.frameChanged();
  motion.frameChanged();
  tick();
  assert.deepEqual(received, [1000]);
  assert.equal(scheduled.size, 0, 'an unchanged GIF uses no sampling timer');
  motion.video(true);
  tick();
  assert.deepEqual(received, [1000, 1064]);
  motion.video(false);
  tick();
  assert.deepEqual(received, [1000, 1064, 1128]);
  assert.equal(scheduled.size, 0);
  motion.video(true);
  stop();
  assert.equal(scheduled.size, 0);
});

test('dialog crop uses the underlay origin and keeps fractional panel coordinates', () => {
  const source = { x: 0, y: 112, width: 3184, height: 2120 };
  const panel = { x: 198.375, y: 503, width: 649.75, height: 385 };
  assert.deepEqual({ ...model.dialogRefractionCrop(source, panel) },
    { left: 198, top: 391, right: 849, bottom: 776, x: 198.375, y: 391, width: 649.75, height: 385 });
  assert.equal(model.dialogRefractionCrop(source, { ...panel, y: 100 }), undefined);
  assert.equal(model.dialogRefractionCrop(source, { ...panel, x: 2600 }), undefined);
  assert.equal(model.dialogRefractionCrop(source, { ...panel, width: 0 }), undefined);
});

test('dialog pressure increases rim displacement and stacked panels keep independent light connections', () => {
  const edgeSample = light => {
    const mesh = model.refractionMesh(440, 700, 28, 9, light);
    return mesh.samples[mesh.positions.findIndex(p => p.x === 0 && p.y === 46 / 700)].x * 440;
  };
  const baseline = edgeSample(model.restingRefractionLight);
  const light = new model.DialogRefractionLight();
  const old = light.attach('card-detail', () => assert.fail('retired dialog received light'));
  const seen = [];
  const detachDetail = light.attach('card-detail', (x, y, press) => seen.push(press));
  let moved;
  const unsubscribe = light.attach('studio-editor', (x, y, press) => { moved = edgeSample({ x, y, press }); });
  old();
  light.move('card-detail', -.65, -.8, 1);
  assert.deepEqual(seen, [1]);
  assert.equal(moved, undefined);
  light.move('studio-editor', -.65, -.8, 1);
  assert.ok(Math.abs(moved - baseline - 9 * .24) < 1e-9);
  unsubscribe();
  light.move('studio-editor', -.65, -.8, 0);
  assert.ok(moved > baseline);
  light.move('card-detail', -.65, -.8, 0);
  assert.deepEqual(seen, [1, 0]);
  detachDetail();
});

test('canvas snapshot capture serializes updates and releases retired images', async () => {
  const source = readFileSync(path.join(ets, 'pages/CanvasBackdrop.ets'), 'utf8');
  const methods = source.slice(source.indexOf('const sourceId'), source.indexOf('  build() {'))
    .replace('@Component\nexport struct', 'export class')
    .replace(/@(?:Prop|Watch\('[^']+'\)|BuilderParam) /g, '') + '}';
  const callbacks = new Map(), requests = [], released = [];
  let serial = 0;
  const { CanvasBackdrop, BackdropRefractionPainter } = evaluate(methods, {
    ...model, Color: {}, DrawModifier: class { invalidate() {} },
    drawing: { ShaderEffect: { createImageShader: map => map }, TileMode: {}, SamplingOptions: class {}, FilterMode: {},
      ColorFilter: { createMatrixColorFilter: matrix => matrix } },
    setTimeout(fn) { callbacks.set(++serial, fn); return serial; }, clearTimeout(id) { callbacks.delete(id); } });
  const runScheduled = () => {
    assert.equal(callbacks.size, 1);
    const [id, fn] = callbacks.entries().next().value;
    callbacks.delete(id);
    fn();
  };
  const image = id => ({ id, getImageInfoSync: () => ({ size: { width: 660, height: 900 } }),
    async release() { released.push(id); } });
  const painter = new BackdropRefractionPainter();
  painter.setSource(image('test-shade'), { width: 440, height: 690, radius: 28, depth: 9, dim: 0x33000000, animated: true });
  assert.deepEqual(Array.from(painter.shade),
    [.8, 0, 0, 0, 0, 0, .8, 0, 0, 0, 0, 0, .8, 0, 0, 0, 0, 0, 1, 0]);
  const backdrop = new CanvasBackdrop();
  let refresh;
  backdrop.motion = { animated: () => true, subscribe(fn) { refresh = fn; return () => { refresh = undefined; }; } };
  backdrop.getUIContext = () => ({ vp2px: x => x * 3, getComponentSnapshot: () => ({
    get(id, options) { return new Promise(resolve => requests.push({ id, options, resolve })); }
  }) });
  backdrop.aboutToAppear();
  backdrop.sampleKey = 'one';
  backdrop.resized({ width: 440, height: 690 });
  runScheduled();
  assert.equal(requests[0].id, 'canvas-refraction-source');
  assert.ok(requests[0].options.scale < 1);
  backdrop.sampleKey = 'two';
  backdrop.sourceChanged();
  backdrop.resized({ width: 600, height: 690 });
  assert.equal(callbacks.size, 0, 'the old request still owns the capture');
  requests[0].resolve(image('stale'));
  await nextTick();
  assert.deepEqual(released, ['stale']);
  assert.equal(backdrop.map, undefined);
  runScheduled();
  const fresh = image('fresh');
  requests[1].resolve(fresh);
  await nextTick();
  assert.equal(backdrop.map, fresh);
  refresh();
  runScheduled();
  refresh();
  assert.equal(callbacks.size, 0, 'a GIF frame during capture queues only one update');
  const following = image('following');
  requests[2].resolve(following);
  await nextTick();
  assert.equal(backdrop.map, following);
  assert.deepEqual(released, ['stale', 'fresh']);
  backdrop.sourceChanged();
  assert.deepEqual(released, ['stale', 'fresh', 'following']);
  runScheduled();
  backdrop.aboutToDisappear();
  requests[3].resolve(image('detached'));
  await nextTick();
  assert.deepEqual(released, ['stale', 'fresh', 'following', 'detached']);
  assert.equal(refresh, undefined);
  assert.equal(callbacks.size, 0);
});

test('dialog snapshot ignores a moved or closed panel and retires the sampled image', async () => {
  const source = readFileSync(path.join(ets, 'pages/DialogRefraction.ets'), 'utf8');
  const methods = source.slice(source.indexOf('interface DialogPatch'), source.indexOf('  build() {'))
    .replace('@Component\nexport struct', 'export class')
    .replace(/@(?:Prop|Watch\('[^']+'\)|State) /g, '') + '}';
  const callbacks = new Map(), requests = [], released = [];
  let serial = 0;
  const { DialogRefraction } = evaluate(methods, { ...model,
    BackdropRefractionPainter: class {
      setSource(map, frame) { this.frame = frame; }
      setLight() {}
      clear() { this.frame = undefined; }
    },
    setTimeout(fn) { callbacks.set(++serial, fn); return serial; }, clearTimeout(id) { callbacks.delete(id); }
  });
  const runScheduled = () => {
    assert.equal(callbacks.size, 1);
    const [token, fn] = callbacks.entries().next().value;
    callbacks.delete(token);
    fn();
  };
  const candidate = id => ({ async release() { released.push(id); } });
  const dialog = new DialogRefraction();
  let refresh;
  dialog.motion = { animated: () => true, subscribe(fn) { refresh = fn; return () => { refresh = undefined; }; } };
  dialog.sceneKey = 'workbench';
  dialog.sourceId = 'studio-primary-scene';
  dialog.targetId = 'task-rename-panel';
  const patchStates = [];
  dialog.onPatchChanged = () => patchStates.push(!!dialog.patch);
  let panelX = 198.375;
  const scene = { windowOffset: { x: 0, y: 112 }, size: { width: 3184, height: 2120 } };
  dialog.getUIContext = () => ({
    px2vp: x => x / 2.875,
    getComponentUtils: () => ({ getRectangleById: id => id === dialog.sourceId ? scene :
      { windowOffset: { x: panelX, y: 503 }, size: { width: 649.75, height: 385 } } }),
    getComponentSnapshot: () => ({
      get(id, options) { return new Promise(resolve => requests.push({ id, options, resolve })); }
    })
  });
  dialog.aboutToAppear();
  runScheduled();
  assert.equal(requests[0].id, dialog.sourceId);
  assert.deepEqual({ ...requests[0].options.region }, { left: 198, top: 391, right: 849, bottom: 776 });
  panelX += 10;
  requests[0].resolve(candidate('moved'));
  await nextTick();
  assert.deepEqual(released, ['moved']);
  assert.equal(dialog.patch, undefined);
  runScheduled();
  requests[1].resolve(candidate('current'));
  await nextTick();
  assert.equal(dialog.patch.x, panelX / 2.875);
  assert.equal(dialog.painter.frame.sample.x, .375 / 651);
  refresh();
  runScheduled();
  requests[2].resolve(candidate('refresh'));
  await nextTick();
  assert.deepEqual(patchStates, [true], 'a frame replacement does not invalidate the upper dialog layout');
  dialog.sceneKey = 'updated';
  dialog.sourceChanged();
  runScheduled();
  dialog.aboutToDisappear();
  requests[3].resolve(candidate('closed'));
  await nextTick();
  assert.deepEqual(released, ['moved', 'current', 'refresh', 'closed']);
  assert.equal(refresh, undefined);
  assert.equal(dialog.patch, undefined);
  assert.equal(callbacks.size, 0);
  assert.deepEqual(patchStates, [true, false]);
});
