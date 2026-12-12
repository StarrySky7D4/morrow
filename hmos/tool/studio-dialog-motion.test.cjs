'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { member, source: pageSource } = require('./index-appearance-test-harness.cjs');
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

const pageMethods = [
  'studioDialogsAnimate', 'beginStudioExit', 'finishStudioExit', 'revokeEditorView',
  'studioDialogWidth', 'studioDialogHeight', 'attachmentPreviewIsMedia', 'attachmentPreviewIsDocument',
  'attachmentPreviewWidth', 'attachmentPreviewContentWidth',
  'attachmentPreviewCanvasHeight', 'attachmentImageControlHeight', 'attachmentPreviewPreferredHeight', 'resizeAttachmentPreview',
  'previewAttachment', 'attachmentTileActionId', 'attachmentPreviewExiting', 'requestAttachmentPreviewClose',
  'attachmentSourceCheck', 'attachmentOperation', 'canUseAttachmentActions',
  'closeAttachmentPreview', 'attachmentPreviewCloseLabel', 'restoreAttachmentFocus',
  'updateAttachmentScreen',
  'canOpenPreviewExternally', 'requestAttachmentFallback', 'openAttachmentAfterPreview',
];
const pageExports = {};
const dialogFocusFrame = pageSource.match(/^class AfterLayoutFrame extends FrameCallback \{\r?\n[\s\S]*?^\}/m)?.[0];
assert.ok(dialogFocusFrame);
vm.runInNewContext(compile(`${dialogFocusFrame}\nexport class ActualPage {
${pageMethods.map(name => member(name)).join('\n')}
${member('restoreTaskRenameFocus')}
}`), { exports: pageExports, FrameCallback: class {}, pdfPageControlsHeight: 44,
  attachmentPreviewable: () => true, attachmentPreviewKind: () => 'image' });

test('closing task rename restores the opener after rendering only on the original card', () => {
  const frames = [], focused = [];
  const page = Object.assign(new pageExports.ActualPage(), {
    pageAlive: true, foreground: true, detailId: 'card', studioClosing: '',
    current() { return { id: this.detailId }; },
    topStudioDialog() { return 'detail'; },
    getUIContext: () => ({
      postFrameCallback: frame => frames.push(frame),
      getFocusController: () => ({ requestFocus: id => focused.push(id) })
    })
  });
  page.restoreTaskRenameFocus('task', '');
  frames[0].onFrame(1);
  assert.deepEqual(focused, []);
  frames[0].onIdle(1);
  assert.deepEqual(focused, ['detail-task-rename:task']);
  page.restoreTaskRenameFocus('other-task', '');
  page.detailId = 'other-card';
  frames[1].onIdle(1);
  assert.deepEqual(focused, ['detail-task-rename:task']);
});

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

function attachment() {
  const events = [];
  const screen = [];
  const preview = { token: 'verified-file' };
  const page = Object.assign(new pageExports.ActualPage(), {
    pageAlive: true, foreground: true, textureMotionReduced: false, studioClosing: '',
    attachmentWorking: true, attachmentPreviewOpen: true, attachmentPreviewEpoch: 51, attachmentPreviewLoading: true,
    attachmentPreviewClosing: false, attachmentPreviewFailure: '', attachmentPreviewKind: 'video',
    attachmentPreviewFrameHeight: -1,
    attachmentPreview: preview, attachmentFiles: {}, mediaFullscreen: false, ready: true, fileOpen: {},
    attachmentPreviewSource: () => true, t: text => text,
    fileOpenState: { retained: false, busy: false, can_open_default: true },
    mediaView: { phase: 'paused', keepScreenOn: false }, fullscreenState: { phase: 'idle' },
    attachmentScreen: { set: enabled => screen.push(enabled) },
    glassBorder: () => ({ width: 1 }),
    fullscreen: { async exit() { events.push('restore-window'); } },
    mediaPlayback: { async dispose() { events.push('dispose-player'); } },
    async releaseImageToken(token) { events.push('release-' + token); },
  });
  return { page, events, preview, screen };
}

