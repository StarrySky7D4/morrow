'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/EditorTextField.ets'), 'utf8');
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
  LineHeightStyle: class {}, FontWeight: {}, StyledStringKey: { FONT: 0, LINE_HEIGHT: 5, IMAGE: 300, CUSTOM_SPAN: 400 },
  RichEditorStyledStringController: MockController };
vm.runInNewContext(result.outputText, context);

function mount(value, options = {}) {
  const events = [];
  const field = Object.assign(new context.exports.EditorTextField(), {
    value,
    onReady: () => events.push(['ready']),
    onRange: (start, end) => events.push(['range', start, end]),
    onText: (text, preview) => events.push(['text', text, preview?.offset ?? -1, preview?.value ?? '']),
    onUncaptured: event => events.push(['unconfirmed', JSON.parse(event)]), ...options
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

test('the multiline editor preserves line breaks and limits table interception to the pending paste', () => {
  const original = 'first\n😀second\nlast';
  const table = 'name\tcount\nrose\t7';
  const pasted = [];
  const { field, native, events } = mount(original, { singleLine: false,
    onTextPaste: value => { pasted.push(value); return value === table; } });
  assert.equal(native.getStyledString().getString(), original);
  assert.equal(native.getStyledString().getStyles().length, 2);
  const change = { range: { start: 6, end: 14 }, replacementString: new StyledString(table) };
  assert.equal(native.listener.onWillChange(change), true);
  field.nativePastePending = true;
  assert.equal(native.listener.onWillChange(change), false);
  assert.deepEqual(pasted, [table]);
  assert.deepEqual(events, [['ready']]);

  field.nativePastePending = true;
  field.userInput();
  assert.equal(native.listener.onWillChange(change), true);
  assert.deepEqual(pasted, [table]);
  native.text = new StyledString('first\nD\nlast');
  native.selection = { start: 7, end: 7 };
  native.listener.onDidChange();
  assert.deepEqual(events.slice(-2), [['text', 'first\nD\nlast', -1, ''], ['range', 7, 7]]);
});

test('closing the paste menu does not replace a live native selection with the reported caret', () => {
  const { field, native, events } = mount('alpha\n\ncut\n\nomega', { singleLine: false });
  native.caret = 10;
  native.selection = { start: 7, end: 10 };
  field.nativePastePending = true;
  field.selectionChanged({ start: 10, end: 10 });
  assert.deepEqual(events, [['ready']]);
  native.selection = { start: 10, end: 10 };
  field.selectionChanged(native.selection);
  assert.deepEqual(events, [['ready'], ['range', 10, 10]]);
});
