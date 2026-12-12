'use strict';
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { load, KeyType, KeyCode } = require('./editor-field-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/EditorTextField.ets'), 'utf8');
const clipboard = readFileSync(path.join(__dirname, '../entry/src/main/ets/model/PlainClipboard.ets'), 'utf8')
  .replace(/^import [^\r\n]+\r?\n/, '');
const component = source.slice(source.indexOf('export struct'), source.indexOf('  build() {'))
  .replace('export struct', 'export class').replace(/@Prop |@Watch\('[^']+'\) /g, '') + '}';
const result = ts.transpileModule(clipboard + '\n' + component, {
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
  setSelection(start, end) { this.selection = { start, end }; this.caret = end; }
  setCaretOffset(caret) { this.setSelection(caret, caret); return true; }
  scrollToVisible(range) { this.lastScroll = range; }
}
const context = { exports: {}, StyledString, Color: {}, LengthMetrics: { fp: value => value }, TextStyle: class {},
  LineHeightStyle: class {}, FontWeight: {}, StyledStringKey: { FONT: 0, LINE_HEIGHT: 5, IMAGE: 300, CUSTOM_SPAN: 400 },
  RichEditorStyledStringController: MockController, MenuPolicy: { HIDE: 1 }, ...load('DocumentSelection') };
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

test('native paste reports once after committed body text and range, excluding edits, IME and intercepted changes', () => {
  const { field, native, events } = mount('a', { singleLine: false,
    onTextPaste: value => value === 'intercepted', onNativeTextPasted: value => events.push(['pasted', value]) });
  const prepare = (text, candidate) => {
    field.nativePastePending = true;
    return native.listener.onWillChange({ range: { start: 1, end: 1 }, replacementString: new StyledString(text),
      previewText: candidate ? new StyledString(candidate) : undefined });
  };
  assert.equal(prepare('😀'), true);
  assert.deepEqual(events, [['ready']]);
  native.text = new StyledString('a😀'); native.caret = 3;
  native.listener.onDidChange();
  assert.deepEqual(events, [['ready'], ['text', 'a😀', -1, ''], ['range', 3, 3], ['pasted', 'a😀']]);
  native.listener.onDidChange();
  assert.equal(prepare('intercepted'), false);
  assert.equal(prepare('candidate', 'candidate'), true);
  native.text = new StyledString('acandidate😀');
  native.listener.onDidChange();
  assert.equal(events.filter(e => e[0] === 'pasted').length, 1);
});

test('a pending native paste cannot preview a replacement body or a detached view', () => {
  for (const detach of [false, true]) {
    const { field, native } = mount('old', { onNativeTextPasted: () => assert.fail('unexpected preview') });
    field.nativePastePending = true;
    assert.equal(native.listener.onWillChange({ range: { start: 0 }, replacementString: new StyledString('new') }), true);
    if (detach) { field.aboutToDisappear(); }
    else { field.value = 'replacement'; field.syncText(); }
    native.listener.onDidChange();
  }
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

test('copy writes only the committed UTF-16 selection as local plain text', () => {
  const written = [];
  context.pasteboard = {
    MIMETYPE_TEXT_PLAIN: 'text/plain', ShareOption: { LOCALDEVICE: 1 },
    createData(type, text) {
      return { type, text, getProperty: () => ({ shareOption: 2 }),
        setProperty(properties) { this.shareOption = properties.shareOption; } };
    },
    getSystemPasteboard: () => ({ setDataSync: ({ type, text, shareOption }) => written.push({ type, text, shareOption }) })
  };
  const { field, native, events } = mount('alpha\n候😀选\nomega', { singleLine: false });
  native.selection = { start: 12, end: 6 };
  assert.equal(field.copySelection(), true);
  assert.deepEqual(written, [{ type: 'text/plain', text: '候😀选\no', shareOption: 1 }]);
  assert.deepEqual(native.getSelection(), { start: 12, end: 6 });

  native.selection = { start: 6, end: 6 };
  assert.equal(field.copySelection(), false);
  native.selection = { start: 6, end: 40 };
  assert.equal(field.copySelection(), false);
  native.selection = { start: 6, end: 10 };
  native.preview = { value: '候', offset: 6 };
  assert.equal(field.copySelection(), false);
  native.preview = { value: '', offset: -1 };
  context.pasteboard.getSystemPasteboard = () => ({ setDataSync: () => { throw new Error('clipboard busy'); } });
  assert.equal(field.copySelection(), false);
  field.aboutToDisappear();
  assert.equal(field.copySelection(), false);
  assert.equal(written.length, 1);
  assert.deepEqual(events, [['ready']]);
});

function chord(keyCode, options = {}) {
  const modifiers = options.modifiers ?? ['Ctrl', 'Shift'];
  return { type: KeyType.Down, keyCode, metaKey: 0, isNumLockOn: false, ...options,
    getModifierKeyState(keys) { return keys.every(key => modifiers.includes(key)); } };
}

test('document selection keeps the native selection anchor across opposite shortcuts', () => {
  const original = 'one 😀\nsecond line';
  const { field, native, events } = mount(original, { singleLine: false });
  // Existing backward Shift+Left selection is anchored at offset 7.
  native.selection = { start: 6, end: 7 }; native.caret = 6;
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), true);
  assert.deepEqual(native.getSelection(), { start: 0, end: 7 });
  assert.equal(native.lastScroll.start, 0);
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_NUMPAD_1)), true);
  assert.deepEqual(native.getSelection(), { start: 7, end: original.length });
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_NUMPAD_7)), true);
  assert.deepEqual(native.getSelection(), { start: 0, end: 7 });
  assert.equal(native.getStyledString().getString(), original);
  assert.deepEqual(events, [['ready'], ['range', 7, 0], ['range', 7, original.length], ['range', 7, 0]]);
});

