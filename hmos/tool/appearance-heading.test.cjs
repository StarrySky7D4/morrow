'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const src = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/pages/Index.ets'), 'utf8');
function method(name) {
  const start = src.indexOf('  private ' + name + '(');
  assert.ok(start > 0, name);
  return src.slice(start, src.indexOf('\n  }', start) + 4);
}
const heading = method('AppearanceHeading')
  .replace(/Flex\((\{ wrap:[\s\S]*?})\) \{/, 'record("Flex", $1, () => {')
  .replace(/(Row|Button)\(([^)]*)\) \{ (this\.Glyph.+) }/g, 'record("$1", [$2], () => { $3 })')
  .replace(/Row\(([^)]*)\) \{$/gm, 'record("Row", [$1], () => {')
  .replace(/^(\s*)}\.width/gm, '$1}).width');
const methods = ['sidePanelWidth', 'appearanceIconWidth', 'appearancePaneActive', 'appearanceControlId',
  'canFlipToCodex', 'flipToCodex'].map(method).join('\n');
const code = ts.transpileModule('export class Page {\n' + methods + '\n' + heading + '\n}', {
  reportDiagnostics: true, compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual(code.diagnostics.map(d => d.messageText), []);
function render(width, full = false, patch = {}) {
  const nodes = [], calls = [], exports = {};
  function record(type, args, child) {
    const node = { type, args };
    nodes.push(node);
    if (child) child();
    return new Proxy(node, { get: (obj, key, self) => value => { obj[key] = value; return self; } });
  }
  vm.runInNewContext(code.outputText, {
    exports, record, Text: text => record('Text', text), Button: text => record('Button', text),
    LengthMetrics: { vp: value => value }, FlexWrap: { Wrap: 'wrap' }, FlexAlign: { SpaceBetween: 'between' }, ItemAlign: {},
    FontWeight: {}, TextOverflow: {}, Color: {}, LayoutPolicy: {}, ButtonType: {}
  });
  const page = Object.assign(new exports.Page(), {
    viewportWidth: 1108, showAppearance: true, codexWorkspace: {}, fontFamily: 'Selected Font',
    settingsOpen: full, settingsPaneVisible: full, settingsPage: '设置',
    foregroundSurfaceAvailable: () => true, t: s => s === '空间外观' ? 'Darstellung' : 'de-' + s,
    ink() {}, muted() {}, accent() {}, Glyph() {}, appearanceFocusBox() {},
    openSettings(...args) { calls.push(args); }, persistAppearance() { calls.push('save'); },
    getUIContext: () => ({ px2vp: x => x / 2.875,
      getFocusController: () => ({ clearFocus: () => calls.push('blur') }),
      getMeasureUtils: () => ({ measureText(options) {
        assert.equal(options.textContent, 'Darstellung');
        assert.equal(options.fontFamily, 'Selected Font');
        assert.equal(options.fontWeight, 600);
        assert.equal(options.fontSize, 13);
        return width * 2.875;
      } })
    }), ...patch
  });
  page.AppearanceHeading(full);
  return { page, nodes, calls, byId: id => nodes.find(node => node.id === id) };
}

test('normal title keeps the 40 vp icon cell, long titles borrow only decorative space', () => {
  for (const width of [47, 61, 66.4, 75, 85, 142]) {
    const { byId } = render(width);
    const icon = byId('appearance-heading-icon');
    assert.equal(icon.width, Math.max(16, Math.min(40, 101 - Math.ceil(width))));
    assert.equal(icon.height, 40);
    assert.equal(byId('appearance-heading-title').args, 'Darstellung');
    assert.equal(byId('appearance-heading').args.wrap, 'wrap');
    assert.equal(byId('workspace-codex').width, 54);
    assert.equal(byId('settings-expand').width, 40);
    if (width <= 85) assert.ok(icon.width + 16 + width + 54 + 40 <= 212);
  }
});

test('heading tooltips match accessibility labels and each action keeps its own destination', () => {
  const { byId, calls, page } = render(72);
  const expand = byId('settings-expand'), flip = byId('workspace-codex');
  assert.equal(expand.bindTips, 'de-展开完整设置');
  assert.equal(flip.bindTips, 'de-翻到 Codex 对话');
  for (const n of [flip, expand]) assert.equal(n.accessibilityText, n.bindTips);
  expand.onClick();
  page.pending = 'unconfirmed';
  flip.onClick();
  assert.deepEqual(calls, [['设置', 'settings-expand']]);
  page.pending = '';
  flip.onClick();
  assert.deepEqual(calls, [['设置', 'settings-expand'], 'blur', 'save']);
  assert.equal(page.codexFace, true);
});

test('settings owns one title and no expand button, and the inactive rail cannot flip', () => {
  const full = render(74, true);
  // ArkUI applies end alignment before stretching a growing child, which
  // pushed the second group outside the full settings viewport.
  assert.equal(full.byId('appearance-heading').args.justifyContent, 'between');
  assert.ok(!full.nodes.some(n => n.type === 'Row' && n.flexGrow));
  assert.equal(full.byId('appearance-heading-icon').width, 40);
  assert.equal(full.byId('settings-expand'), undefined);
  assert.equal(full.byId('workspace-codex').enabled, true);
  const rail = render(74, false, { settingsPaneVisible: true });
  assert.equal(rail.byId('appearance-heading-title'), undefined);
  assert.equal(rail.byId('offstage:rail:workspace-codex').enabled, false);
  const disabled = render(74, false, { codexWorkspace: undefined });
  assert.equal(disabled.byId('workspace-codex'), undefined);
  assert.ok(disabled.nodes.some(n => n.args === 'de-打造你的风格'));
});
