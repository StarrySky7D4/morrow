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
const model = evaluate(readFileSync(path.join(ets, 'model/CanvasRefraction.ets'), 'utf8'));
const nextTick = () => new Promise(resolve => setImmediate(resolve));

test('the canvas edge samples inward with the Flutter light and preserves its live center', () => {
  const width = 440, height = 700;
  const { positions, samples, indices } = model.canvasRefractionMesh(width, height);
  const row = 38 / height;
  const at = x => samples[positions.findIndex(p => p.x === x && p.y === row)].x * width;
  const facing = .649 / Math.hypot(.649, .799);
  assert.ok(Math.abs(at(0) - 4 * (1 + .1 * facing)) < 1e-9);
  assert.equal(at(1), width - 4);
  assert.equal(at(38 / width), 38);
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

test('canvas snapshot capture serializes updates and releases retired images', async () => {
  const source = readFileSync(path.join(ets, 'pages/CanvasBackdrop.ets'), 'utf8');
  const methods = source.slice(source.indexOf('const sourceId'), source.indexOf('  build() {'))
    .replace('@Component\nexport struct', 'export class')
    .replace(/@(?:Prop|Watch\('[^']+'\)|BuilderParam) /g, '') + '}';
  const callbacks = new Map(), requests = [], released = [];
  let serial = 0;
  const { CanvasBackdrop } = evaluate(methods, { ...model, Color: {}, DrawModifier: class { invalidate() {} },
    drawing: { ShaderEffect: { createImageShader: map => map }, TileMode: {}, SamplingOptions: class {}, FilterMode: {} },
    setTimeout(fn) { callbacks.set(++serial, fn); return serial; }, clearTimeout(id) { callbacks.delete(id); } });
  const runScheduled = () => {
    assert.equal(callbacks.size, 1);
    const [id, fn] = callbacks.entries().next().value;
    callbacks.delete(id);
    fn();
  };
  const image = id => ({ id, getImageInfoSync: () => ({ size: { width: 660, height: 900 } }),
    async release() { released.push(id); } });
  const backdrop = new CanvasBackdrop();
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
  backdrop.sourceChanged();
  assert.deepEqual(released, ['stale', 'fresh']);
  runScheduled();
  backdrop.aboutToDisappear();
  requests[2].resolve(image('detached'));
  await nextTick();
  assert.deepEqual(released, ['stale', 'fresh', 'detached']);
  assert.equal(callbacks.size, 0);
});
