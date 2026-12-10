'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const root = path.resolve(__dirname, '../entry/src/main/ets');
function load(source, imports = {}, globals = {}) {
  const output = ts.transpileModule(source, {
    reportDiagnostics: true,
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
  });
  assert.deepEqual(output.diagnostics.filter(item => item.category === ts.DiagnosticCategory.Error), []);
  const context = { exports: {}, require: name => imports[name], ...globals };
  vm.runInNewContext(output.outputText, context);
  return context.exports;
}
const appearance = load(fs.readFileSync(path.join(root, 'model/Appearance.ets'), 'utf8'));
const { switchPaint } = load(fs.readFileSync(path.join(root, 'model/SwitchPaint.ets'), 'utf8'), { './Appearance': appearance });
const source = fs.readFileSync(path.join(root, 'pages/StyledSwitch.ets'), 'utf8');
const methods = source.slice(source.indexOf('const trackWidth'), source.indexOf('  @Builder\n  private ToggleControl()'))
  .replace('@Component\nexport struct', 'export class').replace(/@(?:Prop|Watch\('[^']+'\)|State) /g, '');
const { StyledSwitch } = load(methods + '}', {}, { ...appearance, switchPaint });

test('switch palettes match Windows outline widths and the neumorphic inset', () => {
  const paint = (style, checked, enabled, dark = false) => switchPaint(
    { ...appearance.defaultInputAppearance, style, dark, depth: 1.5 }, '#F9F8FC', '#302D43', '#777184', checked, enabled);
  assert.deepEqual(Array.from(appearance.visualStyles, style => paint(style, false, true).outlineWidth), [2, 0, 1, 1, 1, 2, 2.5]);
  assert.equal(paint('flat', true, true).outlineWidth, 0);
  assert.equal(paint('industrial', true, true).glyph, 0xf00b8);
  assert.equal(paint('brutalist', false, true).glyph, 0xf01dc);
  const enabled = paint('neumorphism', false, true);
  const selected = paint('neumorphism', true, true);
  const disabled = paint('neumorphism', false, false, true);
  assert.notEqual(enabled.track, selected.track);
  assert.equal(enabled.insetDepth, 3);
  assert.equal(enabled.recess, 1);
  assert.equal(disabled.recess, .42);
  assert.equal(disabled.darkness, 1);
  assert.equal(disabled.track.substring(0, 3), '#6b');
});

test('native switch retains the confirmed value after rejected and delayed requests', () => {
  const requested = [];
  const view = Object.assign(new StyledSwitch(), { onChange: value => requested.push(value) });
  view.aboutToAppear();
  view.nativeChecked = true;
  view.request(true);
  assert.deepEqual(requested, [true]);
  assert.equal(view.nativeChecked, false);

  view.controlEnabled = false;
  view.nativeChecked = true;
  view.request(true);
  assert.equal(view.nativeChecked, false);
  assert.deepEqual(requested, [true]);

  view.checked = true;
  view.syncValue();
  assert.equal(view.nativeChecked, true);
  view.request(true);
  assert.deepEqual(requested, [true]);
});
