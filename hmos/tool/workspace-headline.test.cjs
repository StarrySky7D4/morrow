'use strict';
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const source = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/pages/Index.ets'), 'utf8');
function method(name) {
  const start = source.indexOf('  private ' + name + '(');
  assert.ok(start > 0, name);
  return source.slice(start, source.indexOf('\n  }', start) + 4);
}
const methods = ['greetingActionLimit','greetingTitle','newCard','trackWorkbenchFocus','rememberWorkbenchFocus',
  'paneRoute','rememberPaneFocus','restorePaneFocus','workbenchShortcutAvailable','settingsSurfaceVisible',
  'foregroundSurfaceAvailable','topStudioDialog'];
const greeting = source.slice(source.indexOf('  Greeting() {'), source.indexOf('  private heroTrailingInset('))
  .replace(/^( *)(Column|Row|Button)\(.*\) \{$/gm, '$1record("$2", () => {')
  .replace(/^( *)}\./gm, '$1}).');
const frame = source.match(/^class AfterLayoutFrame extends FrameCallback \{[\s\S]*?^\}/m)[0];
const code = ts.transpileModule(frame + '\nexport class Page {\n' + methods.map(method).join('\n') + greeting + '\n}', {
  reportDiagnostics: true, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
});
assert.deepEqual(code.diagnostics.map(d => d.messageText), []);

function render(patch = {}, sizes = { 11: 44, 27: 237 }) {
  const nodes = [], frames = [], actions = [], exports = {};
  const record = (kind, children, text) => {
    const node = { kind, text };
    nodes.push(node);
    children?.();
    const chain = new Proxy({}, { get: (_, key) => value => { node[key] = value; return chain; } });
    return chain;
  };
  vm.runInNewContext(code.outputText, { record, exports, Text: text => record('Text', null, text), FrameCallback: class {},
    onAccent: () => '#fff', WordBreak: { BREAK_WORD: 'wrap' }, LayoutPolicy: { wrapContent: 'natural' },
    LineBreakStrategy: {}, HitTestMode: {}, HorizontalAlign: {} });
  const page = Object.assign(new exports.Page(), {
    section: '概览', contentWidth: 328, locale: 'zh', t: x => x, label: () => '灵感收件箱',
    pageAlive: true, foreground: true, libraryScope: 'A', builtinWritable: true, ready: true, musicView: {}, pending: '',
    accent() {}, ink() {}, muted() {}, Glyph() {}, appearanceFocusBox() {}, round: x => x,
    businessPending: () => false, cardCategories: () => [], attachDraft() { this.editorDraft = { scope: { draft_id: '1' } }; },
    getUIContext: () => ({
      getMeasureUtils: () => ({ measureText: ({ fontSize }) => sizes[fontSize] * 3 }), px2vp: px => px / 3,
      postFrameCallback: frame => frames.push(frame), getFocusController: () => ({ requestFocus: id => actions.push(id) })
    })
  }, patch);
  page.Greeting();
  return { page, nodes, actions, layout: () => frames.splice(0).forEach(f => f.onIdle(0)),
    button: nodes.find(n => n.id === 'workspace-new-card'), title: nodes.find(n => n.id === 'workspace-headline') };
}

test('Chinese greeting breaks at the comma only if the measured headline exceeds its share', () => {
  const { title } = render();
  assert.equal(title.text, '让想法，\n自由生长。');
  assert.equal(title.accessibilityText, '让想法，自由生长。');
  assert.equal(title.fontWeight, 600);
  assert.equal(render({ contentWidth: 347 }).title.text, title.accessibilityText);
  assert.equal(render({ contentWidth: 347 }, { 11: 46, 27: 245 }).title.text, title.text);
  assert.equal(render({ section: '灵感' }).title.text, '灵感收件箱');
});

test('long translations keep the button bounded and allow its label and height to grow', () => {
  const { title, button, nodes } = render({ locale: 'fr', t: s => s === '新建灵感' ? 'Nouvelle idée' : 'Laissez grandir vos idées.' });
  assert.equal(title.text, 'Laissez grandir vos idées.');
  assert.equal(button.accessibilityText, 'Nouvelle idée');
  const label = nodes.find(n => n.text === button.accessibilityText);
  assert.equal(label.flexShrink, 1);
  assert.equal(label.wordBreak, 'wrap');
  assert.ok(button.constraintSize.maxWidth < 150);
  assert.equal(button.height, 'natural');
  assert.deepEqual({ ...button.padding }, { left: 15, right: 15, top: 17, bottom: 17 });
  for (const state of [{ ready: false }, { builtinWritable: false }, { busy: true }]) assert.equal(render(state).button.enabled, false);
});

test('new card records its launcher and restores keyboard focus once on the same workspace only', () => {
  for (const change of [{}, { libraryScope: 'B' }, { section: '实验' }, { detailId: 'covered' }]) {
    const { button, page, actions, layout } = render();
    button.onFocus();
    button.onClick();
    assert.equal(page.editorOpen, true);
    button.onBlur();
    assert.equal(page.workbenchFocusedId, '');
    page.editorOpen = false;
    page.restorePaneFocus();
    page.restorePaneFocus();
    Object.assign(page, change);
    layout();
    assert.deepEqual(actions, Object.keys(change).length ? [] : ['workspace-new-card']);
  }
});
