'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/EditorTitleField.ets'), 'utf8');
const body = source.slice(source.indexOf('export struct'), source.indexOf('  build() {'))
  .replace('export struct', 'export class').replace(/@Prop |@Watch\('[^']+'\) /g, '') + '}';
const result = ts.transpileModule(body, {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual((result.diagnostics ?? []).filter(e => e.category === ts.DiagnosticCategory.Error), []);

class StyledString {
  constructor(text, styles = []) { this.text = text; this.styles = styles; this.length = text.length; }
  getString() { return this.text; }
  getStyles() { return this.styles; }
}
class MockController {
  selection = { start: -1, end: -1 };
  caret = 0;
  preview = { value: '', offset: -1 };
  setStyledString(text) { this.text = text; this.listener?.onDidChange(); }
  setTypingStyle() {}
  onContentChanged(listener) { this.listener = listener; }
  getPreviewText() { return this.preview; }
  getStyledString() { return this.text; }
  getSelection() { return this.selection; }
  getCaretOffset() { return this.caret; }
}
const context = { exports: {}, StyledString, Color: {}, LengthMetrics: { fp: value => value }, TextStyle: class {},
  FontWeight: {}, StyledStringKey: { FONT: 0, IMAGE: 300, CUSTOM_SPAN: 400 }, RichEditorStyledStringController: MockController };
vm.runInNewContext(result.outputText, context);

function mount(value) {
  const events = [];
  const field = Object.assign(new context.exports.EditorTitleField(), {
    value,
    onReady: () => events.push(['ready']),
    onRange: (start, end) => events.push(['range', start, end]),
    onText: (text, preview) => events.push(['text', text, preview?.offset ?? -1, preview?.value ?? '']),
    onUncaptured: event => events.push(['unconfirmed', JSON.parse(event)])
  });
  field.nativeReady();
  return { field, events, native: field.controller };
}

test('title forwards exact pre-edit text and UTF-16 ranges through preview updates and commit', () => {
  const { events, native } = mount('A😀Z');
  const edit = (displayed, start, candidate, caret) => {
    assert.equal(native.listener.onWillChange({ range: { start }, replacementString: new StyledString(candidate),
      previewText: candidate ? new StyledString(candidate) : undefined }), true);
    native.text = new StyledString(displayed);
    native.caret = caret;
    native.listener.onDidChange();
  };
  edit('A😀候Z', 3, '候', 4);
  native.preview = { offset: 3, value: '候' };
  edit('A😀候选Z', 4, '候选', 5);
  native.preview = { offset: 3, value: '候选' };
  edit('A😀候选Z', 3, '', 5);
  assert.deepEqual(events, [['ready'], ['text', 'A😀Z', 3, '候'], ['range', 4, 4],
    ['text', 'A😀Z', 3, '候选'], ['range', 5, 5], ['text', 'A😀候选Z', -1, ''], ['range', 5, 5]]);
});

test('programmatic title refresh and detached controller callbacks do not become user edits', () => {
  const { field, events, native } = mount('old');
  field.value = 'external update'; field.syncText();
  assert.equal(native.getStyledString().getString(), 'external update');
  field.aboutToDisappear();
  native.listener.onDidChange();
  assert.deepEqual(events, [['ready']]);
});
