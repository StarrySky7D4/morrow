'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const read = file => fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets', file + '.ets'), 'utf8');
const source = read('pages/Index').replace(/\r\n/g, '\n');
const sizing = source.slice(source.indexOf('  private glassModeWidth('), source.indexOf('  @Builder\n  ModeButtons('));
const buttons = source.slice(source.indexOf('  ModeButtons('), source.indexOf('  private visualStyleTitle('))
  .replace(/Flex\((\{ wrap:[\s\S]*?})\) \{/, 'record("Flex", $1, () => {')
  .replace(/(Button|Column)\((.*)\) \{$/gm, 'record("$1", $2, () => {')
  .replace(/^(\s*)}\.width/gm, '$1}).width');
const code = ts.transpileModule(read('model/UiStrings') + '\nexport class Page {\n' + sizing + buttons + '\n}', {
  reportDiagnostics: true, compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual(code.diagnostics.map(d => d.messageText), []);
function harness(language, widths) {
  const nodes = [], saves = [], exports = {};
  function record(type, value, child) {
    const item = { type, value };
    nodes.push(item);
    if (child) child();
    return new Proxy(item, { get: (obj, field, self) => v => { obj[field] = v; return self; } });
  }
  vm.runInNewContext(code.outputText, { exports, record, ForEach: (values, fn) => values.forEach(fn),
    Text: text => record('Text', text), TextAlign: {}, ButtonType: {}, HitTestMode: {},
    FlexAlign: {}, ItemAlign: {}, FlexWrap: {}, LayoutPolicy: {}, LengthMetrics: { vp: x => x }, alpha: () => 0 });
  const page = Object.assign(new exports.Page(), {
    railModeWidth: 213.5, settingsModeWidth: 420, t: s => exports.uiText(s, language),
    mode: '磨砂', fontFamily: 'Current', Glyph() {}, muted() {}, surface() {}, accent() {}, line() {},
    round: x => x, AppearanceControlRelief: id => id, appearanceFocusBox: () => 'focus',
    animateGlass: fn => fn(), persistAppearance() { saves.push(this.mode); },
    getUIContext: () => ({ px2vp: n => n / 2.875, getMeasureUtils: () => ({ measureText(options) {
      assert.equal(options.fontFamily, 'Current');
      assert.equal(options.fontSize, 11);
      const width = widths[options.textContent];
      assert.ok(Number.isFinite(width), options.textContent);
      return width * 2.875;
    } }) })
  });
  function render(full = false) {
    nodes.length = 0;
    page.ModeButtons(full);
    return nodes.filter(n => n.type === 'Button');
  }
  return { page, render, nodes, saves };
}
test('rail shares unused button width and keeps Russian words intact while full settings retain thirds', () => {
  const { page, render, nodes } = harness('ru', {
    'Матовое': 45, 'Прозрачное': 67.3, 'Жидкое стекло': 80, 'Жидкое': 41, 'стекло': 36
  });
  const rail = render().map(n => n.width);
  assert.ok(rail[1] >= 77 && rail[0] >= 54 && rail[2] >= 50);
  assert.ok(rail[0] + rail[1] + rail[2] + 16 <= page.railModeWidth);
  assert.deepEqual(nodes.filter(n => n.type === 'Text').map(n => n.value), ['Матовое','Прозрачное','Жидкое стекло']);
  const settings = render(true);
  assert.equal(new Set(settings.map(n => n.width)).size, 1);
  nodes[0].onSizeChange({}, { width: 149 });
  assert.deepEqual(render(true).map(n => n.width), ['100%', '100%', '100%']);
  assert.deepEqual(render().map(n => n.width), rail);
});
test('Korean phrase stays on one line and keeps the selection action, keyboard focus and relief keys', () => {
  const { render, saves, nodes } = harness('ko', { '반투명': 32, '맑게': 22, '리퀴드 글래스': 68 });
  const rail = render();
  assert.ok(rail[2].width >= 77 && rail[0].width === rail[1].width);
  assert.equal(rail[2].accessibilityText, '리퀴드 글래스');
  assert.equal(rail[2].focusBox, 'focus');
  assert.equal(rail[2].overlay, 'rail-mode-2');
  assert.ok(nodes.some(n => n.id === 'rail-mode-label-2'));
  rail[2].onClick();
  assert.deepEqual(saves, ['液体玻璃']);
  const settings = render(true);
  assert.equal(settings[2].id, 'appearance-mode-2');
  assert.equal(settings[2].overlay, 'mode-2');
  assert.deepEqual(settings.map(n => n.accessibilitySelected), [false, false, true]);
});
test('short translations preserve Flutter thirds and the minimum 56 vp target after resizing', () => {
  const { render, nodes } = harness('zh', { '磨砂': 22, '超透': 22, '液体玻璃': 44 });
  const rail = render();
  assert.equal(new Set(rail.map(n => n.width)).size, 1);
  assert.ok(rail.every(n => n.constraintSize.minHeight === 56));
  nodes[0].onSizeChange({}, { width: 140 });
  assert.deepEqual(render().map(n => n.width), ['100%', '100%', '100%']);
});
