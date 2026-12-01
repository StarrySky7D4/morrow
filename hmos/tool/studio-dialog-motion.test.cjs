'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function compile(source) {
  const result = ts.transpileModule(source, {
    reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
  });
  assert.deepEqual((result.diagnostics || []).filter(d => d.category === ts.DiagnosticCategory.Error), []);
  return result.outputText;
}

const source = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/pages/StudioDialogLayer.ets'), 'utf8');
const layerCode = compile(source.slice(source.indexOf('export struct'), source.indexOf('  build() {'))
  .replace('export struct', 'export class').replace(/@(?:Prop|Watch\('[^']+'\)|State|BuilderParam) /g, '') + '}');

function layer(patch = {}) {
  const exports = {}, animations = [], curves = [], exits = [];
  const createAnimator = config => {
    const animator = { config, play() {}, cancel() { this.onCancel?.(); } };
    animations.push(animator);
    return animator;
  };
  vm.runInNewContext(layerCode, { exports, curves: { cubicBezierCurve(...controls) {
    curves.push(controls);
    return { interpolate: value => value };
  } } });
  const view = Object.assign(new exports.StudioDialogLayer(), {
    getUIContext: () => ({ createAnimator }),
    onExitComplete: () => exits.push('exit')
  }, patch);
  view.aboutToAppear();
  view.shown = true;
  view.sync();
  return { view, animations, curves, exits };
}

test('studio motion opens with the source curves and resumes from the current opacity on interruption', () => {
  const { view, animations, curves, exits } = layer();
  assert.deepEqual(curves, [[.25, .1, .25, 1], [.215, .61, .355, 1]]);
  assert.equal(animations[0].config.duration, 260);
  assert.equal(animations[0].config.begin, 0);
  assert.equal(view.panelScale(), .96);
  animations[0].onFrame(.4);
  view.closing = true;
  view.sync();
  assert.equal(animations[1].config.begin, .4);
  assert.equal(animations[1].config.duration, 104);
  animations[0].onFrame(.9);
  animations[0].onFinish();
  assert.equal(view.progress, .4);
  animations[1].onFrame(.2);
  view.closing = false;
  view.sync();
  assert.equal(animations[2].config.begin, .2);
  animations[1].onFinish();
  animations[2].onFinish();
  assert.equal(view.progress, 1);
  assert.equal(view.panelScale(), 1);
  assert.deepEqual(exits, []);
});

test('reducing motion during exit resolves it once and destruction cancels stale frames', () => {
  const { view, animations, exits } = layer();
  animations[0].onFinish();
  view.closing = true;
  view.sync();
  assert.equal(animations[1].config.duration, 260);
  animations[1].onFrame(.65);
  view.animate = false;
  view.sync();
  assert.equal(view.progress, 0);
  view.aboutToDisappear();
  animations[1].onFrame(.4);
  animations[1].onFinish();
  assert.equal(view.progress, 0);
  assert.deepEqual(exits, ['exit']);
  assert.match(source, /HitTestMode\.Block/);
  assert.match(source, /no-hide-descendants/);
});

const pageMethods = ['studioDialogsAnimate', 'beginStudioExit', 'finishStudioExit', 'revokeEditorView'];
const pageExports = {};
vm.runInNewContext(compile(`export class ActualPage {\n${pageMethods.map(name => member(name)).join('\n')}\n}`), { exports: pageExports });

function editor() {
  const draft = {};
  const page = Object.assign(new pageExports.ActualPage(), {
    pageAlive: true, foreground: true, textureMotionReduced: false, studioClosing: '', editorOpen: true,
    editorViewVisible: true, editorViewRevoked: false, editorViewOwner: 'original', editorDraft: draft, inputReleased: false,
    releaseStudioInput() { this.inputReleased = true; },
    ownsEditorView(owner) { return this.editorViewOwner === owner && this.pageAlive && this.editorOpen && !this.editorViewRevoked; }
  });
  return { page, draft };
}

test('editor exit finishes visually before the existing detach acknowledgement is awaited', async () => {
  const { page, draft } = editor();
  let resolved = false;
  const exiting = page.revokeEditorView(draft).then(result => { resolved = true; return result; });
  assert.equal(page.studioClosing, 'editor');
  assert.equal(page.editorViewVisible, true);
  assert.equal(page.editorDetachResolve, undefined);
  page.finishStudioExit('detail');
  assert.equal(page.editorViewVisible, true);
  page.finishStudioExit('editor');
  await Promise.resolve();
  assert.equal(page.editorViewVisible, false);
  assert.equal(page.editorBoundaryDraft, draft);
  assert.equal(resolved, false);
  assert.equal(page.inputReleased, false);
  page.editorViewRevoked = true;
  page.editorDetachResolve();
  assert.equal(await exiting, true);
  assert.equal(page.inputReleased, true);
});

test('a replaced editor lease is never detached by an older exit callback', async () => {
  const { page, draft } = editor();
  const exiting = page.revokeEditorView(draft);
  page.editorViewOwner = 'replacement';
  page.finishStudioExit('editor');
  assert.equal(await exiting, false);
  assert.equal(page.editorViewVisible, true);
  assert.equal(page.editorDetachResolve, undefined);
  assert.equal(page.inputReleased, false);
});
