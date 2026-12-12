'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const read = file => fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets', file), 'utf8').replace(/\r\n/g, '\n');
const media = read('pages/AttachmentMediaPreview.ets');
const image = read('pages/AttachmentImagePreview.ets');

test('device checks read native icon-only buttons without treating an unknown icon as paused', () => {
  const { mediaControlLabel } = require('./media-control-label.cjs');
  for (const [icon, label] of [['\ue4cb', '播放'], ['\ue47c', '暂停'], ['\ue2cb', '全屏'], ['\ue2cc', '退出全屏']]) {
    assert.equal(mediaControlLabel({ children: [{ attributes: { text: '', originalText: icon } }] }), label);
    assert.equal(mediaControlLabel({ children: [{ text: icon }] }), label);
    assert.equal(mediaControlLabel({ accessibilityText: label }), label);
  }
  assert.equal(mediaControlLabel({ text: 'Ⅱ' }), '暂停');
  assert.equal(mediaControlLabel({ text: '▷' }), '播放');
  assert.equal(mediaControlLabel({ text: '?' }), undefined);
  assert.throws(() => mediaControlLabel({ accessibilityText: '暂停', children: [{ text: '\ue4cb' }] }), /Conflicting/);
});

// Run the same action guards used by the ArkUI buttons against real playback states.
const methods = media.slice(media.indexOf('  private failed()'), media.indexOf('  private bindSurface('))
  + media.slice(media.indexOf('  private feedbackLabel()'), media.indexOf('  @Builder\n  VideoCanvas('));
const result = ts.transpileModule(read('model/AttachmentPlayback.ets') + '\nexport class Controls {\n' + methods + '\n}', {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual(result.diagnostics.filter(d => d.category === ts.DiagnosticCategory.Error), []);
const api = {};
vm.runInNewContext(result.outputText, { exports: api });

function controls() {
  const calls = [];
  const view = Object.assign(new api.PlaybackView(), { token: 'current', phase: 'prepared' });
  const buttons = Object.assign(new api.Controls(), {
    view, alive: true, loading: false, failure: '',
    controlsVisibility: { interact: token => calls.push(['interact', token]) },
    onToggle: token => calls.push(['toggle', token]),
    t: value => value
  });
  return { buttons, calls, view };
}

test('only the current playable token reveals controls and toggles playback', () => {
  const { buttons, calls, view } = controls();
  buttons.togglePlayback('old');
  view.busy = true;
  buttons.togglePlayback('current');
  view.busy = false;
  view.surfaceReady = false;
  buttons.togglePlayback('current');
  view.surfaceReady = true;
  buttons.alive = false;
  buttons.togglePlayback('current');
  assert.deepEqual(calls, []);
  buttons.alive = true;
  buttons.togglePlayback('current');
  assert.deepEqual(calls, [['interact', 'current'], ['toggle', 'current']]);
});

test('old, empty, loading, failed or retiring previews cannot switch fullscreen', () => {
  const { buttons, view, calls } = controls();
  assert.equal(buttons.canSwitchFullscreen('current'), true);
  assert.equal(buttons.canSwitchFullscreen('old'), false);
  view.token = '';
  assert.equal(buttons.canSwitchFullscreen(''), false);
  buttons.togglePlayback('');
  view.token = 'current';
  for (const [loading, failure, phase] of [[true, '', 'prepared'], [false, 'unreadable', 'prepared'],
    [false, '', 'failed'], [false, '', 'cleanup_failed'], [false, '', 'closing']]) {
    Object.assign(buttons, { loading, failure });
    view.phase = phase;
    assert.equal(buttons.canSwitchFullscreen('current'), false);
    buttons.togglePlayback('current');
  }
  assert.deepEqual(calls, []);
});

test('seek feedback keeps the signed delta and preview clock independent of the glyph', () => {
  const { buttons, view } = controls();
  view.durationMs = 81000;
  buttons.gestureFeedback = { deltaMs: -10000, value: 3000 };
  assert.equal(buttons.feedbackLabel(), '−10秒\n0:03 / 1:21');
  buttons.gestureFeedback = { deltaMs: 20000, value: 66000 };
  assert.equal(buttons.feedbackLabel(), '+20秒\n1:06 / 1:21');
});

test('media icons match the Flutter controls and keep localized button names', () => {
  assert.ok(media.includes("this.view.phase === 'playing' ? 0xe47c : 0xe4cb"));
  assert.ok(media.includes("this.t(this.view.phase === 'playing' ? '暂停' : '播放')"));
  assert.ok(media.includes("this.fullscreen ? 0xe2cc : 0xe2cb"));
  assert.ok(media.includes("this.t(this.fullscreen ? '退出全屏' : '全屏')"));
  assert.ok(media.includes('this.gestureFeedback.deltaMs < 0 ? 0xe259 : 0xe258'));
  assert.ok(media.includes('.trackThickness(2.4).blockSize({ width: 12.8, height: 12.8 })'));
  assert.ok(media.includes('.hitTestBehavior(this.controlsVisible ? HitTestMode.Transparent : HitTestMode.BLOCK_DESCENDANTS)'));
  assert.ok(media.includes(".id('attachment-audio-canvas').opacity(this.controlsVisible ? 0 : 1)"));
});

test('image and PDF zoom share the reserved toolbar height and describe the current percentage', () => {
  const bar = image.slice(image.indexOf('  ImageControls(session:'), image.indexOf('class ImagePreviewSession'));
  for (const [glyph, label] of [['0xe6fe', '缩小'], ['0xe6fd', '放大']]) {
    assert.ok(bar.includes("String.fromCodePoint(" + glyph + ")).fontFamily('MorrowIcons')"));
    assert.ok(bar.includes(".accessibilityText(this.t('" + label + "'))"));
  }
  assert.ok(bar.includes("this.t('重置缩放') + ' · ' + Math.round(this.zoom * 100).toString() + '%'"));
  assert.ok(bar.includes('}.height(40).constraintSize({ maxWidth: this.contentWidth })'));
  assert.ok(bar.includes('this.admitted(session) && this.zoom > 1'));
  assert.ok(bar.includes('this.admitted(session) && this.zoom < 2.5'));
});