test('boundary shortcuts leave ordinary movement, Num Lock, IME and detached controls to the platform', () => {
  const { field, native, events } = mount('word');
  native.setCaretOffset(2);
  for (const event of [
    chord(KeyCode.KEYCODE_MOVE_HOME, { modifiers: ['Shift'] }),
    chord(KeyCode.KEYCODE_MOVE_HOME, { modifiers: ['Ctrl', 'Shift', 'Alt'] }),
    chord(KeyCode.KEYCODE_MOVE_END, { metaKey: 1 }),
    chord(KeyCode.KEYCODE_MOVE_END, { type: KeyType.Up }),
    chord(KeyCode.KEYCODE_NUMPAD_7, { isNumLockOn: true }),
    chord(KeyCode.KEYCODE_NUMPAD_1, { isNumLockOn: undefined }),
  ]) assert.equal(field.selectDocumentBoundary(event), false);
  native.preview = { value: '候', offset: 2 };
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), false);
  native.preview = { value: '', offset: -1 };
  field.editingEnabled = false;
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), false);
  field.editingEnabled = true;
  field.aboutToDisappear();
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), false);
  assert.deepEqual(events, [['ready']]);
  assert.deepEqual(native.selection, { start: 2, end: 2 });
});

test('vertical Shift navigation uses the native extent and does not publish the temporary ranges', () => {
  const { field, native, events } = mount('🧪e\u0301 tail', { singleLine: false });
  native.setCaretOffset(4);
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), true);
  const event = chord(KeyCode.KEYCODE_DPAD_DOWN, { modifiers: ['Shift'] });
  const steps = [[0, 2], [2, 4]];
  field.getUIContext = () => ({ dispatchKeyEvent(id, forwarded) {
    const [start, end] = steps.shift();
    assert.equal(id, field.fieldId);
    assert.equal(forwarded, event);
    assert.deepEqual(native.getSelection(), { start, end: start });
    native.setSelection(start, end);
    field.selectionChanged(native.getSelection());
    return true;
  } });
  assert.equal(field.dispatchSelectionKey(event), true);
  assert.deepEqual(native.getSelection(), { start: 2, end: 4 });
  assert.equal(field.dispatchSelectionKey(event), true);
  assert.deepEqual(native.getSelection(), { start: 4, end: 4 });
  assert.deepEqual(events, [['ready'], ['range', 4, 0], ['range', 4, 2], ['range', 4, 4]]);
  assert.equal(native.getStyledString().getString(), '🧪e\u0301 tail');
});