test('attachment preview uses the measured frame to size its interactive canvas', () => {
  const { page } = attachment();
  page.viewportWidth = 1107;
  page.viewportHeight = 740;
  assert.equal(page.attachmentPreviewContentWidth(), 410);
  assert.equal(page.attachmentPreviewPreferredHeight(), 320);
  assert.equal(page.attachmentPreviewCanvasHeight(), 320);
  page.viewportWidth = 440;
  assert.equal(page.attachmentPreviewContentWidth(), 350);
  page.attachmentPreviewKind = 'image';
  assert.equal(page.attachmentPreviewCanvasHeight(), 320);
  assert.equal(page.attachmentPreviewPreferredHeight(), 360);
  page.viewportHeight = 430;
  page.resizeAttachmentPreview(109.4);
  assert.equal(page.attachmentPreviewCanvasHeight(), 69);
  assert.equal(page.attachmentPreviewPreferredHeight(), 360);
  page.resizeAttachmentPreview(Number.NaN);
  assert.equal(page.attachmentPreviewCanvasHeight(), 69);
  page.attachmentPreviewKind = 'video';
  page.mediaFullscreen = true;
  page.viewportWidth = 760;
  assert.equal(page.attachmentPreviewContentWidth(), 760);
  assert.equal(page.attachmentPreviewPreferredHeight(), 430);
  page.resizeAttachmentPreview(315);
  assert.equal(page.attachmentPreviewCanvasHeight(), 430);
  page.mediaFullscreen = false;
  assert.equal(page.attachmentPreviewCanvasHeight(), 315);
});

test('the attachment layer stops input on exit and retains its verified source until player release settles', async () => {
  const { page, events, preview, screen } = attachment();
  let allowDispose;
  const wait = new Promise(resolve => { allowDispose = resolve; });
  let allowFileRelease;
  const fileRelease = new Promise(resolve => { allowFileRelease = resolve; });
  page.mediaPlayback.dispose = async () => { events.push('dispose-player'); await wait; };
  page.releaseImageToken = async token => { events.push('release-' + token); await fileRelease; };
  page.mediaView.keepScreenOn = true;
  page.updateAttachmentScreen();
  page.requestAttachmentPreviewClose();
  assert.deepEqual(screen, [true, false]);
  assert.equal(page.studioClosing, 'attachment');
  assert.equal(page.attachmentPreviewExiting(), true);
  assert.equal(page.attachmentPreviewEpoch, 52);
  assert.equal(page.attachmentPreview, preview);
  assert.deepEqual(events, []);
  page.requestAttachmentPreviewClose();
  assert.equal(page.attachmentPreviewEpoch, 52);
  page.finishStudioExit('editor');
  assert.equal(page.studioClosing, 'attachment');
  page.finishStudioExit('attachment');
  page.finishStudioExit('attachment');
  await new Promise(setImmediate);
  assert.deepEqual(events, ['restore-window', 'dispose-player']);
  assert.equal(page.attachmentPreviewExiting(), true);
  assert.equal(page.attachmentPreview, preview);
  allowDispose();
  await new Promise(setImmediate);
  assert.deepEqual(events, ['restore-window', 'dispose-player', 'release-verified-file']);
  assert.equal(page.attachmentPreviewOpen, true);
  assert.equal(page.attachmentPreviewExiting(), true);
  allowFileRelease();
  await new Promise(setImmediate);
  assert.equal(page.attachmentPreviewOpen, false);
  assert.equal(page.attachmentPreviewExiting(), false);
});

function focusableAttachment() {
  const { page, events, preview } = attachment();
  const frames = [], focused = [];
  Object.assign(page, {
    attachmentWorking: false, attachmentPreviewOpen: false, attachmentPreview: undefined,
    detailId: 'original', libraryScope: 'lib', attachmentFiles: { async previewFile() { return preview; } },
    topStudioDialog() { return this.attachmentPreviewOpen ? 'attachment' : 'detail'; },
    attachmentReadCommand() { return {}; },
    attachmentReadRequest() { return 'scoped verified read'; },
    getUIContext() {
      return { postFrameCallback: frame => frames.push(frame),
        getFocusController: () => ({ requestFocus: id => focused.push(id) }) };
    }
  });
  return { page, events, preview, frames, focused };
}

test('attachment focus waits for a cancelled read to release its file and re-enable the tile', async () => {
  const { page, events, preview, frames, focused } = focusableAttachment();
  let finishRead;
  page.attachmentFiles.previewFile = () => new Promise(resolve => { finishRead = resolve; });
  const opening = page.previewAttachment({ id: 'image', name: 'image.png' }, { id: 'original' }, undefined, true);
  page.requestAttachmentPreviewClose();
  page.finishStudioExit('attachment');
  await new Promise(setImmediate);
  assert.equal(page.attachmentPreviewOpen, false);
  assert.equal(frames.length, 0);
  finishRead(preview);
  await opening;
  assert.deepEqual(events, ['restore-window', 'dispose-player', 'release-verified-file']);
  assert.equal(frames.length, 1);
  frames[0].onFrame(1);
  assert.deepEqual(focused, []);
  frames[0].onIdle(1);
  assert.deepEqual(focused, ['attachment-preview:image']);
});

