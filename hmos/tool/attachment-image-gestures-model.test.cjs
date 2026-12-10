const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm'), crypto = require('node:crypto');
const { test } = require('node:test'), assert = require('node:assert/strict');
const ts = require('C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const modelPath = path.resolve(__dirname, '../entry/src/main/ets/model/AttachmentImageGestures.ets');
const previewPath = path.resolve(__dirname, '../entry/src/main/ets/pages/AttachmentImagePreview.ets');
const modelSource = fs.readFileSync(modelPath, 'utf8');
const previewSource = fs.readFileSync(previewPath, 'utf8').replace(/\r\n/g, '\n');
function compile(source, dependencies = {}, globals = {}) {
  const compiled = ts.transpileModule(source, { reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  assert.deepEqual((compiled.diagnostics || []).filter(d => d.category === ts.DiagnosticCategory.Error), []);
  const exports = {};
  vm.runInNewContext(compiled.outputText, { exports, Error, require: name => dependencies[name] || {}, ...globals });
  return exports;
}
const api = compile(modelSource);
// Execute the component's actual fields and methods verbatim. Only ArkUI field
// decorators/struct syntax and the declarative builders are removed; no gesture,
// owner, decode, lifecycle or visibility implementation is reproduced here.
const methods = previewSource.slice(0, previewSource.indexOf('\n  @Builder\n'))
  .replace('@Component\n', '').replace('export struct ', 'export class ')
  .replace(/@(?:Prop|State)(?:\s+@Watch\('[^']+'\))?\s*/g, '');
const component = compile(methods + '\n}\n' + previewSource.slice(previewSource.indexOf('\nclass ImagePreviewSession')),
  { '@kit.ArkUI': { FrameCallback: class {} }, '../model/AttachmentImageGestures': api,
    '../model/UiStrings': { uiText: value => value } },
  { AxisAction: { BEGIN: 1, UPDATE: 2, END: 3 }, AxisType: { VERTICAL_AXIS: 0 }, SourceTool: { MOUSE: 7, TOUCHPAD: 9 } });
const plain = value => JSON.parse(JSON.stringify(value));
const expected = (scale = 1, x = 0, y = 0) => ({ scale, x, y });
const event = (values = {}) => ({ timestamp: 10, offsetX: 0, offsetY: 0, scale: 1,
  pinchCenterX: 310, pinchCenterY: 160, ...values });
function fixture(token = 'A', width = 620, height = 320) {
  const model = new api.AttachmentImageGestures(), scope = model.bind(token, width, height);
  model.setReady(token, true); return { model, scope };
}
function componentFixture() {
  const view = new component.AttachmentImagePreview();
  const frames = [];
  view.getUIContext = () => ({ postFrameCallback: callback => frames.push(callback) });
  view.preview = { token: 'A', uri: 'file://verified/A.png', name: 'original-A.png' };
  view.aboutToAppear();
  const decode = view.completeFor(view.preview.token, view.preview.uri, view.epoch);
  decode({ loadingStatus: 1, width: 2000, height: 1000 });
  return { view, decode, frames, get session() { return view.imageSession; } };
}
function transform(view) { return expected(view.zoom, view.offsetX, view.offsetY); }

test('actual ETS model and component-method harness expose their fresh source identity', t => {
  t.diagnostic('AttachmentImageGestures.ets SHA256 ' + crypto.createHash('sha256').update(modelSource).digest('hex'));
  t.diagnostic('AttachmentImagePreview.ets normalized-source SHA256 ' + crypto.createHash('sha256').update(previewSource).digest('hex'));
  assert.equal(typeof api.AttachmentImageGestures, 'function');
  assert.equal(typeof component.AttachmentImagePreview, 'function');
});

test('a changed PDF page requires its own decode and starts at fit-to-page zoom', () => {
  const fixture = componentFixture(), view = fixture.view;
  view.zoomFor(fixture.session, .25);
  assert.equal(view.zoom, 1.25);
  view.pageImage = 'data:image/jpeg;base64,new-page';
  view.previewChanged();
  fixture.decode({ loadingStatus: 1, width: 2000, height: 1000 });
  assert.equal(view.decoded, false);
  assert.equal(view.zoom, 1);
  const second = view.completeFor(view.preview.token, view.pageImage, view.epoch);
  second({ loadingStatus: 1, width: 1200, height: 1600 });
  assert.equal(view.decoded, true);
});

function pdfViewer(attachment, copy = () => true) {
  const pdfSource = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/pages/AttachmentPdfPreview.ets'), 'utf8')
    .replace(/\r\n/g, '\n');
  const methods = pdfSource.slice(0, pdfSource.indexOf('\n  @Builder\n'))
    .replace('@Component\n', '').replace('export struct ', 'export class ')
    .replace(/@(?:Prop|State)(?:\s+@Watch\('[^']+'\))?\s*/g, '');
  const { AttachmentPdfPreview } = compile(methods + '\n}', {
    '../model/CodexAttachment': attachment,
    '../model/PlainClipboard': { writeLocalPlainText: copy },
  }, { Scroller: class {} });
  return new AttachmentPdfPreview();
}

test('a PDF search completing after close cannot publish hits or copy text into another document', async () => {
  let finishSearch;
  const search = new Promise(resolve => { finishSearch = resolve; });
  const copied = [];
  const view = pdfViewer({
    readAttachmentPdfPage: async preview => ({ pages: 2, image: 'data:image/jpeg;base64,image',
      text: preview.token, text_preview_truncated: false }),
    searchAttachmentPdf: () => search,
  }, text => { copied.push(text); return true; });
  view.preview = { token: 'first' };
  view.aboutToAppear();
  await new Promise(setImmediate);
  view.query = 'first';
  const delayed = view.findText();
  assert.equal(view.searching, true);
  view.aboutToDisappear();
  view.copyPageText();
  assert.equal(copied.length, 0);
  view.preview = { token: 'second' };
  view.aboutToAppear();
  await new Promise(setImmediate);
  finishSearch({ pages: 2, hits: [{ page: 1, start: 0, end: 5 }], incomplete: false, pages_without_text: [] });
  await delayed;
  assert.equal(view.hits.length, 0);
  assert.equal(view.page, 0);
  assert.equal(view.pageText, 'second');
  view.copyPageText();
  assert.deepEqual(copied, ['second']);
});

test('PDF find can recognize unopened pages, combines both kinds of matches, and copies the original OCR text', async () => {
  const recognized = [], copied = [];
  const view = pdfViewer({
    pdfSearchHitLimit: 256, canRecognizePdfText: () => true,
    async readAttachmentPdfPage(_preview, page) {
      return { pages: 4, text: page === 0 ? 'source text' : '', image: 'raster-' + page, text_preview_truncated: false };
    },
    async searchAttachmentPdf() {
      return { pages: 4, hits: [{ page: 0, start: 0, end: 6 }], incomplete: false, pages_without_text: [1, 2, 3] };
    },
    async recognizeAttachmentPdfPage(raster) {
      recognized.push(raster);
      if (raster === 'raster-3') { return undefined; }
      return { text: raster === 'raster-1' ? 'Scanned SOURCE' : '', truncated: false };
    },
    findOpticalPdfText: (text, query, page) => text ? [{ page, start: 8, end: 8 + query.length }] : [],
  }, text => { copied.push(text); return true; });
  view.preview = { token: 'pdf' };
  view.aboutToAppear();
  await new Promise(setImmediate);
  view.findOpen = true; view.query = 'source';
  await view.findText();
  assert.deepEqual(recognized, []);
  assert.equal(view.scansRemaining, 3);
  await view.findText(true);
  assert.deepEqual(recognized, ['raster-1', 'raster-2', 'raster-3']);
  assert.equal(view.scansRemaining, 1);
  assert.deepEqual(plain(view.hits), [{ page: 0, start: 0, end: 6 }, { page: 1, start: 8, end: 14 }]);
  view.selectHit(1);
  await new Promise(setImmediate);
  assert.equal(view.pageOpticalStatus, '识别结果');
  assert.equal(view.matchedText().match, 'SOURCE');
  view.copyPageText();
  assert.deepEqual(copied, ['Scanned SOURCE']);
  await view.findText();
  assert.deepEqual(recognized, ['raster-1', 'raster-2', 'raster-3']);
  assert.equal(view.scansRemaining, 1);
});

test('closing PDF find cancels a running scan and drops the late recognition response', async () => {
  let finishRecognition, started;
  const recognizing = new Promise(resolve => { started = resolve; });
  const inProgress = new Promise(resolve => { finishRecognition = resolve; });
  const view = pdfViewer({
    pdfSearchHitLimit: 256, canRecognizePdfText: () => true,
    async readAttachmentPdfPage(_preview, page) {
      return { pages: 2, text: '', image: 'raster-' + page, text_preview_truncated: false };
    },
    async searchAttachmentPdf() {
      return { pages: 2, hits: [], incomplete: false, pages_without_text: [0, 1] };
    },
    recognizeAttachmentPdfPage() { started(); return inProgress; },
    findOpticalPdfText() { assert.fail('cancelled OCR result reached the matcher'); },
  });
  view.preview = { token: 'scan' };
  view.aboutToAppear();
  await new Promise(setImmediate);
  view.findOpen = true; view.query = 'source';
  const waiting = view.findText(true);
  await recognizing;
  view.toggleFind();
  assert.equal(view.searching, false);
  finishRecognition({ text: 'late source', truncated: false });
  await waiting;
  assert.equal(view.hits.length, 0);
  assert.equal(view.pageText, '');
  assert.equal(view.recognizedPages.size, 0);
});

test('tight Flutter layout box has effective scale 1 through 2.5 with clipped pan at identity', () => {
  const f = fixture(), p = f.model.beginPinch(f.scope, 1, 310, 160);
  f.model.movePinch(p, .8, 400, 240); assert.deepEqual(plain(f.model.view()), expected());
  f.model.movePinch(p, 9, 310, 160); assert.equal(f.model.view().scale, 2.5);
  f.model.endPinch(p, .1, 310, 160); assert.deepEqual(plain(f.model.view()), expected());
});

test('off-center pinch preserves the scene point underneath the fingers', () => {
  const f = fixture(), p = f.model.beginPinch(f.scope, 1, 450, 160);
  f.model.movePinch(p, 2, 450, 160); assert.deepEqual(plain(f.model.view()), expected(2, -140, 0));
});

test('moving two-finger focal point translates the already scaled image', () => {
  const f = fixture(), p = f.model.beginPinch(f.scope, 1, 450, 160);
  f.model.movePinch(p, 2, 450, 160); f.model.movePinch(p, 2, 500, 200);
  assert.deepEqual(plain(f.model.view()), expected(2, -90, 40));
});

test('pinch registration scale is normalized without a recognition-threshold jump', () => {
  const f = fixture(), p = f.model.beginPinch(f.scope, 1.1, 310, 160);
  assert.deepEqual(plain(f.model.view()), expected());
  f.model.movePinch(p, 2.2, 310, 160); assert.deepEqual(plain(f.model.view()), expected(2));
});

test('single-finger pan uses the contain Image layout box, including letterboxing', () => {
  const f = fixture(); f.model.zoomBy(f.scope, 1);
  const p = f.model.beginPan(f.scope, 1, 0, 0); f.model.movePan(p, 1000, -1000);
  assert.deepEqual(plain(f.model.view()), expected(2, 310, -160));
});

test('both directions reverse immediately after hitting a pan boundary', () => {
  const f = fixture(); f.model.zoomBy(f.scope, 1);
  const p = f.model.beginPan(f.scope, 1, 0, 0);
  f.model.movePan(p, 500, -500); f.model.movePan(p, 490, -490);
  assert.deepEqual(plain(f.model.view()), expected(2, 300, -150));
});

test('moving pinch focal point reverses immediately after either boundary clips it', () => {
  const f = fixture(); f.model.zoomBy(f.scope, 1);
  const p = f.model.beginPinch(f.scope, 1, 310, 160);
  f.model.movePinch(p, 1, 1000, -1000); f.model.movePinch(p, 1, 990, -990);
  assert.deepEqual(plain(f.model.view()), expected(2, 300, -150));
});

test('two-finger translation works without requiring a pinch distance change', () => {
  const f = fixture(); f.model.zoomBy(f.scope, 1);
  const p = f.model.beginPan(f.scope, 2, 12, -12); f.model.movePan(p, 62, 28);
  assert.deepEqual(plain(f.model.view()), expected(2, 50, 40));
});

test('two-finger pan supersedes one-finger pan and its late cancellation cannot cancel the new owner', () => {
  const f = fixture(); f.model.zoomBy(f.scope, 1);
  const one = f.model.beginPan(f.scope, 1, 0, 0), two = f.model.beginPan(f.scope, 2, 0, 0);
  assert.equal(f.model.movePan(one, 100, 100), false); f.model.cancel(one);
  assert.equal(f.model.movePan(two, 50, 40), true); assert.deepEqual(plain(f.model.view()), expected(2, 50, 40));
});

test('pinch takes over both pan recognizers and parallel updates cannot double-apply translation', () => {
  const f = fixture(); f.model.zoomBy(f.scope, .5);
  const one = f.model.beginPan(f.scope, 1, 0, 0), two = f.model.beginPan(f.scope, 2, 0, 0);
  const p = f.model.beginPinch(f.scope, 1, 310, 160);
  f.model.movePinch(p, 1.2, 340, 180);
  const before = plain(f.model.view());
  assert.equal(f.model.movePan(one, 200, 200), false); assert.equal(f.model.endPan(two, 200, 200), false);
  assert.equal(f.model.beginPan(f.scope, 1, 0, 0).id, 0); assert.equal(f.model.beginPan(f.scope, 2, 0, 0).id, 0);
  assert.deepEqual(plain(f.model.view()), before);
});

test('finished and cancelled tickets cannot update again; fresh gestures can proceed', () => {
  const f = fixture(), p = f.model.beginPinch(f.scope, 1, 310, 160);
  assert.equal(f.model.endPinch(p, 2, 310, 160), true); assert.equal(f.model.movePinch(p, 1, 310, 160), false);
  const pan = f.model.beginPan(f.scope, 1, 0, 0); f.model.movePan(pan, 50, 0); f.model.cancel(pan);
  assert.equal(f.model.endPan(pan, 100, 0), false); assert.deepEqual(plain(f.model.view()), expected(2, 50, 0));
  const next = f.model.beginPan(f.scope, 1, 0, 0); assert.equal(f.model.endPan(next, 20, 0), true);
});

test('old end and cancel tickets never control a newer gesture in the same preview', () => {
  const f = fixture(); f.model.zoomBy(f.scope, 1);
  const old = f.model.beginPan(f.scope, 1, 0, 0), next = f.model.beginPan(f.scope, 1, 0, 0);
  assert.equal(f.model.endPan(old, 300, 160), false); f.model.cancel(old);
  assert.equal(f.model.movePan(next, 20, 30), true); assert.deepEqual(plain(f.model.view()), expected(2, 20, 30));
});

test('replacement, including reuse of the same token, revokes old starts, updates, ends and reset', () => {
  for (const token of ['B', 'A']) {
    const f = fixture(), p = f.model.beginPinch(f.scope, 1, 310, 160);
    const next = f.model.bind(token, 620, 320); f.model.setReady(token, true);
    assert.equal(f.model.beginPan(f.scope, 1, 0, 0).id, 0);
    assert.equal(f.model.endPinch(p, 2, 310, 160), false); assert.equal(f.model.reset(f.scope), false);
    assert.equal(f.model.zoomBy(next, 1), true); assert.deepEqual(plain(f.model.view()), expected(2));
  }
});

test('geometry changes reset the transform and reject all former geometry tickets', () => {
  const f = fixture(), p = f.model.beginPinch(f.scope, 1, 310, 160);
  f.model.movePinch(p, 2, 310, 160); const next = f.model.resize('A', 320, 620);
  assert.equal(f.model.endPinch(p, 2.5, 310, 160), false); assert.equal(f.model.zoomBy(f.scope, .5), false);
  f.model.zoomBy(next, 1); const pan = f.model.beginPan(next, 2, 0, 0); f.model.movePan(pan, 999, 999);
  assert.deepEqual(plain(f.model.view()), expected(2, 160, 310));
});

test('loading/background invalidation and disposal revoke tickets without autonomous replay', () => {
  for (const stop of ['not-ready', 'invalidate', 'dispose']) {
    const f = fixture(), p = f.model.beginPinch(f.scope, 1, 310, 160); f.model.movePinch(p, 2, 310, 160);
    if (stop === 'not-ready') { f.model.setReady('A', false); f.model.setReady('A', true); }
    if (stop === 'invalidate') { f.model.invalidate(); }
    if (stop === 'dispose') { f.model.dispose(); }
    const before = plain(f.model.view()); assert.equal(f.model.endPinch(p, 1, 310, 160), false);
    assert.equal(f.model.beginPan(f.scope, 1, 0, 0).id, 0); assert.deepEqual(plain(f.model.view()), before);
  }
});

test('reset and button zoom invalidate any currently admitted gesture tickets', () => {
  const f = fixture(), p = f.model.beginPinch(f.scope, 1, 310, 160); f.model.movePinch(p, 2, 310, 160);
  f.model.reset(f.scope); assert.equal(f.model.endPinch(p, 2.5, 500, 250), false);
  assert.deepEqual(plain(f.model.view()), expected());
  const next = f.model.beginPinch(f.scope, 1, 310, 160); f.model.zoomBy(f.scope, 1);
  assert.equal(f.model.movePinch(next, .8, 310, 160), false); assert.deepEqual(plain(f.model.view()), expected(2));
});

test('invalid gesture numbers and unusable viewport sizes cannot publish a corrupt transform', () => {
  for (const value of [NaN, Infinity, -Infinity, 0, -1]) {
    const f = fixture(), p = f.model.beginPinch(f.scope, 1, 310, 160);
    assert.equal(f.model.movePinch(p, value, 310, 160), false); assert.deepEqual(plain(f.model.view()), expected());
  }
  for (const size of [NaN, Infinity, 0, -1]) {
    const f = fixture('A', size, 320); assert.equal(f.model.beginPan(f.scope, 1, 0, 0).id, 0);
  }
  const f = fixture(); assert.equal(f.model.beginPan(f.scope, 3, 0, 0).id, 0);
  assert.equal(f.model.beginPan(f.scope, 1, NaN, 0).id, 0); assert.equal(f.model.zoomBy(f.scope, NaN), false);
});

test('returned view and scope snapshots cannot mutate the owned transform', () => {
  const f = fixture(), view = f.model.view(), scope = f.model.scope(); view.scale = 99; view.x = 99; scope.token = 'B';
  assert.deepEqual(plain(f.model.view()), expected()); assert.equal(f.model.scope().token, 'A');
});

test('mouse wheel uses exponential scaling about the pointer and respects the existing viewport bounds', () => {
  const f = fixture();
  const scale = Math.exp(20 / 200);
  assert.ok(f.model.zoomWheel(f.scope, -20, 410, 110));
  let v = f.model.view();
  assert.equal(v.scale, scale);
  assert.ok(Math.abs((100 - v.x) / v.scale - 100) < 1e-9);
  assert.ok(Math.abs((-50 - v.y) / v.scale + 50) < 1e-9);
  assert.ok(f.model.zoomWheel(f.scope, 20, 410, 110));
  assert.deepEqual(plain(f.model.view()), expected());
  assert.ok(f.model.zoomWheel(f.scope, -20000, 620, 0));
  v = f.model.view();
  assert.deepEqual(plain(v), expected(2.5, -465, 240));
  assert.equal(f.model.zoomWheel(f.scope, -20, 621, 100), false);
  assert.equal(f.model.zoomWheel(f.scope, NaN, 310, 160), false);
  assert.deepEqual(plain(f.model.view()), plain(v));
});

test('released pan reaches Flutter friction endpoint with deceleration and viewport clipping', () => {
  const f = fixture();
  assert.equal(f.model.startPanInertia(f.scope, 800, 0), undefined, 'identity has no panning range');
  f.model.zoomBy(f.scope, 1);
  assert.equal(f.model.startPanInertia(f.scope, 49, 0), undefined, 'slow release does not fling');
  const ticket = f.model.startPanInertia(f.scope, 800, -400);
  assert.ok(ticket);
  const duration = Math.round(1000 * Math.log(10 / Math.hypot(800, 400)) / Math.log(0.0000135 / 100));
  const endX = 800 / -Math.log(0.0000135);
  const endY = -400 / -Math.log(0.0000135);
  assert.ok(f.model.advancePanInertia(ticket, duration / 2));
  assert.ok(Math.abs(f.model.view().x - endX * .75) < 1e-9);
  assert.ok(Math.abs(f.model.view().y - endY * .75) < 1e-9);
  assert.equal(f.model.advancePanInertia(ticket, duration), false);
  assert.ok(Math.abs(f.model.view().x - endX) < 1e-9);
  assert.ok(Math.abs(f.model.view().y - endY) < 1e-9);
  const boundary = f.model.startPanInertia(f.scope, 0, 8000);
  assert.ok(boundary);
  assert.equal(f.model.advancePanInertia(boundary, 500), false);
  assert.equal(f.model.view().y, 160);
  assert.equal(f.model.startPanInertia(f.scope, 0, 500), undefined);
});

test('a fresh gesture, reset, wheel or preview invalidation supersedes a released pan', () => {
  for (const stop of [
    f => f.model.beginPan(f.scope, 2, 0, 0),
    f => f.model.beginPinch(f.scope, 1, 310, 160),
    f => f.model.reset(f.scope),
    f => f.model.zoomWheel(f.scope, -20, 310, 160),
    f => f.model.setReady(f.scope.token, false),
    f => f.model.resize(f.scope.token, 400, 250),
  ]) {
    const f = fixture();
    f.model.zoomBy(f.scope, 1);
    const old = f.model.startPanInertia(f.scope, 1200, -100);
    assert.ok(old);
    f.model.advancePanInertia(old, 16);
    stop(f);
    const latest = plain(f.model.view());
    assert.equal(f.model.advancePanInertia(old, 80), false);
    assert.deepEqual(plain(f.model.view()), latest);
  }
});

test('pinch release derives the signed slope from the recent scale samples and drops a paused gesture', () => {
  for (const sign of [-1, 1]) {
    const f = fixture();
    f.model.zoomBy(f.scope, .5);
    const p = f.model.beginPinch(f.scope, 1.1, 450, 180, 1000);
    for (const ms of [20, 40, 60]) {
      const seconds = ms / 1000;
      const factor = 1 + sign * (2 * seconds + 3 * seconds * seconds);
      assert.ok(f.model.movePinch(p, 1.1 * factor, 450, 180, 1000 + ms));
    }
    assert.ok(Math.abs(f.model.pinchReleaseVelocity(p, 1068) - sign * 2.36) < 1e-9);
    assert.equal(f.model.pinchReleaseVelocity(p, 1101), 0);
    f.model.cancel(p);
    assert.equal(f.model.pinchReleaseVelocity(p, 1068), 0);
  }
});

test('released pinch follows the Flutter scale curve while keeping its focal point and viewport bounds', () => {
  const f = fixture();
  f.model.zoomBy(f.scope, .5);
  assert.equal(f.model.startScaleInertia(f.scope, .05, 450, 180), undefined);
  const velocity = 3.5;
  const seconds = Math.log(.1 / velocity) / Math.log(.0000135 / 100);
  const target = 1.5 + velocity * (Math.pow(.0000135 * 200, seconds) - 1) / (10 * Math.log(.0000135 * 200));
  const duration = Math.round(seconds * 1000);
  const ticket = f.model.startScaleInertia(f.scope, velocity, 450, 180);
  assert.ok(f.model.advanceScaleInertia(ticket, duration / 2));
  const mid = f.model.view();
  assert.ok(Math.abs(mid.scale - (1.5 + .75 * (target - 1.5))) < 1e-9);
  assert.ok(Math.abs((140 - mid.x) / mid.scale - 140 / 1.5) < 1e-9);
  assert.ok(Math.abs((20 - mid.y) / mid.scale - 20 / 1.5) < 1e-9);
  assert.equal(f.model.advanceScaleInertia(ticket, duration), false);
  assert.ok(Math.abs(f.model.view().scale - target) < 1e-9);
  const inward = f.model.startScaleInertia(f.scope, -50, 450, 180);
  assert.equal(f.model.advanceScaleInertia(inward, 1000), false);
  assert.deepEqual(plain(f.model.view()), expected());
  const outward = f.model.startScaleInertia(f.scope, 160, 450, 180);
  assert.equal(f.model.advanceScaleInertia(outward, 1000), false);
  assert.equal(f.model.view().scale, 2.5);
});

test('pinch frames stop for reduced motion and cannot take back a reset or a new pan', () => {
  for (const stop of [
    f => { f.view.motionEnabled = false; f.view.motionChanged(); f.view.motionEnabled = true; },
    f => f.view.resetFor(f.session),
    f => f.view.panStart(f.session, 1, event({ timestamp: 1190000000 })),
    f => { f.view.foreground = false; f.view.availabilityChanged(); }
  ]) {
    const f = componentFixture();
    const pinch = (ms, scale) => event({ timestamp: ms * 1000000, scale, pinchCenterX: 450 });
    f.view.pinchStart(f.session, pinch(1000, 1));
    f.view.pinchUpdate(f.session, pinch(1020, 1.12));
    f.view.pinchUpdate(f.session, pinch(1040, 1.24));
    f.view.pinchUpdate(f.session, pinch(1060, 1.36));
    f.view.pinchEnd(f.session, pinch(1068, 1.36));
    assert.equal(f.view.zoom, 1.36);
    assert.equal(f.frames.length, 1);
    f.frames.shift().onFrame(1080000000);
    f.frames.shift().onFrame(1130000000);
    assert.ok(f.view.zoom > 1.36);
    const remaining = f.frames.shift();
    stop(f);
    const stopped = transform(f.view);
    remaining.onFrame(1210000000);
    assert.deepEqual(transform(f.view), stopped);
    assert.equal(f.frames.length, 0);
  }
});

test('the image canvas applies mouse update events and advances a released pan only while its owner is foreground', () => {
  const f = componentFixture();
  const wheel = { action: 2, sourceTool: 7, x: 310, y: 160, hasAxis: axis => axis === 0,
    getVerticalAxisValue: () => -20 };
  f.view.wheelFor(f.session, { ...wheel, action: 1 });
  f.view.wheelFor(f.session, { ...wheel, sourceTool: 9 });
  assert.deepEqual(transform(f.view), expected());
  f.view.wheelFor(f.session, wheel);
  assert.equal(f.view.zoom, Math.exp(.1));
  f.view.zoomFor(f.session, .75);
  f.view.panStart(f.session, 1, event());
  f.view.panEnd(f.session, 1, event({ timestamp: 11, offsetX: 20, velocityX: 900, velocityY: 0 }));
  assert.equal(f.view.offsetX, 20);
  assert.equal(f.frames.length, 1);
  f.frames.shift().onFrame(1000000000);
  f.frames.shift().onFrame(1080000000);
  assert.ok(f.view.offsetX > 20);
  const frame = f.frames.shift();
  const stopped = transform(f.view), oldOwner = f.session;
  f.view.foreground = false;
  f.view.availabilityChanged();
  frame.onFrame(1160000000);
  f.view.wheelFor(oldOwner, wheel);
  assert.deepEqual(transform(f.view), stopped);
  assert.equal(f.frames.length, 0);
  f.view.foreground = true;
  f.view.availabilityChanged();
  f.view.motionEnabled = false;
  f.view.panStart(f.session, 1, event());
  f.view.panEnd(f.session, 1, event({ timestamp: 11, offsetX: -5, velocityX: -500, velocityY: 0 }));
  assert.equal(f.view.offsetX, stopped.x - 5);
  assert.equal(f.frames.length, 0);
});

test('actual component only admits status-1 decoded, finite, current exact token and URI', () => {
  const f = componentFixture(); assert.equal(f.view.canInteract(), true);
  f.view.preview = { token: 'B', uri: 'file://verified/B.png', name: 'B' }; f.view.previewChanged();
  f.decode({ loadingStatus: 1, width: 1, height: 1 }); assert.equal(f.view.decoded, false);
  const decode = f.view.completeFor('B', f.view.preview.uri, f.view.epoch);
  decode({ loadingStatus: 0, width: 1, height: 1 }); decode({ loadingStatus: 1, width: NaN, height: 1 });
  assert.equal(f.view.canInteract(), false); decode({ loadingStatus: 1, width: 1, height: 1 });
  assert.equal(f.view.canInteract(), true);
  f.view.preview.uri = 'file://verified/other.png'; decode({ loadingStatus: 1, width: 1, height: 1 });
  assert.equal(f.view.admitted(f.session), false);
});

test('actual component pinch uses moving focal point and actual pan binds a separate ticket', () => {
  const f = componentFixture(), s = f.session;
  f.view.pinchStart(s, event({ pinchCenterX: 450 }));
  f.view.pinchUpdate(s, event({ timestamp: 11, scale: 2, pinchCenterX: 500, pinchCenterY: 200 }));
  assert.deepEqual(transform(f.view), expected(2, -90, 40));
  f.view.panStart(s, 2, event({ timestamp: 12 })); f.view.panUpdate(s, 2, event({ timestamp: 13, offsetX: 200 }));
  assert.deepEqual(transform(f.view), expected(2, -90, 40));
  f.view.pinchEnd(s, event({ timestamp: 14, scale: 2, pinchCenterX: 500, pinchCenterY: 200 }));
  f.view.panStart(s, 1, event({ timestamp: 15 })); f.view.panEnd(s, 1, event({ timestamp: 16, offsetX: 20 }));
  assert.deepEqual(transform(f.view), expected(2, -70, 40));
});

test('actual component former preview callbacks cannot alter or fail the next preview', () => {
  const f = componentFixture(), old = f.session;
  const failed = f.view.failureFor(old.token, old.uri, old.epoch);
  f.view.pinchStart(old, event());
  f.view.preview = { token: 'B', uri: 'file://verified/B.png', name: 'B' }; f.view.previewChanged();
  f.view.completeFor('B', f.view.preview.uri, f.view.epoch)({ loadingStatus: 1, width: 40, height: 80 });
  const current = f.session; f.view.zoomFor(current, .5);
  f.view.pinchEnd(old, event({ timestamp: 20, scale: 2.5 })); f.view.zoomFor(old, 1); f.view.resetFor(old); failed();
  f.decode({ loadingStatus: 1, width: 40, height: 80 });
  assert.deepEqual(transform(f.view), expected(1.5)); assert.equal(f.view.decodeFailed, false);
});

test('actual component geometry replacement revokes old gesture closures while retaining decode identity', () => {
  const f = componentFixture(), old = f.session; f.view.pinchStart(old, event());
  f.view.contentWidth = 320; f.view.contentHeight = 620; f.view.geometryChanged();
  f.view.zoomFor(f.session, 1); f.view.pinchEnd(old, event({ timestamp: 20, scale: 2.5 })); f.view.resetFor(old);
  assert.deepEqual(transform(f.view), expected(2)); assert.equal(f.view.decoded, true);
});

test('actual component owner replacement changes its real ForEach key even if geometry and availability are unchanged', () => {
  const f = componentFixture(), original = f.session; f.view.geometryChanged();
  const geometry = f.session; assert.notEqual(geometry.key(), original.key());
  f.view.availabilityChanged(); assert.notEqual(f.session.key(), geometry.key());
  assert.equal(f.view.admitted(geometry), false); assert.equal(f.view.admitted(f.session), true);
  assert.match(previewSource, /\(session: ImagePreviewSession\): string => session\.key\(\)/);
});

test('actual component foreground resume replaces callback owner and retains the current transform', () => {
  const f = componentFixture(), old = f.session; f.view.zoomFor(old, 1); f.view.panStart(old, 1, event());
  f.view.visibilityFor(old, false); f.view.panUpdate(old, 1, event({ timestamp: 11, offsetX: 100 }));
  assert.equal(f.view.canInteract(), false); f.view.visibilityFor(old, true);
  assert.notEqual(f.session, old); f.view.panStart(old, 1, event({ timestamp: 12 }));
  f.view.panEnd(old, 1, event({ timestamp: 13, offsetX: 100 }));
  f.view.panStart(f.session, 1, event({ timestamp: 14 }));
  f.view.panEnd(f.session, 1, event({ timestamp: 15, offsetX: 20 }));
  assert.deepEqual(transform(f.view), expected(2, 20, 0));
});

test('actual component read loading/failure revokes former owner without resetting to another resource', () => {
  for (const blocker of ['loading', 'failure']) {
    const f = componentFixture(), old = f.session; f.view.zoomFor(old, 1); f.view.pinchStart(old, event());
    f.view[blocker] = blocker === 'loading' ? true : 'original source failed'; f.view.availabilityChanged();
    f.view.pinchEnd(old, event({ timestamp: 12, scale: 2.5 })); assert.equal(f.view.canInteract(), false);
    f.view[blocker] = blocker === 'loading' ? false : ''; f.view.availabilityChanged();
    f.view.resetFor(old); assert.deepEqual(transform(f.view), expected(2));
    f.view.resetFor(f.session); assert.deepEqual(transform(f.view), expected());
  }
});

test('actual component current decode failure stops gestures and preserves the original verified export', () => {
  const f = componentFixture(), s = f.session, original = plain(f.view.preview);
  f.view.zoomFor(s, 1); f.view.pinchStart(s, event()); f.view.failureFor(s.token, s.uri, s.epoch)();
  f.view.pinchEnd(s, event({ timestamp: 20, scale: 2.5 })); f.decode({ loadingStatus: 1, width: 10, height: 10 });
  assert.equal(f.view.decodeFailed, true); assert.equal(f.view.canInteract(), false);
  assert.deepEqual(transform(f.view), expected()); assert.deepEqual(plain(f.view.preview), original);
});

test('actual component disappearance rejects source, gesture, reset and visibility late callbacks', () => {
  const f = componentFixture(), s = f.session, fail = f.view.failureFor(s.token, s.uri, s.epoch);
  f.view.pinchStart(s, event()); f.view.aboutToDisappear();
  f.view.pinchEnd(s, event({ timestamp: 20, scale: 2.5 })); f.view.resetFor(s); f.view.visibilityFor(s, true); fail();
  f.decode({ loadingStatus: 1, width: 10, height: 10 }); assert.equal(f.view.canInteract(), false);
  assert.deepEqual(transform(f.view), expected());
});

test('actual component timestamp fences prevent queued old pan end/cancel from borrowing a new ticket', () => {
  const f = componentFixture(), s = f.session; f.view.zoomFor(s, 1);
  f.view.panStart(s, 1, event({ timestamp: 100 })); f.view.panStart(s, 1, event({ timestamp: 200 }));
  f.view.panEnd(s, 1, event({ timestamp: 150, offsetX: 310 }));
  f.view.panCancel(s, 1, event({ timestamp: 160 }));
  f.view.panEnd(s, 1, event({ timestamp: 210, offsetX: 20 })); assert.deepEqual(transform(f.view), expected(2, 20, 0));
});

test('actual component timestamp fences prevent queued old pinch end/cancel from borrowing a new ticket', () => {
  const f = componentFixture(), s = f.session;
  f.view.pinchStart(s, event({ timestamp: 100 })); f.view.pinchStart(s, event({ timestamp: 200 }));
  f.view.pinchEnd(s, event({ timestamp: 150, scale: 2.5 })); f.view.pinchCancel(s, event({ timestamp: 160 }));
  f.view.pinchEnd(s, event({ timestamp: 210, scale: 2 })); assert.deepEqual(transform(f.view), expected(2));
});