test('horizontal Shift navigation uses complete boundary offsets on either side of the anchor', () => {
  const { field, native, events } = mount('🧪e\u0301 word');
  native.setCaretOffset(2);
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), true);
  field.getUIContext = () => ({ dispatchKeyEvent() { assert.fail('horizontal movement should use the text boundary'); } });
  const step = chord(KeyCode.KEYCODE_DPAD_RIGHT, { modifiers: ['Shift'] });
  assert.equal(field.dispatchSelectionKey(step), true);
  assert.deepEqual(native.getSelection(), { start: 2, end: 2 });
  assert.equal(field.dispatchSelectionKey(step), true);
  assert.deepEqual(native.getSelection(), { start: 2, end: 4 });
  assert.equal(field.dispatchSelectionKey(chord(KeyCode.KEYCODE_DPAD_RIGHT)), true);
  assert.deepEqual(native.getSelection(), { start: 2, end: 5 });
  assert.deepEqual(events, [['ready'], ['range', 2, 0], ['range', 2, 2], ['range', 2, 4], ['range', 2, 5]]);
});

test('key dispatch preserves IME, active Num Lock and a range replaced by the platform', () => {
  const { field, native, events } = mount('abcdef');
  native.setCaretOffset(3);
  assert.equal(field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), true);
  const forwarded = [];
  field.getUIContext = () => ({ dispatchKeyEvent(_, event) {
    forwarded.push([event, native.getSelection()]);
    return false;
  } });
  const keypad = chord(KeyCode.KEYCODE_NUMPAD_6, { modifiers: ['Shift'], isNumLockOn: true });
  assert.equal(field.dispatchSelectionKey(keypad), false);
  const arrow = chord(KeyCode.KEYCODE_DPAD_RIGHT, { modifiers: ['Shift'] });
  native.preview = { value: '候', offset: 3 };
  assert.equal(field.dispatchSelectionKey(arrow), false);
  native.preview = { value: '', offset: -1 };
  native.setSelection(1, 3);
  assert.equal(field.dispatchSelectionKey(arrow), false);
  assert.deepEqual(forwarded, [[keypad, { start: 0, end: 3 }], [arrow, { start: 0, end: 3 }],
    [arrow, { start: 1, end: 3 }]]);
  assert.deepEqual(events, [['ready'], ['range', 3, 0]]);
});