test('old attachment focus cannot transfer to another card or steal focus from a newer preview', async () => {
  const { page, frames, focused } = focusableAttachment();
  const asset = { id: 'image', name: 'image.png' };
  const card = { id: 'original' };
  await page.previewAttachment(asset, card, undefined, true);
  await page.closeAttachmentPreview(true);
  page.detailId = 'replacement';
  frames[0].onIdle(1);
  assert.deepEqual(focused, []);
  page.detailId = 'original';
  await page.previewAttachment(asset, card, undefined, true);
  await page.closeAttachmentPreview(true);
  await page.previewAttachment(asset, card, undefined, true);
  frames[1].onIdle(1);
  assert.deepEqual(focused, []);
});

test('an unconfirmed disposal reopens the same attachment and permits an explicit close retry', async () => {
  const { page, events, preview } = attachment();
  page.mediaFullscreen = true;
  page.mediaPlayback.dispose = async () => {
    events.push('dispose-failed');
    page.mediaView.phase = 'cleanup_failed';
    throw new Error('native release unconfirmed');
  };
  page.requestAttachmentPreviewClose();
  assert.equal(page.studioClosing, '');
  assert.equal(page.attachmentPreviewExiting(), true);
  await new Promise(setImmediate);
  assert.deepEqual(events, ['restore-window', 'dispose-failed']);
  assert.equal(page.attachmentPreview, preview);
  assert.equal(page.attachmentPreviewOpen, true);
  assert.equal(page.attachmentPreviewExiting(), false);
  assert.equal(page.attachmentPreviewCloseLabel(), '重试关闭');
});

test('media fallback waits for dialog exit and verified preview release before opening', async () => {
  const { page, events, preview } = attachment();
  page.attachmentWorking = false;
  page.mediaView = { token: preview.token, phase: 'failed' };
  page.attachmentPreviewFallback = async () => { events.push('open-system'); };
  let allowRelease;
  const releasing = new Promise(resolve => { allowRelease = resolve; });
  page.releaseImageToken = async token => { events.push('release-' + token); await releasing; };
  assert.equal(page.canOpenPreviewExternally(), true);
  page.requestAttachmentFallback();
  assert.equal(page.canOpenPreviewExternally(), false);
  page.requestAttachmentFallback();
  assert.deepEqual(events, []);
  page.finishStudioExit('attachment');
  await new Promise(setImmediate);
  assert.deepEqual(events, ['restore-window', 'dispose-player', 'release-verified-file']);
  allowRelease();
  await new Promise(setImmediate);
  assert.deepEqual(events, ['restore-window', 'dispose-player', 'release-verified-file', 'open-system']);
  assert.equal(page.attachmentPreviewOpen, false);
});

test('verified PDF and DOCX previews keep the default application route available', () => {
  for (const kind of ['pdf', 'docx']) {
    const { page } = attachment();
    page.attachmentWorking = false;
    page.attachmentPreviewKind = kind;
    page.mediaView = { phase: 'idle' };
    page.attachmentPreviewFallback = async () => {};
    assert.equal(page.canOpenPreviewExternally(), true);
    // AttachmentOpen.snapshot() allows independent external readers while slots remain.
    page.fileOpenState.retained = true;
    assert.equal(page.canOpenPreviewExternally(), true);
    page.fileOpenState.can_open_default = false;
    assert.equal(page.canOpenPreviewExternally(), false);
    page.requestAttachmentFallback();
    assert.equal(page.studioClosing, '');
  }
});

test('media fallback does not carry an ambiguous or stale preview through to another app', async () => {
  for (const outcome of ['unconfirmed release', 'replacement', 'background']) {
    const { page, events, preview } = attachment();
    page.attachmentWorking = false;
    page.mediaView = { token: 'stale', phase: 'failed' };
    page.attachmentPreviewFallback = async () => { events.push('open-system'); };
    page.requestAttachmentFallback();
    assert.equal(page.studioClosing, '');
    page.mediaView.token = preview.token;
    page.mediaPlayback.dispose = async () => {
      if (outcome === 'unconfirmed release') { throw new Error('release unconfirmed'); }
      if (outcome === 'replacement') { page.attachmentPreviewEpoch++; }
      if (outcome === 'background') { page.foreground = false; }
    };
    page.requestAttachmentFallback();
    assert.equal(page.studioClosing, 'attachment', outcome);
    page.finishStudioExit('attachment');
    await new Promise(setImmediate);
    assert.ok(!events.includes('open-system'), outcome);
  }
});
