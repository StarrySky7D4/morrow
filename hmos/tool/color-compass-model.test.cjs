'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function compile(source, bindings = {}) {
  const result = ts.transpileModule(source, {
    reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  });
  assert.deepEqual(result.diagnostics.filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
  const context = { ...bindings, exports: {} };
  vm.runInNewContext(result.outputText, context);
  return context.exports;
}

const model = compile(fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/model/ColorCompass.ets'), 'utf8'));
const { parseCompassHex, hsvFromHex, hexFromHsv, hsvFromWheel } = model;
const methods = ['paneRoute', 'rememberPaneFocus', 'foregroundSurfaceAvailable', 'topStudioDialog', 'studioDialogsAnimate',
  'beginStudioExit', 'finishStudioExit', 'themePalette', 'themeOverridesMaterials', 'applyThemeView', 'editingOwnMaterial',
  'colorTargetAvailable', 'openColorCompass', 'colorCompassEditable', 'revokeColorCompass', 'selectCompassColor',
  'editCompassHex', 'submitCompassHex', 'closeColorCompass'];
const { ActualCompass } = compile('export class ActualCompass {\n' + methods.map(name => member(name)).join('\n') + '\n}', model);

function fixture(overrides = {}) {
  const changes = [];
  const view = Object.assign(new ActualCompass(), {
    ready: true, foreground: true, pageAlive: true, section: '概览', libraryScope: 'fixture',
    settingsOpen: true, settingsPage: '设置', musicView: { lyricsOpen: false }, themeView: {},
    themeColor: '#7662BA', solid: '#E5DEF0', canvasBackground: '纯色', compassThemePreview: '',
    studioClosing: '', textureMotionReduced: false, materialDraft: { id: 'hero', color: '#916092', enabled: true, follow: '' },
    accent: () => '#7662BA',
    surface: () => '#FFFFFF',
    finishGlassPaint() {},
    syncTextureCanvas() {},
    releaseStudioInput() {},
    animateGlass(update) { update(); },
    persistAppearance() { changes.push(['preferences', this.themeColor, this.solid]); },
    changeMaterial(key, color) { changes.push(['material-draft', key, color, this.materialDraft.id]); }
  }, overrides);
  return { view, changes };
}

test('HEX round trips survive switching to HSV and accept the Flutter hex grammar', () => {
  for (const hex of ['#000000', '#FFFFFF', '#808080', '#FFE831', '#00FFFF', '#A125FF', '#7662BA', '#012C07']) {
    assert.equal(hexFromHsv(hsvFromHex(hex)), hex);
  }
  assert.equal(parseCompassHex('  a1b2c3 '), '#A1B2C3');
  for (const input of ['#123', '##a1b2c3', '1122 33', '#12345678', '#GGGGGG']) {
    assert.equal(parseCompassHex(input), undefined);
  }
});

test('wheel selection keeps hue and saturation when the brightness reaches zero', () => {
  const black = hsvFromWheel({ hue: 40, saturation: 1, value: 0 }, 116, 222, 232);
  assert.equal(black.hue, 90);
  assert.equal(black.saturation, 1);
  assert.equal(hexFromHsv(black), '#000000');
  assert.equal(hexFromHsv({ ...black, value: 1 }), '#80FF00');
  assert.equal(hsvFromWheel(black, 116, 116, 232).saturation, 0);
});

test('theme HEX preview leaves saved input separate, and apply commits exactly once after the exit', () => {
  const { view, changes } = fixture();
  view.openColorCompass('theme', 'theme-color-compass');
  view.editCompassHex('2da561');
  assert.equal(view.compassThemePreview, '');
  view.submitCompassHex(false);
  assert.equal(view.compassHex, '#2DA561');
  assert.equal(view.compassThemePreview, '#2DA561');
  assert.equal(view.themeColor, '#7662BA');
  view.submitCompassHex(true);
  assert.deepEqual(changes, []);
  view.finishStudioExit('color-compass');
  view.finishStudioExit('color-compass');
  assert.equal(view.compassThemePreview, '');
  assert.deepEqual(changes, [['preferences', '#2DA561', '#E5DEF0']]);
});

test('invalid and composing HEX input cannot publish a color', () => {
  const { view, changes } = fixture();
  view.openColorCompass('theme', 'theme-color-compass');
  view.editCompassHex('bad');
  view.submitCompassHex(true);
  assert.equal(view.compassHexInvalid, true);
  view.editCompassHex('112233', { value: '112233' });
  view.submitCompassHex(true);
  assert.equal(view.studioClosing, '');
  assert.equal(view.compassThemePreview, '');
  assert.deepEqual(changes, []);
});

test('cancellation and an intervening theme change discard the preview and the pending apply', () => {
  for (const interrupted of [false, true]) {
    const { view, changes } = fixture();
    view.openColorCompass('theme', 'theme-color-compass');
    view.selectCompassColor(hsvFromHex('#DD1100'));
    if (interrupted) {
      view.submitCompassHex(true);
      view.applyThemeView({ presentation: { entry: { digest: 'different', overrideMaterials: true }, description: { light: {} } } });
      view.applyThemeView({});
      assert.equal(view.compassRevoked, true);
    } else {
      view.closeColorCompass();
    }
    view.finishStudioExit('color-compass');
    assert.equal(view.compassThemePreview, '');
    assert.equal(view.themeColor, '#7662BA');
    assert.deepEqual(changes, []);
  }
});

test('solid and material apply affect their own targets, with material still a draft', () => {
  const { view, changes } = fixture();
  view.openColorCompass('solid', 'solid-color-compass');
  view.selectCompassColor(hsvFromHex('#112233'));
  assert.equal(view.compassThemePreview, '');
  assert.equal(view.solid, '#E5DEF0');
  view.submitCompassHex(true);
  view.finishStudioExit('color-compass');
  view.settingsPage = '材质 / 首页引导';
  view.openColorCompass('material', 'material-color-compass');
  view.editCompassHex('445566');
  view.submitCompassHex(true);
  view.finishStudioExit('color-compass');
  assert.deepEqual(changes, [['preferences', '#7662BA', '#112233'], ['material-draft', 'color', '#445566', 'hero']]);
});