// Exercise the real Index focus, deferred restore and journal callbacks. Only
// controller delivery, the timer and draft persistence are under test control.
const index = readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/Index.ets'), 'utf8');
const methods = ['ownsEditorView', 'editorFieldFocused', 'leaseFocusChanged', 'focusDraftField', 'blurDraftField',
  'restoreSelection', 'leaseSelectionChanged', 'draftSelectionChanged'].map(name => {
  const start = index.indexOf('  private ' + name + '(');
  assert.ok(start >= 0, name);
  const first = index.slice(start).split(/\r?\n/, 1)[0];
  return first.endsWith('}') ? first : index.slice(start, index.indexOf('\n  }', start) + 4);
});
const indexCode = ts.transpileModule('export class Page {\n' + methods.join('\n') + '\n}', {
  reportDiagnostics: true, compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual(indexCode.diagnostics.filter(e => e.category === ts.DiagnosticCategory.Error), []);

function recovered(text, base, extent, name = 'description') {
  const timers = [], writes = [], owner = 'current', draft = load('EditorDraft');
  const scope = { exports: {}, ...draft, ...load('EditorPaste'), setTimeout: callback => timers.push(callback) };
  vm.runInNewContext(indexCode.outputText, scope);
  const values = new draft.Values();
  const value = Object.assign(values[name], { text, selection_base: base, selection_extent: extent });
  const page = Object.assign(new scope.exports.Page(), {
    pageAlive: true, editorOpen: true, editorViewOwner: owner, attachmentEditorIdentity: owner,
    editorDraft: { update: snapshot => writes.push(snapshot[name]) }, editorValues: values,
    draftFocusedFields: new Set(), draftSelectionPending: new Set([name]), draftCaptureBlocked: new Set(),
    draftField: field => values[field], editorFocusIntent: 0, editorInputEpoch: 0, retirementCapture: () => false,
    captureDirectInput() {}, refreshFieldCount() {}
  });
  const mounted = mount(text, { singleLine: name === 'title',
    onRange: (a, b) => page.leaseSelectionChanged(owner, name, a, b),
    onFieldFocus: (focus, restore) => page.leaseFocusChanged(owner, name, focus, restore)
  });
  return { ...mounted, page, value, writes, timers, run: () => timers.splice(0).forEach(fn => fn()) };
}

test('retained Ctrl+Shift+Home resumes at the active end with no new journal generation on native echoes', () => {
  for (const name of ['title', 'description', 'hypothesis', 'conclusion']) {
    const first = recovered('abcdef', -1, -1, name);
    first.field.fieldFocused();
    first.native.setCaretOffset(3);
    assert.equal(first.field.selectDocumentBoundary(chord(KeyCode.KEYCODE_MOVE_HOME)), true);
    first.field.selectionChanged(first.native.getSelection());
    assert.equal(first.writes.length, 1);
    const kept = first.writes[0];
    assert.deepEqual([kept.selection_base, kept.selection_extent], [3, 0]);
    first.field.aboutToDisappear();
    const h = recovered(kept.text, kept.selection_base, kept.selection_extent, name);
    h.field.fieldFocused();
    h.run();
    assert.deepEqual(h.native.getSelection(), { start: 0, end: 3 });
    h.field.selectionChanged(h.native.getSelection());
    assert.equal(h.writes.length, 0);
    assert.equal(h.page.editorInputEpoch, 0);
    assert.equal(h.field.dispatchSelectionKey(chord(KeyCode.KEYCODE_DPAD_RIGHT, { modifiers: ['Shift'] })), true);
    assert.deepEqual(h.native.getSelection(), { start: 1, end: 3 });
    assert.deepEqual(h.writes.map(v => [v.selection_base, v.selection_extent]), [[3, 1]]);
  }
});

test('native backward selection is directional only for the live range, and forward and caret restore stay unchanged', () => {
  const { field, native, events } = mount('abcdef');
  native.setSelection(1, 3); native.caret = 1;
  field.selectionChanged(native.getSelection());
  field.selectionChanged({ start: 1, end: 4 });
  assert.deepEqual(events, [['ready'], ['range', 3, 1], ['range', 1, 4]]);
  for (const [base, extent] of [[1, 3], [4, 4]]) {
    const h = recovered('A😀BC', base, extent);
    h.field.fieldFocused(); h.run();
    assert.deepEqual(h.native.getSelection(), { start: base, end: extent });
    h.field.selectionChanged(h.native.getSelection());
    assert.equal(h.writes.length, 0);
  }
});

test('delayed restoration cannot cross a lease, a draft, a focus instance or a newer user selection', () => {
  for (const invalidate of [
    h => { h.page.editorViewOwner = h.page.attachmentEditorIdentity = 'replacement'; },
    h => { h.page.editorViewRevoked = true; },
    h => { h.page.editorDraft = {}; },
    h => { h.value.text = 'changed'; },
    h => { h.field.onFieldFocus(false); },
    h => { h.field.aboutToDisappear(); },
    h => { h.field.selectionChanged({ start: 2, end: 2 }); }
  ]) {
    const h = recovered('abcdef', 3, 0);
    h.field.fieldFocused(); invalidate(h); h.run();
    assert.deepEqual(h.native.getSelection(), { start: -1, end: -1 });
    assert.equal(h.field.documentSelection, undefined);
  }
  const h = recovered('abcdef', 3, 0);
  h.field.fieldFocused();
  const old = h.timers.shift();
  h.field.onFieldFocus(false);
  h.field.fieldFocused();
  old();
  assert.deepEqual(h.native.getSelection(), { start: -1, end: -1 });
  h.run();
  assert.deepEqual(h.native.getSelection(), { start: 0, end: 3 });
});

test('restoration never writes invalid offsets, a composing or mismatched buffer, or an unconfirmed anchor', () => {
  for (const [a, b] of [[-1, 0], [3, -1], [4.5, 0], [9, 1], [3, 2], [2, 2], [NaN, 0]]) {
    const h = recovered('A😀BC', a, b);
    h.field.fieldFocused(); h.run();
    assert.deepEqual(h.native.getSelection(), { start: -1, end: -1 });
    assert.equal(h.writes.length, 0);
  }
  for (const prepare of [
    h => { h.value.composing_start = 1; h.value.composing_end = 3; },
    h => { h.native.preview = { value: '候', offset: 1 }; },
    h => { h.field.nextPreview = { value: '候', offset: 1 }; },
    h => { h.field.activePreview = true; },
    h => { h.field.nativePastePending = true; },
    h => { h.native.text = new StyledString('changed'); },
    h => { h.native.setSelection = () => {}; }
  ]) {
    const h = recovered('A😀BC', 3, 1);
    prepare(h); h.field.fieldFocused(); h.run();
    assert.deepEqual(h.native.getSelection(), { start: -1, end: -1 });
    assert.equal(h.field.documentSelection, undefined);
    assert.equal(h.writes.length, 0);
  }
});
