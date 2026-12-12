'use strict';
const { test } = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm'), crypto = require('node:crypto');
const ts = require('C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { load, createPolicy, deferred, KeyCode, KeyType } = require('./editor-field-test-harness.cjs');
const { createInputWorker } = require('./editor-todos-retry-test-harness.cjs');
const draft = load('EditorDraft'), model = load('EditorTodos'), paste = load('EditorPaste'), order = load('CardOrder');
const sourcePath = path.resolve(__dirname, '../entry/src/main/ets/pages/EditorTodos.ets');
const source = fs.readFileSync(sourcePath, 'utf8').replace(/\r\n/g, '\n');
const childStart = source.indexOf('\n@Component\nstruct EditorTodoRowInput');
const parentEnd = source.indexOf('\n  @Builder\n');
const childEnd = source.indexOf('\n  @Builder\n', childStart);
// Execute actual component fields and methods. ArkUI decorators/struct spelling
// and declarative builders are removed, not owner/IME/controller implementation.
const methods = (source.slice(0, parentEnd) + '\n}\n' + source.slice(childStart, childEnd) + '\n}\nexport { EditorTodoRowInput };')
  .replace(/@Component\n/g, '').replace('export struct ', 'export class ').replace('struct EditorTodoRowInput', 'class EditorTodoRowInput')
  .replace(/@(?:Prop|State)(?:\s+@Watch\('[^']+'\))?\s*/g, '');
class Controller {
  constructor() { this.selections = []; this.stopped = 0; this.caret = 0; }
  setTextSelection(base, extent) { this.selections.push([base, extent]); this.caret = extent; }
  caretPosition(index) { this.setTextSelection(index, index); }
  getCaretOffset() { return { index: this.caret }; }
  stopEditing() { this.stopped++; }
}
const compiled = ts.transpileModule(methods, { reportDiagnostics: true,
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
assert.deepEqual((compiled.diagnostics || []).filter(x => x.category === ts.DiagnosticCategory.Error), []);
const exportsObject = {};
const reorderUiSource = fs.readFileSync(path.join(path.dirname(sourcePath), 'ReorderUi.ets'), 'utf8').split('@Builder')[0];
const reorderUiExports = {};
vm.runInNewContext(ts.transpileModule(reorderUiSource, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
}).outputText, { exports: reorderUiExports });
vm.runInNewContext(compiled.outputText, { exports: exportsObject, setTimeout, clearTimeout, setInterval, clearInterval, encodeURIComponent,
  MenuPolicy: { HIDE: 1 },
  DragResult: { DROP_ENABLED: 'enabled', DROP_DISABLED: 'disabled', DRAG_SUCCESSFUL: 'moved', DRAG_FAILED: 'failed' },
  DragBehavior: { MOVE: 'move' },
  TextAreaController: Controller, require(name) {
    if (name === '@kit.ArkTS') return { util: { generateRandomUUID: () => crypto.randomUUID() } };
    if (name === '../model/EditorDraft') return draft;
    if (name === '../model/EditorPaste') return paste;
    if (name === '../model/DocumentSelection') return load('DocumentSelection');
    if (name === '../model/EditorTodos') return model;
    if (name === '../model/CardOrder') return order;
    if (name === '../model/UiStrings') return { uiText: text => text };
    if (name === './ReorderUi') return reorderUiExports;
    throw new Error('Unexpected dependency: ' + name);
  } });
const { EditorTodos, EditorTodoRowInput } = exportsObject;
const tick = () => new Promise(resolve => setTimeout(resolve, 5));
const waitForFocus = async condition => {
  for (let n = 0; n < 120 && !condition(); n++) await tick();
  assert.ok(condition(), 'bounded focus completion');
};
function text(value, patch = {}) { return Object.assign(new draft.TextValue(), { text: value }, patch); }
function fixture(initial = 'a\nb', options = {}) {
  const view = new EditorTodos(), policy = createPolicy().policy, captures = [], statuses = [], focuses = [], reveals = [], requestedFocus = [];
  let owner = 'owner-A', revision = 0, raw = text(initial);
  let focusClearances = 0;
  view.ownerKey = owner; view.revision = revision; view.source = draft.copyText(raw);
  view.onCapture = (value, capturedOwner) => {
    if (capturedOwner !== owner) return undefined;
    raw = draft.copyText(value); captures.push(raw); revision++;
    if (!options.deferProps) { view.revision = revision; view.source = draft.copyText(raw); }
    return revision;
  };
  view.isCurrent = (capturedOwner, capturedRevision, value) => owner === capturedOwner && revision === capturedRevision && JSON.stringify(raw) === JSON.stringify(value);
  view.count = async (value, guard) => (await policy.checkField('todos', value, guard)).grapheme_count;
  view.format = options.format || (async (_, value) => ({ action: 'accepted', value: draft.copyText(value) }));
  view.onStatus = status => statuses.push(JSON.parse(JSON.stringify(status)));  view.onRowFocused = (...args) => focuses.push(args); view.onRevealRow = (...args) => reveals.push(args);
  view.getUIContext = () => ({ getFocusController: () => ({ requestFocus: element => requestedFocus.push(element),
    clearFocus: () => { focusClearances++; } }) });
  view.aboutToAppear();
  return { view, captures, statuses, focuses, reveals, requestedFocus, get raw() { return raw; }, get revision() { return revision; }, get owner() { return owner; },
    get focusClearances() { return focusClearances; },
    ticket(index = 0) { return view.ticket(view.state.rows[index]); },
    echo() { view.sourceChanged(); },
    deliver(prop) {
      if (prop === 'ownerKey') view.ownerKey = owner;
      else if (prop === 'revision') view.revision = revision;
      else if (prop === 'source') view.source = draft.copyText(raw);
      else throw new Error('Unsupported prop delivery: ' + prop);
      view.sourceChanged();
    },
    external(value, newOwner = owner) { owner = newOwner; raw = draft.copyText(value); revision++; },
    switchOwner(newOwner = 'owner-B', value = text('x\ny')) {
      owner = newOwner; raw = value; view.ownerKey = owner; view.source = draft.copyText(raw); view.revision = ++revision; view.sourceChanged();
    }
  };
}
function rowFixture(options = {}) {
  const view = new EditorTodoRowInput(), inputs = [], selections = [], focuses = [], notifications = [];
  const value = options.value || text('abc');
  view.owner = 'owner-A'; view.editingEnabled = options.enabled ?? true;
  view.row = Object.assign(new model.EditorTodoRow(), { id: 'row_A', incarnation: 1, display_text: options.display ?? value.text, value: draft.copyText(value), pending: options.pending ?? false });
  view.onInput = (...args) => { inputs.push(args); return Promise.resolve(); };
  view.onSelection = (...args) => { selections.push(args); return Promise.resolve(); };
  view.onUncaptured = (...args) => notifications.push(args);
  view.onRowFocus = ticket => focuses.push(ticket); view.aboutToAppear();
  return { view, inputs, selections, focuses, notifications, ticket: view.session };
}

test('todo Shift navigation publishes the restored range through the focused row lease', () => {
  const { view, ticket, selections } = rowFixture({ value: text('abcdef') });
  const native = view.controller;
  const setSelection = native.setTextSelection.bind(native);
  native.setTextSelection = (base, extent) => {
    setSelection(base, extent);
    view.selectionFor(ticket, base, extent);
  };
  view.elementId = 'synthetic-todo';
  view.focusFor(ticket, true);
  native.caretPosition(4);
  const event = (keyCode, ctrl = false) => ({ type: KeyType.Down, keyCode, metaKey: 0, isNumLockOn: false,
    getModifierKeyState: keys => keys.every(key => key === 'Shift' || (ctrl && key === 'Ctrl')) });
  assert.equal(view.selectDocumentBoundary(ticket, event(KeyCode.KEYCODE_MOVE_HOME, true)), true);
  const arrow = event(KeyCode.KEYCODE_DPAD_DOWN);
  view.getUIContext = () => ({ dispatchKeyEvent(id, key) {
    assert.equal(id, 'synthetic-todo');
    assert.equal(key, arrow);
    assert.equal(native.caret, 0);
    native.setTextSelection(0, 1);
    return true;
  } });
  assert.equal(view.dispatchSelectionKey(ticket, arrow), true);
  assert.deepEqual(native.selections.at(-1), [1, 4]);
  assert.deepEqual(selections, [[ticket, 4, 4], [ticket, 0, 4], [ticket, 1, 4]]);
});

test('actual component methods source identity; builders retain full rows and no platform maxLength', t => {
  t.diagnostic('pages/EditorTodos.ets normalized SHA256 ' + crypto.createHash('sha256').update(source).digest('hex'));
  assert.equal(typeof EditorTodos, 'function'); assert.equal(typeof EditorTodoRowInput, 'function');
  assert.match(source, /ForEach\(this\.state\.rows/); assert.doesNotMatch(source, /\.maxLength\(/);
  assert.match(source, /\.enablePreviewText\(true\)/); assert.doesNotMatch(source, /pendingtask_add|tasksAdd\(/);
});

test('actual row retry control invokes the real model using its owner, incarnation and exact snapshot admission', async () => {
  const worker = createInputWorker({ fail: (_, number) => number === 1 }), f = fixture('old\nother', { format: worker.format });
  await f.view.inputFor(f.ticket(), 'candidate\rtext'); const captures = f.captures.length;
  assert.equal(f.view.state.retry_row_id, f.ticket().id); assert.equal(f.view.state.retry_available, true);
  assert.equal(f.statuses.at(-1).raw_capture_complete, true); assert.equal(f.statuses.at(-1).business_ready, false);
  f.echo(); await tick(); assert.equal(worker.requests.length, 1);
  await f.view.retryFor(f.ticket()); assert.equal(worker.requests[1], worker.requests[0]);
  assert.equal(f.raw.text, 'candidate text\nother'); assert.equal(f.captures.length, captures + 1);
  assert.equal(f.statuses.at(-1).business_ready, true); assert.equal(f.view.state.retry_row_id, '');
  assert.match(source, /if \(this\.state\.retry_row_id === row\.id\)\s*\{\s*Button\(this\.t\('重新检查'\)/);
  assert.match(source, /\.enabled\(this\.editingEnabled && this\.model\.canRetry\(ticket\)\)\.onClick\(\(\): void => \{ this\.retryFor\(ticket\); \}\)/);
});

test('remaining-count failure exposes the same explicit row recovery without dispatching a formatter before budget qualification', async () => {
  const worker = createInputWorker(), f = fixture('old\nother', { format: worker.format }); await tick();
  f.view.model.countCache.clear(); const originalCount = f.view.count;
  f.view.count = async () => { throw new Error('CountUnknown'); };
  await f.view.inputFor(f.ticket(), 'complete future');
  assert.equal(f.raw.text, 'complete future\nother'); assert.equal(f.view.state.retry_available, true);
  assert.equal(worker.requests.length, 0); assert.equal(f.statuses.at(-1).business_ready, false);
  f.view.count = originalCount; await f.view.retryFor(f.ticket());
  assert.equal(worker.requests.length, 1); assert.equal(JSON.parse(worker.requests[0]).limit, 994);
  assert.equal(f.raw.text, 'complete future\nother'); assert.equal(f.statuses.at(-1).business_ready, true);
});

test('row retry refuses old incarnation, disabled, disappeared, new-owner and incompletely delivered revision snapshots', async () => {
  for (const change of ['incarnation', 'disabled', 'disappeared', 'owner', 'props']) {
    const worker = createInputWorker({ fail: () => true }), f = fixture('old', { format: worker.format });
    await f.view.inputFor(f.ticket(), 'candidate'); const ticket = f.ticket();
    if (change === 'incarnation') ticket.incarnation--;
    else if (change === 'disabled') { f.view.editingEnabled = false; f.view.availabilityChanged(); }
    else if (change === 'disappeared') f.view.aboutToDisappear();
    else if (change === 'owner') f.switchOwner();
    else { f.external(f.raw); f.deliver('revision'); }
    const raw = JSON.stringify(f.raw), captures = f.captures.length;
    await f.view.retryFor(ticket); assert.equal(worker.requests.length, 1, change);
    assert.equal(JSON.stringify(f.raw), raw, change); assert.equal(f.captures.length, captures, change);
  }
});

test('retry makes no capture while pending and duplicate row presses cannot start a second pure request', async () => {
  const wait = deferred(), worker = createInputWorker({ fail: (_, number) => number === 1, wait: (_, number) => number === 2 ? wait.promise : undefined });
  const f = fixture('old', { format: worker.format }); await f.view.inputFor(f.ticket(), 'candidate'); const captures = f.captures.length;
  const retrying = f.view.retryFor(f.ticket()); await tick();
  assert.equal(f.view.state.format_pending, true); assert.equal(f.view.state.retry_available, false);
  await f.view.retryFor(f.ticket()); assert.equal(worker.requests.length, 2); assert.equal(f.captures.length, captures);
  wait.resolve(); await retrying; assert.equal(f.statuses.at(-1).business_ready, true);
});

test('selection after failed input cannot masquerade as a successful retry or clear its saved qualification error', async () => {
  const worker = createInputWorker({ fail: () => true }), f = fixture('old', { format: worker.format });
  await f.view.inputFor(f.ticket(), 'candidate'); await f.view.selectionFor(f.ticket(), 3, 1);
  assert.equal(f.raw.selection_base, 3); assert.equal(f.raw.selection_extent, 1);
  await f.view.retryFor(f.ticket()); assert.equal(worker.requests.length, 1);
  assert.equal(f.statuses.at(-1).business_ready, false); assert.match(f.view.state.error, /Unknown/);
});

test('repeated identical focused controller selection keeps the row retry available and its original complete wire', async () => {
  const worker = createInputWorker({ fail: (_, number) => number === 1 }), f = fixture('old', { format: worker.format });
  await f.view.selectionFor(f.ticket(), 2, 1); await f.view.inputFor(f.ticket(), 'candidate');
  const captures = f.captures.length, revision = f.revision;
  await f.view.selectionFor(f.ticket(), 2, 1); await f.view.selectionFor(f.ticket(), 2, 1);
  assert.equal(f.captures.length, captures); assert.equal(f.revision, revision); assert.equal(f.view.state.retry_available, true);
  assert.equal(f.statuses.at(-1).business_ready, false); await f.view.retryFor(f.ticket());
  assert.equal(worker.requests[1], worker.requests[0]); assert.equal(f.statuses.at(-1).business_ready, true);
});

test('failed-row state disables the other actual controller and preserves its unexpected focused input event', async () => {
  const worker = createInputWorker({ fail: (_, number) => number === 1 }), f = fixture('old\nother', { format: worker.format });
  await f.view.inputFor(f.ticket(), 'candidate'); const notifications = [];
  f.view.onUncaptured = (...event) => notifications.push(event);
  const child = rowFixture({ enabled: false, value: f.view.state.rows[1].value });
  child.view.row = f.view.state.rows[1]; child.view.owner = f.owner;
  child.view.onUncaptured = (ticket, event) => f.view.uncapturedFor(ticket, event); child.view.rowChanged();
  assert.equal(f.view.model.canEdit(f.ticket(1).id), false);
  child.view.focused = true; child.view.changeFor(child.view.session, 'late other full', { value: '候', offset: 2 });
  assert.equal(notifications.length, 1); assert.deepEqual(JSON.parse(notifications[0][2]), { kind: 'input', text: 'late other full', preview: { value: '候', offset: 2 } });
  assert.equal(f.raw.text, 'candidate\nother'); assert.equal(worker.requests.length, 1);
  assert.equal(f.statuses.at(-1).business_ready, false);
});

test('actual parent captures whole raw field and maps per-row selection', async () => {
  const f = fixture('😀\nnext'); await f.view.inputFor(f.ticket(1), 'new');
  assert.equal(f.raw.text, '😀\nnew'); await f.view.selectionFor(f.ticket(1), 2, 2);
  assert.equal(f.raw.selection_base, 5); f.view.focusFor(f.ticket(1)); assert.equal(f.focuses[0][1], f.ticket(1).id);
});

test('preview text is forwarded unchanged to model and raw composing offsets', async () => {
  const f = fixture('a\nb'); await f.view.inputFor(f.ticket(1), 'b', { value: '候😀', offset: 0 });
  assert.equal(f.raw.text, 'a\n候😀b'); assert.equal(f.raw.composing_start, 2); assert.equal(f.raw.composing_end, 5);
});

test('successful Add reveals the exact owned element before its guarded focus callback', async () => {
  const f = fixture('a'); await f.view.addRow();
  const ticket = f.ticket(1); f.view.areaFor(ticket, { globalPosition: { y: 100 }, height: 80 });
  await waitForFocus(() => f.requestedFocus.length > 0);
  assert.equal(f.raw.text, 'a\n'); assert.equal(f.reveals.length, 1); assert.equal(f.requestedFocus[0], f.reveals[0][2]);
});

test('confirmed task paste restores the row containing its caret only while the initiating editor still owns focus', async () => {
  for (const revoke of [false, true]) {
    const f = fixture('a\nb');
    const old = f.ticket(1);
    const pasted = text('a\nfirst\nlastb', { selection_base: 12, selection_extent: 12 });
    let current = true;
    f.external(pasted);
    f.view.canRestorePasteFocus = (owner, revision) => current && owner === f.owner && revision === f.revision;
    f.deliver('revision');
    assert.equal(f.view.focusTicket, undefined);
    f.deliver('source');
    const last = f.ticket(2);
    assert.equal(f.view.focusTicket.id, last.id);
    f.view.areaFor(old, { globalPosition: { y: 100 }, height: 80 });
    f.view.focusAddedRow();
    assert.equal(f.reveals.length, 0);
    f.view.areaFor(last, { globalPosition: { y: 200 }, height: 80 });
    if (revoke) {
      current = false;
      f.view.focusAddedRow();
      assert.equal(f.view.focusTicket, undefined);
      assert.deepEqual(f.requestedFocus, []);
    } else {
      await waitForFocus(() => f.requestedFocus.length > 0);
      assert.deepEqual(f.requestedFocus, ['editor-todo-' + f.owner + '-' + last.id]);
    }
    assert.deepEqual(JSON.parse(JSON.stringify(f.raw)), JSON.parse(JSON.stringify(pasted)));
  }
});

test('manual row focus supersedes a pending Add focus without losing the added row', async () => {
  const f = fixture('a'); await f.view.addRow(); const added = f.ticket(1);
  f.view.areaFor(added, { globalPosition: { y: 100 }, height: 80 });
  f.view.focusFor(f.ticket()); f.view.focusAddedRow(); await tick();
  assert.equal(f.requestedFocus.length, 0); assert.equal(f.view.focusTicket, undefined);
  assert.equal(f.raw.text, 'a\n'); assert.equal(f.view.state.focused_id, f.ticket().id);
});

test('external field focus revokes pending Add even before its prop watcher runs', async () => {
  const f = fixture('a'); await f.view.addRow(); const added = f.ticket(1);
  f.view.areaFor(added, { globalPosition: { y: 100 }, height: 80 });
  f.view.focusIntent++; f.view.focusAddedRow(); await tick();
  assert.equal(f.requestedFocus.length, 0); assert.equal(f.view.focusTicket, undefined);
  assert.equal(f.raw.text, 'a\n');
});

test('user focus during awaited Add prevents a late focus request while retaining the row', async () => {
  const f = fixture('a'), wait = deferred(); await tick(); f.view.model.countCache.clear();
  f.view.count = async () => wait.promise;
  const adding = f.view.addRow(); await tick(); f.view.focusFor(f.ticket());
  wait.resolve(1); await adding;
  assert.equal(f.view.state.rows.length, 2); assert.equal(f.raw.text, 'a\n');
  assert.equal(f.view.focusTicket, undefined); assert.equal(f.requestedFocus.length, 0);
});

test('old row incarnation area notification cannot delete the current measured area', async () => {
  const f = fixture('a'), old = f.ticket();
  f.view.editingEnabled = false; f.view.availabilityChanged();
  f.view.editingEnabled = true; f.view.availabilityChanged();
  const current = f.ticket(); assert.notEqual(current.incarnation, old.incarnation);
  f.view.areaFor(current, { globalPosition: { y: 100 }, height: 80 });
  f.view.areaFor(old, { globalPosition: { y: 200 }, height: 0 });
  assert.equal(f.view.areas.get(current.id).incarnation, current.incarnation);
  assert.equal(f.view.areas.get(current.id).height, 80);
});

test('new empty row waits for its measured incarnation before reveal/focus and retains the raw echo', async () => {
  const f = fixture(''); await f.view.addRow(); f.echo();
  f.view.focusAddedRow(); assert.equal(f.reveals.length, 0); assert.equal(f.requestedFocus.length, 0);
  assert.equal(f.raw.text, ''); assert.equal(f.view.state.rows.length, 1);
  const ticket = f.ticket(); f.view.areaFor(ticket, { globalPosition: { y: 200 }, height: 80 });
  await waitForFocus(() => f.requestedFocus.length > 0);
  assert.equal(f.requestedFocus[0], f.view.element(ticket.id, ticket.owner));
});

test('API26 invisible focus error is contained and the same mounted row can become focusable later', async () => {
  const f = fixture('a'); let attempts = 0;
  f.view.getUIContext = () => ({ getFocusController: () => ({ requestFocus(element) {
    if (++attempts <= 2) throw Object.assign(new Error('invisible'), { code: 150003 });
    f.requestedFocus.push(element);
  } }) });
  await f.view.addRow(); const ticket = f.ticket(1);
  f.view.areaFor(ticket, { globalPosition: { y: 200 }, height: 80 });
  await waitForFocus(() => f.requestedFocus.length === 1);
  assert.equal(attempts, 3); assert.equal(f.raw.text, 'a\n'); assert.equal(f.view.state.rows.length, 2);
  assert.equal(f.view.focusTicket, undefined);
});

test('permanently unavailable focus remains bounded without losing or deleting the added row', async () => {
  const f = fixture('a'); let attempts = 0;
  f.view.getUIContext = () => ({ getFocusController: () => ({ requestFocus() { attempts++; throw new Error('disabled'); } }) });
  await f.view.addRow(); const ticket = f.ticket(1); f.view.areaFor(ticket, { globalPosition: { y: 200 }, height: 80 });
  for (let n = 0; n < 15; n++) f.view.focusAddedRow();
  assert.equal(f.view.focusTicket, undefined); assert.ok(attempts > 0 && attempts <= 12);
  const finished = attempts; await tick(); assert.equal(attempts, finished);
  assert.equal(f.raw.text, 'a\n'); assert.equal(f.view.state.rows.length, 2);
});

test('disable and disappear revoke pending mounted-row focus before an old callback can request it', async () => {
  for (const stop of ['disable', 'disappear']) {
    const f = fixture('a'); await f.view.addRow(); const ticket = f.ticket(1);
    f.view.areaFor(ticket, { globalPosition: { y: 200 }, height: 80 });
    if (stop === 'disable') { f.view.editingEnabled = false; f.view.availabilityChanged(); }
    else f.view.aboutToDisappear();
    f.view.focusAddedRow(); await tick(); assert.equal(f.requestedFocus.length, 0);
    assert.equal(f.view.focusTicket, undefined); assert.equal(f.raw.text, 'a\n');
  }
});

test('owner switch between Add and queued focus cancels old-card focus', async () => {
  const f = fixture('a'); await f.view.addRow(); f.switchOwner(); await tick();
  assert.equal(f.requestedFocus.length, 0); assert.equal(f.raw.text, 'x\ny');
});

test('parent disable/disappear blocks editing and late row callbacks without borrowing a new owner', async () => {
  const f = fixture(), ticket = f.ticket(); f.view.editingEnabled = false; f.view.availabilityChanged();
  await f.view.inputFor(ticket, 'late'); assert.equal(f.raw.text, 'a\nb');
  f.view.editingEnabled = true; f.view.availabilityChanged(); f.view.aboutToDisappear();
  await f.view.inputFor(ticket, 'late-again'); assert.equal(f.raw.text, 'a\nb');
});

test('parent status distinguishes complete raw capture and pending formatting before exact reply', async () => {
  const wait = deferred(), f = fixture('a', { format: () => wait.promise });
  const running = f.view.inputFor(f.ticket(), 'candidate'); await tick();
  assert.ok(f.statuses.some(status => status.raw_capture_complete && !status.business_ready && status.format_pending));
  wait.resolve({ action: 'accepted', value: text('candidate') }); await running;
  assert.equal(f.statuses.at(-1).raw_capture_complete, true); assert.equal(f.statuses.at(-1).business_ready, true); assert.equal(f.statuses.at(-1).format_pending, false);
});

test('readonly count failure keeps full rows visible with unconfirmed counter', async () => {
  const f = fixture(); f.view.count = async () => { throw new Error('count unknown'); };
  f.switchOwner('new', text('full\nsource')); await tick();
  assert.equal(f.view.state.rows.length, 2); assert.equal(f.view.state.count, -1); assert.equal(f.raw.text, 'full\nsource');
});

const dragEvent = (x, y) => ({ getWindowX: () => x, getWindowY: () => y, setResult(result) { this.result = result; } });
const dragPayload = (view, ticket) => JSON.stringify({ extraInfo: view.startDrag(ticket).extraInfo });
function rowGeometry(view, target, bounds = { left: 40, top: 100, right: 260, bottom: 180 }) {
  const viewport = { left: 5, top: 10, right: 300, bottom: 310 };
  const previous = view.getUIContext;
  const targetId = view.rowId(target.id, target.owner);
  view.getUIContext = () => ({ ...previous(), px2vp: value => value, getComponentUtils: () => ({
    getRectangleById: id => {
      const value = id === targetId ? bounds : viewport;
      return { windowOffset: { x: value.left, y: value.top }, size: { width: value.right - value.left, height: value.bottom - value.top } };
    }
  }) });
  view.rememberVisibleRow(target, true);
  return bounds;
}

test('a mounted row receives live text updates without adopting a replacement input', async () => {
  const f = fixture();
  const mounted = f.view.state.rows[0], ticket = f.ticket();
  await f.view.inputFor(ticket, 'inserted text');
  assert.equal(f.view.rowSnapshot(mounted).display_text, 'inserted text');
  assert.equal(f.view.rowSnapshot(mounted).incarnation, mounted.incarnation);
  f.external(text('different source\nb'));
  f.deliver('revision');
  f.deliver('source');
  assert.equal(f.view.state.rows[0].id, mounted.id);
  assert.notEqual(f.view.state.rows[0].incarnation, mounted.incarnation);
  assert.equal(f.view.rowSnapshot(mounted), mounted);
  await f.view.inputFor(ticket, 'stale native echo');
  assert.equal(f.raw.text, 'different source\nb');
});

test('the current gesture token and the current row bounds determine the draft drop', () => {
  const f = fixture('a\nb\nc'), first = f.ticket(), target = f.ticket(2);
  const bounds = rowGeometry(f.view, target);
  const preview = [];
  f.view.TodoDragPreview = label => preview.push(label);
  const drag = f.view.startDrag(first);
  assert.equal(f.focusClearances, 1);
  assert.equal(f.view.reordering, true);
  drag.builder();
  assert.deepEqual(preview, ['a']);
  const payload = JSON.stringify({ extraInfo: drag.extraInfo });
  const hover = dragEvent(80, 130);
  f.view.hoverRows(hover, payload);
  assert.equal(hover.result, 'enabled');
  assert.equal(f.view.insertion.side, 'before');
  bounds.top = 60; bounds.bottom = 140;
  const drop = dragEvent(80, 130);
  f.view.dropRows(drop, payload);
  assert.equal(drop.result, 'moved');
  assert.equal(f.raw.text, 'b\nc\na');
  assert.equal(f.view.insertion, undefined);
  assert.equal(f.view.reordering, false);
});

test('drop before midpoint preserves moved row identity', () => {
  const f = fixture('a\nb\nc'), sourceTicket = f.ticket(2), target = f.ticket();
  rowGeometry(f.view, target);
  f.view.dropRows(dragEvent(80, 110), dragPayload(f.view, sourceTicket));
  assert.equal(f.raw.text, 'c\na\nb');
  assert.equal(f.view.state.rows[0].id, sourceTicket.id);
  assert.equal(f.view.rowIndex(sourceTicket.id), 0);
});

test('foreign, clipped and cancelled drops leave the raw journal unchanged', () => {
  const f = fixture(), target = f.ticket(1);
  rowGeometry(f.view, target);
  let payload = dragPayload(f.view, f.ticket());
  const wrongNonce = dragEvent(80, 150);
  f.view.dropRows(wrongNonce, '{"extraInfo":"earlier gesture"}');
  assert.equal(wrongNonce.result, 'failed');
  const outside = dragEvent(275, 150);
  f.view.dropRows(outside, payload);
  assert.equal(outside.result, 'failed');
  payload = dragPayload(f.view, f.ticket());
  f.view.rememberVisibleRow(target, false);
  const clipped = dragEvent(80, 150);
  f.view.dropRows(clipped, payload);
  assert.equal(clipped.result, 'failed');
  payload = dragPayload(f.view, f.ticket());
  f.view.finishDrag();
  f.view.dropRows(dragEvent(80, 150), payload);
  assert.equal(f.raw.text, 'a\nb');
  assert.deepEqual(f.captures, []);
});

test('drag frozen before selection change cannot reorder on late drop', async () => {
  const f = fixture(), target = f.ticket(1);
  rowGeometry(f.view, target);
  const payload = dragPayload(f.view, f.ticket());
  await f.view.selectionFor(f.ticket(), 1, 1);
  f.view.dropRows(dragEvent(80, 150), payload);
  assert.equal(f.raw.text, 'a\nb');
  assert.equal(f.view.drag, undefined);
});

test('a draft edge drag updates the guide after scrolling and stops when its view leaves', () => {
  const f = fixture(), target = f.ticket(1);
  f.view.dragViewportId = 'editor-scroll';
  const bounds = rowGeometry(f.view, target, { left: 40, top: 270, right: 260, bottom: 305 });
  f.view.onScrollDrag = (owner, point) => {
    assert.equal(owner, f.owner);
    assert.equal(point.y, 267);
    bounds.top -= 12; bounds.bottom -= 12;
    return true;
  };
  const payload = dragPayload(f.view, f.ticket());
  f.view.hoverRows(dragEvent(80, 267), payload);
  assert.equal(f.view.insertion, undefined);
  assert.notEqual(f.view.dragTimer, -1);
  f.view.scrollHeldRow(f.view.drag);
  f.view.scrollHeldRow(f.view.drag);
  assert.equal(f.view.insertion.side, 'before');
  f.view.aboutToDisappear();
  assert.equal(f.view.dragTimer, -1);
  assert.equal(f.view.insertion, undefined);
  f.view.dropRows(dragEvent(80, 267), payload);
  assert.equal(f.raw.text, 'a\nb');
});

test('actual child forwards committed string plus exact SDK preview separately', () => {
  const f = rowFixture(); f.view.changeFor(f.ticket, 'ab', { value: '候😀', offset: 1 });
  assert.equal(f.inputs.length, 1); assert.equal(f.inputs[0][1], 'ab'); assert.equal(f.inputs[0][2].value, '候😀');
  assert.equal(f.view.text, 'ab');
});

test('child selection only captures while focused and preserves reverse UTF16 order', () => {
  const f = rowFixture(); f.view.selectionFor(f.ticket, 2, 0); assert.equal(f.selections.length, 0);
  f.view.focusFor(f.ticket, true); f.view.selectionFor(f.ticket, 2, 0);
  assert.equal(f.selections[0][1], 2); assert.equal(f.selections[0][2], 0);
});

test('child controllers are stable through refresh and restore confirmed selection after a frame', async () => {
  const f = rowFixture(), controller = f.view.controller; f.view.focusFor(f.ticket, true);
  f.view.row.value = text('abc', { selection_base: 2, selection_extent: 0 }); f.view.rowChanged(); await tick();
  assert.equal(f.view.controller, controller); assert.deepEqual(controller.selections, [[2, 0]]);
  f.view.selectionFor(f.view.session, 2, 0); assert.equal(f.selections.length, 0);
});

test('a stale selection refresh cannot move the caret during ordinary native typing', async () => {
  const f = rowFixture(), controller = f.view.controller;
  f.view.focusFor(f.ticket, true);
  f.view.row.value = text('abc', { selection_base: 1, selection_extent: 1 });
  f.view.rowChanged();
  f.view.changeFor(f.ticket, 'abcd');
  f.view.row.value = text('abcd', { selection_base: 1, selection_extent: 1 });
  f.view.row.display_text = 'abcd';
  f.view.rowChanged();
  await tick();
  assert.deepEqual(controller.selections, []);
  f.view.selectionFor(f.ticket, 4, 4);
  f.view.row.value = text('abcd', { selection_base: 4, selection_extent: 4 });
  f.view.rowChanged();
  await tick();
  assert.deepEqual(controller.selections, []);
  assert.equal(f.selections.at(-1)[1], 4);
});

test('child does not attempt arbitrary composition restore or confirmed cursor during pending', async () => {
  const f = rowFixture(); f.view.focusFor(f.ticket, true);
  f.view.row.value = text('a候bc', { selection_base: 2, selection_extent: 2, composing_start: 1, composing_end: 2 });
  f.view.rowChanged(); await tick(); assert.equal(f.view.controller.selections.length, 0);
  f.view.row.pending = true; f.view.row.value = text('abc', { selection_base: 1, selection_extent: 1 });
  f.view.rowChanged(); await tick(); assert.equal(f.view.controller.selections.length, 0);
});

test('child old incarnation callbacks and destroyed controller queued selection are revoked', async () => {
  const f = rowFixture(); f.view.row.incarnation = 2; f.view.rowChanged();
  f.view.changeFor(f.ticket, 'old'); assert.equal(f.inputs.length, 0);
  f.view.focusFor(f.view.session, true); f.view.row.value = text('abc', { selection_base: 1, selection_extent: 1 });
  f.view.rowChanged(); f.view.aboutToDisappear(); await tick();
  assert.equal(f.view.controller.selections.length, 0); assert.equal(f.view.controller.stopped, 1);
});

test('same local row ID on another owner cannot admit old callbacks', () => {
  const f = rowFixture(); f.view.owner = 'owner-B'; f.view.rowChanged(); f.view.changeFor(f.ticket, 'borrowed');
  assert.equal(f.inputs.length, 0);
});

test('actual builder uses SDK adaptive1..3 SCROLL lines with full source and Flutter row geometry', () => {
  assert.match(source, /\.minLines\(1\)\.maxLines\(3,\s*\{\s*overflowMode:\s*MaxLinesMode\.SCROLL\s*\}\)\.textOverflow\(TextOverflow\.None\)/);
  assert.match(source, /\.lineHeight\('23\.1fp'\)/); assert.doesNotMatch(source, /\.height\(76\)|onContentSizeChange|\.maxLength\(/);
  assert.match(source, /fontSize\(11\).*fontWeight\(600\)/);
  assert.match(source, /this\.icon\(code, 17, this\.controlInk \|\| this\.muted\)/);
  assert.match(source, /this\.icon\(0xf6e3, 18, this\.muted\)/);
  assert.match(source, /\.height\(40\)\.width\(40\)/); assert.match(source, /\.height\(40\)\.width\(36\)/);
  assert.match(source, /borderWidth\(\{ bottom: this\.focused \? 1 : 0 \}\)/);
});

test('new card todos use the same material glyphs and translated control hints as the Flutter tip editor', () => {
  assert.match(source, /String\.fromCodePoint\(code\)\)\.fontFamily\('MorrowIcons'\)/);
  assert.match(source, /this\.icon\(0xf796, 23, this\.accent\)/);
  assert.match(source, /ButtonType\.Capsule[\s\S]*?this\.icon\(0xf537, 18, this\.accent\)\s+Text\(this\.t\('添加一条'\)\)/);
  assert.match(source, /\.id\('editor-todo-add'\)[\s\S]*?this\.state\.rows\.length < 100[\s\S]*?this\.state\.count < 1000[\s\S]*?this\.addRow\(\)/);
  assert.match(source, /accessibilityText\(this\.t\(description\)\)\.bindTips\(this\.t\(description\)\)/);
  assert.match(source, /accessibilityText\(this\.t\('拖拽排序'\)\)\.bindTips\(this\.t\('拖拽排序'\)\)/);
  assert.match(source, /alpha\(this\.previewSurface, this\.dark \? \.3 : \.58\)/);
  for (const [id, code, label] of [['up', '0xf57e', '上移'], ['down', '0xf575', '下移'], ['remove', '0xf647', '删除此条']]) {
    assert.ok(source.includes("this.action(this.actionId('" + id + "', ticket), " + code + ", '" + label + "'"));
  }
});

test('todo action IDs follow the row on move and distinguish a new editor with the same row ID', async () => {
  const f = fixture('one\ntwo'); await tick();
  const first = f.ticket(), second = f.ticket(1);
  const ids = ticket => ['drag', 'up', 'down', 'remove'].map(action => f.view.actionId(action, ticket));
  const initial = ids(first);
  assert.equal(initial[0], 'editor-todo-drag:' + encodeURIComponent(first.owner) + ':' + first.id);
  assert.equal(new Set([...initial, ...ids(second)]).size, 8);
  f.view.moveFor(first, 1);
  assert.equal(f.raw.text, 'two\none');
  assert.deepEqual(ids(f.ticket(1)), initial);
  assert.equal(ids({ ...first, owner: 'draft:two' })[2], 'editor-todo-down:draft%3Atwo:' + first.id);
});

test('parent Unknown status keeps complete raw retain permission and separately blocks business readiness', async () => {
  const f = fixture('a', { format: async () => { throw new Error('Unknown'); } });
  await f.view.inputFor(f.ticket(), 'full raw 😀'); const status = f.statuses.at(-1);
  assert.equal(status.owner, f.view.ownerKey); assert.equal(status.revision, f.view.revision);
  assert.equal(JSON.stringify(status.value), JSON.stringify(f.raw)); assert.equal(status.raw_capture_complete, true);
  assert.equal(status.business_ready, false); assert.equal(status.format_pending, false);
  assert.equal(status.capture_error, ''); assert.match(status.format_error, /Unknown/);
});

test('valid preview reports complete captured composition rather than formatter failure', async () => {
  const f = fixture('a'); await f.view.inputFor(f.ticket(), 'a', { value: '候😀', offset: 1 });
  const status = f.statuses.at(-1); assert.equal(status.value.text, 'a候😀');
  assert.equal(status.value.composing_start, 1); assert.equal(status.value.composing_end, 4);
  assert.equal(status.raw_capture_complete, true); assert.equal(status.business_ready, false);
  assert.equal(status.format_pending, false); assert.equal(status.format_error, '');
});

test('unlocatable preview reports capture incomplete and preserves exact old raw identity', async () => {
  const f = fixture('old'); await f.view.inputFor(f.ticket(), 'new', { value: '候', offset: 99 });
  const status = f.statuses.at(-1); assert.equal(status.raw_capture_complete, false); assert.equal(status.business_ready, false);
  assert.equal(status.value.text, 'old'); assert.match(status.capture_error, /位置/);
  assert.equal(JSON.stringify(status.value), JSON.stringify(f.raw));
});

test('invalid new-owner source status does not borrow previous owner row state', () => {
  const f = fixture('old'); f.switchOwner('new-owner', text('new raw', { selection_base: 99 }));
  const status = f.statuses.at(-1); assert.equal(status.owner, 'new-owner'); assert.equal(status.revision, f.view.revision);
  assert.equal(status.value.text, 'new raw'); assert.equal(status.raw_capture_complete, false);
  assert.equal(status.business_ready, false); assert.match(status.capture_error, /位置/);
});

test('failed nonmutating Add count does not misreport the current full raw as capture-incomplete', async () => {
  const f = fixture('a'); await tick(); f.view.model.countCache.clear();
  f.view.count = async () => { throw new Error('AddCountUnknown'); };
  await f.view.addRow(); assert.equal(f.raw.text, 'a'); assert.equal(f.view.state.rows.length, 1);
  assert.equal(f.view.model.status().raw_capture_complete, true); assert.equal(f.view.model.status().business_ready, true);
  assert.equal(f.statuses.at(-1).raw_capture_complete, true); assert.match(f.view.state.error, /AddCountUnknown/);
});

test('disable pending preserves raw retain permission but cannot turn canceled format into a confirmed receipt', async () => {
  const wait = deferred(), f = fixture('a', { format: () => wait.promise });
  const running = f.view.inputFor(f.ticket(), 'complete pending raw'); await tick();
  f.view.editingEnabled = false; f.view.availabilityChanged();
  assert.equal(f.statuses.at(-1).raw_capture_complete, true); assert.equal(f.statuses.at(-1).business_ready, false);
  f.view.editingEnabled = true; f.view.availabilityChanged();
  wait.resolve({ action: 'accepted', value: text('late') }); await running;
  assert.equal(f.raw.text, 'complete pending raw'); assert.equal(f.statuses.at(-1).business_ready, false);
  assert.equal(f.statuses.at(-1).value.text, 'complete pending raw');
});

test('disabled same-owner parent input and selection notify complete events without raw mutation or formatting', async () => {
  const formats = [], notifications = [], f = fixture('a\nb', { format: async (...args) => { formats.push(args); return { action: 'accepted', value: args[1] }; } });
  const ticket = f.ticket(1), original = JSON.stringify(f.raw), preview = { value: '候😀\r\n', offset: 9 };
  f.view.onUncaptured = (...args) => notifications.push(args); f.view.editingEnabled = false; f.view.availabilityChanged();
  await f.view.inputFor(ticket, 'whole\nraw😀', preview); await f.view.selectionFor(ticket, 7, 2);
  assert.equal(notifications.length, 2); assert.equal(notifications[0][0], 'owner-A'); assert.equal(notifications[0][1], ticket.id);
  assert.deepEqual(JSON.parse(notifications[0][2]), { kind: 'input', text: 'whole\nraw😀', preview });
  assert.deepEqual(JSON.parse(notifications[1][2]), { kind: 'selection', base: 7, extent: 2 });
  assert.equal(JSON.stringify(f.raw), original); assert.equal(f.captures.length, 0); assert.equal(formats.length, 0);
});

test('disabled current parent ticket can notify after epoch preflight is invalidated but old identity never does', async () => {
  const notifications = [], f = fixture('a'); const ticket = f.ticket();
  f.view.onUncaptured = (...args) => notifications.push(args); f.view.editingEnabled = false; f.view.availabilityChanged();
  const current = f.view.isCurrent;
  f.view.isCurrent = () => false;
  await f.view.inputFor(ticket, 'unconfirmed'); assert.equal(notifications.length, 1);
  f.view.isCurrent = current;
  f.view.editingEnabled = true; f.view.availabilityChanged(); f.view.editingEnabled = false; f.view.availabilityChanged();
  await f.view.selectionFor(ticket, 0, 0); assert.equal(notifications.length, 1);
  f.switchOwner(); await f.view.inputFor(ticket, 'foreign'); await f.view.selectionFor(ticket, 1, 1);
  assert.equal(notifications.length, 1); f.view.aboutToDisappear();
  await f.view.inputFor(f.ticket(), 'destroyed'); assert.equal(notifications.length, 1);
});

test('disabled actual child input/selection forward raw events without changing its text or invoking normal capture', () => {
  const notifications = [], f = rowFixture(); f.view.onUncaptured = (...args) => notifications.push(args);
  f.view.focusFor(f.ticket, true); f.view.editingEnabled = false;
  const original = f.view.text, preview = { value: '候😀', offset: 1 };
  f.view.changeFor(f.ticket, 'unconfirmed raw', preview); f.view.selectionFor(f.ticket, 2, 0);
  assert.equal(notifications.length, 2); assert.equal(notifications[0][0], f.ticket);
  assert.deepEqual(JSON.parse(notifications[0][1]), { kind: 'input', text: 'unconfirmed raw', preview });
  assert.deepEqual(JSON.parse(notifications[1][1]), { kind: 'selection', base: 2, extent: 0 });
  assert.equal(f.view.text, original); assert.equal(f.inputs.length, 0); assert.equal(f.selections.length, 0);
});

test('disabled child refuses old owner/incarnation/disposed callbacks and current child notification reaches parent', () => {
  const notifications = [], parent = fixture('a'), child = new EditorTodoRowInput();
  child.owner = parent.view.ownerKey; child.row = parent.view.state.rows[0]; child.editingEnabled = false;
  parent.view.editingEnabled = false; parent.view.availabilityChanged();
  parent.view.onUncaptured = (...args) => notifications.push(args);
  child.onUncaptured = (ticket, event) => parent.view.uncapturedFor(ticket, event); child.aboutToAppear();
  const ticket = child.session; child.changeFor(ticket, 'same owner'); assert.equal(notifications.length, 1);
  child.row = Object.assign(new model.EditorTodoRow(), child.row, { incarnation: ticket.incarnation + 1 }); child.rowChanged();
  child.changeFor(ticket, 'old incarnation'); child.selectionFor(ticket, 1, 1); assert.equal(notifications.length, 1);
  child.owner = 'foreign-owner'; child.rowChanged(); child.changeFor(ticket, 'old owner'); assert.equal(notifications.length, 1);
  child.aboutToDisappear(); child.changeFor(child.session, 'destroyed'); assert.equal(notifications.length, 1);
  assert.equal(parent.captures.length, 0); assert.equal(parent.raw.text, 'a');
});

test('restored disabled unfocused row initialization does not report a missing raw selection', async () => {
  const parent = fixture('first 汉字 🧪 é.'), child = new EditorTodoRowInput(), notifications = [];
  const original = JSON.stringify(parent.raw);
  parent.view.onUncaptured = (...args) => notifications.push(args);
  parent.view.editingEnabled = false; parent.view.availabilityChanged();
  child.owner = parent.view.ownerKey; child.row = parent.view.state.rows[0]; child.editingEnabled = false;
  child.onUncaptured = (ticket, event) => parent.view.uncapturedFor(ticket, event); child.aboutToAppear();
  child.selectionFor(child.session, 0, 0); child.selectionFor(child.session, -1, -1);
  assert.equal(notifications.length, 0); assert.equal(parent.captures.length, 0);
  assert.equal(JSON.stringify(parent.raw), original); assert.equal(parent.statuses.at(-1).raw_capture_complete, true);
  parent.view.editingEnabled = true; parent.view.availabilityChanged();
  child.row = parent.view.state.rows[0]; child.editingEnabled = true; child.rowChanged();
  child.selectionFor(child.session, 0, 0); await tick();
  assert.equal(notifications.length, 0); assert.equal(parent.captures.length, 0);
  assert.equal(JSON.stringify(parent.raw), original); assert.equal(parent.statuses.at(-1).raw_capture_complete, true);
  parent.view.aboutToDisappear(); child.aboutToDisappear();
});

test('already issued controller restoration echo remains identifiable after a focused row is disabled', async () => {
  const f = rowFixture(), notifications = []; f.view.onUncaptured = (...args) => notifications.push(args);
  f.view.focusFor(f.ticket, true); f.view.row.value = text('abc', { selection_base: 2, selection_extent: 0 });
  f.view.rowChanged(); await tick(); assert.deepEqual(f.view.controller.selections, [[2, 0]]);
  f.view.editingEnabled = false; f.view.selectionFor(f.view.session, 2, 0);
  assert.equal(notifications.length, 0); assert.equal(f.selections.length, 0);
  f.view.selectionFor(f.view.session, 0, 2);
  assert.equal(notifications.length, 1); assert.deepEqual(JSON.parse(notifications[0][1]), { kind: 'selection', base: 0, extent: 2 });
  assert.equal(f.view.text, 'abc'); assert.equal(f.inputs.length, 0); assert.equal(f.selections.length, 0);
});

test('disabled blur revokes current focus after a delivered genuine selection, while all text input remains observable', () => {
  const f = rowFixture(), notifications = []; f.view.onUncaptured = (...args) => notifications.push(args);
  f.view.focusFor(f.ticket, true); f.view.editingEnabled = false; f.view.selectionFor(f.ticket, 2, 0);
  assert.equal(notifications.length, 1); assert.equal(f.view.focused, true);
  f.view.focusFor(f.ticket, false); assert.equal(f.view.focused, false);
  f.view.selectionFor(f.ticket, 0, 0); assert.equal(notifications.length, 1);
  const preview = { value: '候😀', offset: 99 }; f.view.changeFor(f.ticket, 'unconfirmed raw', preview);
  assert.equal(notifications.length, 2); assert.deepEqual(JSON.parse(notifications[1][1]), { kind: 'input', text: 'unconfirmed raw', preview });
  assert.equal(f.view.text, 'abc'); assert.equal(f.inputs.length, 0); assert.equal(f.selections.length, 0);
});

test('disabled focused invalid or absent-selection positions are retained, never mistaken for an unissued restoration', () => {
  const f = rowFixture(), notifications = []; f.view.onUncaptured = (...args) => notifications.push(args);
  f.view.focusFor(f.ticket, true); f.view.editingEnabled = false;
  f.view.selectionFor(f.ticket, -1, -1); f.view.selectionFor(f.ticket, 99, -2);
  assert.deepEqual(notifications.map(row => JSON.parse(row[1])), [
    { kind: 'selection', base: -1, extent: -1 }, { kind: 'selection', base: 99, extent: -2 }
  ]);
  assert.equal(f.view.controller.selections.length, 0); assert.equal(f.inputs.length, 0); assert.equal(f.selections.length, 0);
});

test('old row identity cannot consume a new controller echo or blur the new incarnation', async () => {
  const f = rowFixture(), notifications = []; f.view.onUncaptured = (...args) => notifications.push(args);
  f.view.focusFor(f.ticket, true); f.view.row.incarnation = 2;
  f.view.row.value = text('abc', { selection_base: 2, selection_extent: 0 }); f.view.rowChanged(); await tick();
  f.view.editingEnabled = false; f.view.selectionFor(f.ticket, 2, 0); f.view.focusFor(f.ticket, false);
  assert.equal(notifications.length, 0); assert.equal(f.view.focused, true); assert.equal(f.view.expectedBase, 2);
  f.view.selectionFor(f.view.session, 2, 0); assert.equal(f.view.expectedBase, -1); assert.equal(notifications.length, 0);
  f.view.selectionFor(f.view.session, 0, 2); assert.equal(notifications.length, 1);
});

test('refreshing a pending row invalidates the previous incarnation controller restoration marker', async () => {
  const f = rowFixture(), notifications = []; f.view.onUncaptured = (...args) => notifications.push(args);
  f.view.focusFor(f.ticket, true); f.view.row.value = text('abc', { selection_base: 2, selection_extent: 0 });
  f.view.rowChanged(); await tick(); assert.equal(f.view.expectedBase, 2);
  f.view.row.incarnation = 2; f.view.row.pending = true; f.view.rowChanged();
  assert.equal(f.view.expectedBase, -1); f.view.editingEnabled = false; f.view.selectionFor(f.view.session, 2, 0);
  assert.equal(notifications.length, 1); assert.deepEqual(JSON.parse(notifications[0][1]), { kind: 'selection', base: 2, extent: 0 });
  assert.equal(f.view.controller.selections.length, 1); assert.equal(f.selections.length, 0);
});

for (const order of [['revision', 'source'], ['source', 'revision']]) {
  test('actual per-prop ' + order.join('-first-') + ' self echo preserves changed-text pending formatter and exact ACK', async () => {
    const wait = deferred(), formats = [], f = fixture('old', { deferProps: true, format: (oldValue, newValue, remaining, owned) => {
      formats.push({ oldValue: draft.copyText(oldValue), newValue: draft.copyText(newValue), remaining, owned }); return wait.promise;
    } });
    const original = f.ticket(), running = f.view.inputFor(original, 'whole candidate 😀'); await tick();
    assert.equal(formats.length, 1); assert.equal(f.view.revision, 0); assert.equal(f.view.source.text, 'old');
    assert.equal(f.view.state.value.text, 'whole candidate 😀'); const statusCount = f.statuses.length;
    f.deliver(order[0]);
    assert.equal(f.statuses.length, statusCount); assert.equal(f.ticket().incarnation, original.incarnation);
    assert.equal(f.view.model.status().format_pending, true); assert.equal(f.view.model.status().business_ready, false);
    assert.equal(formats[0].owned(), true); assert.equal(f.view.model.status().format_error, '');
    f.deliver(order[1]);
    assert.equal(f.ticket().incarnation, original.incarnation); assert.equal(f.view.model.status().format_pending, true);
    assert.equal(f.view.model.status().business_ready, false); assert.equal(formats[0].owned(), true);
    assert.equal(f.captures.length, 1); assert.equal(JSON.stringify(f.view.state.value), JSON.stringify(f.raw));
    wait.resolve({ action: 'accepted', value: draft.copyText(formats[0].newValue) }); await running;
    assert.equal(f.captures.length, 2); assert.equal(f.raw.text, 'whole candidate 😀');
    assert.equal(f.view.model.status().format_pending, false); assert.equal(f.view.model.status().business_ready, true);
    assert.equal(f.view.model.status().format_error, ''); f.view.aboutToDisappear();
  });
}

test('actual per-prop self selection echo preserves latest same-text formatter, reverse positions and stale-reply fence', async () => {
  const waits = [deferred(), deferred()], formats = [], f = fixture('abc', { deferProps: true, format: (oldValue, newValue, remaining, owned) => {
    const index = formats.length; formats.push({ oldValue: draft.copyText(oldValue), newValue: draft.copyText(newValue), remaining, owned }); return waits[index].promise;
  } });
  f.external(text('abc', { selection_base: 0, selection_extent: 0 })); f.deliver('revision'); f.deliver('source');
  const original = f.ticket(), input = f.view.inputFor(original, 'abc'); await tick();
  const selecting = f.view.selectionFor(original, 2, 0); await tick();
  assert.equal(formats.length, 2); assert.equal(f.raw.text, f.view.source.text);
  assert.equal(f.view.source.selection_base, 0); assert.equal(f.raw.selection_base, 2); assert.equal(f.raw.selection_extent, 0);
  const statusCount = f.statuses.length; f.deliver('revision');
  assert.equal(f.statuses.length, statusCount); assert.equal(f.ticket().incarnation, original.incarnation);
  assert.equal(f.view.model.status().format_pending, true); assert.equal(f.view.model.status().business_ready, false);
  assert.equal(f.view.model.status().format_error, ''); f.deliver('source');
  assert.equal(f.ticket().incarnation, original.incarnation); assert.equal(formats[1].owned(), true); assert.equal(formats[0].owned(), false);
  waits[0].resolve({ action: 'accepted', value: draft.copyText(formats[0].newValue) }); await input;
  assert.equal(f.captures.length, 2); assert.equal(f.view.model.status().format_pending, true);
  assert.equal(f.view.model.status().business_ready, false); assert.equal(f.raw.selection_base, 2);
  waits[1].resolve({ action: 'accepted', value: draft.copyText(formats[1].newValue) }); await selecting;
  assert.equal(f.captures.length, 3); assert.equal(f.raw.selection_base, 2); assert.equal(f.raw.selection_extent, 0);
  assert.equal(f.view.model.status().business_ready, true); assert.equal(f.view.model.status().format_error, ''); f.view.aboutToDisappear();
});

test('actual per-prop self composition-commit echo keeps same-text full raw and confirms only the exact formatter ACK', async () => {
  const wait = deferred(), formats = [], f = fixture('abc', { deferProps: true, format: (oldValue, newValue, remaining, owned) => {
    formats.push({ oldValue: draft.copyText(oldValue), newValue: draft.copyText(newValue), remaining, owned }); return wait.promise;
  } });
  f.external(text('abc', { selection_base: 2, selection_extent: 2, composing_start: 0, composing_end: 2 }));
  f.deliver('revision'); f.deliver('source');
  const original = f.ticket(), running = f.view.inputFor(original, 'abc'); await tick();
  assert.equal(formats.length, 1); assert.equal(f.raw.text, f.view.source.text);
  assert.equal(f.view.source.composing_start, 0); assert.equal(f.raw.composing_start, -1);
  const statusCount = f.statuses.length; f.deliver('revision');
  assert.equal(f.statuses.length, statusCount); assert.equal(f.ticket().incarnation, original.incarnation);
  assert.equal(f.view.model.status().format_error, ''); assert.equal(f.view.model.status().business_ready, false);
  f.deliver('source'); assert.equal(f.ticket().incarnation, original.incarnation);
  assert.equal(f.view.model.status().format_pending, true); assert.equal(formats[0].owned(), true);
  wait.resolve({ action: 'accepted', value: draft.copyText(formats[0].newValue) }); await running;
  assert.equal(f.captures.length, 2); assert.equal(f.raw.composing_start, -1); assert.equal(f.raw.composing_end, -1);
  assert.equal(f.raw.selection_base, 2); assert.equal(f.view.model.status().business_ready, true);
  assert.equal(f.view.model.status().format_error, ''); f.view.aboutToDisappear();
});

test('actual full external replacement still cancels the older formatter after mixed props are deferred', async () => {
  const wait = deferred(), formats = [], f = fixture('old', { deferProps: true, format: (_old, value, _remaining, owned) => {
    formats.push({ value: draft.copyText(value), owned }); return wait.promise;
  } });
  const original = f.ticket(), running = f.view.inputFor(original, 'complete pending'); await tick();
  f.deliver('revision'); f.deliver('source'); assert.equal(f.view.model.status().format_pending, true);
  f.external(text('external complete value', { selection_base: 3, selection_extent: 1, directional: true }));
  const statusCount = f.statuses.length; f.deliver('revision');
  assert.equal(f.statuses.length, statusCount); assert.equal(f.ticket().incarnation, original.incarnation);
  assert.equal(f.view.model.status().format_pending, true); assert.equal(formats[0].owned(), false);
  f.deliver('source'); assert.notEqual(f.ticket().incarnation, original.incarnation);
  assert.equal(f.view.model.status().format_pending, false); assert.equal(JSON.stringify(f.view.state.value), JSON.stringify(f.raw));
  wait.resolve({ action: 'accepted', value: draft.copyText(formats[0].value) }); await running;
  assert.equal(f.captures.length, 1); assert.equal(f.raw.text, 'external complete value'); assert.equal(f.raw.selection_base, 3);
  await f.view.inputFor(original, 'borrowed old row'); assert.equal(f.captures.length, 1); f.view.aboutToDisappear();
});

test('actual new-owner prop delivery cannot clear old-owner rows or areas until its complete parent snapshot arrives', async () => {
  const f = fixture('old', { deferProps: true }), original = f.ticket();
  f.view.areaFor(original, { globalPosition: { y: 90 }, height: 40 });
  const focusEpoch = f.view.focusIntentEpoch, statusCount = f.statuses.length;
  f.external(text('new owner raw'), 'owner-B'); f.deliver('ownerKey');
  assert.equal(f.view.state.owner, 'owner-A'); assert.equal(f.view.areas.size, 1);
  assert.equal(f.view.focusIntentEpoch, focusEpoch); assert.equal(f.statuses.length, statusCount);
  await f.view.inputFor(original, 'old callback'); assert.equal(f.captures.length, 0);
  f.deliver('revision'); assert.equal(f.view.state.owner, 'owner-A'); assert.equal(f.view.areas.size, 1);
  f.deliver('source'); assert.equal(f.view.state.owner, 'owner-B'); assert.equal(f.view.areas.size, 0);
  assert.ok(f.view.focusIntentEpoch > focusEpoch); assert.equal(f.view.state.value.text, 'new owner raw');
  await f.view.selectionFor(original, 1, 0); assert.equal(f.captures.length, 0); f.view.aboutToDisappear();
});

test('actual disabled restore admits its complete parent snapshot without allowing editing or reusing an old row ticket', async () => {
  const notifications = [], f = fixture('old', { deferProps: true }), original = f.ticket();
  f.view.onUncaptured = (...args) => notifications.push(args);
  f.view.editingEnabled = false; f.view.availabilityChanged();
  const restored = text('restored 汉字 🧪 é.', { selection_base: 3, selection_extent: 1, directional: true });
  f.external(restored); const statusCount = f.statuses.length; f.deliver('revision');
  assert.equal(f.statuses.length, statusCount); assert.equal(f.view.state.value.text, 'old');
  f.deliver('source'); assert.equal(JSON.stringify(f.view.state.value), JSON.stringify(restored));
  assert.equal(f.view.model.status().raw_capture_complete, true); assert.equal(f.view.model.status().format_pending, false);
  assert.equal(f.view.model.active, false); assert.notEqual(f.ticket().incarnation, original.incarnation);
  await f.view.inputFor(original, 'old callback'); assert.equal(notifications.length, 0);
  await f.view.inputFor(f.ticket(), 'real disabled input'); assert.equal(notifications.length, 1);
  assert.deepEqual(JSON.parse(notifications[0][2]), { kind: 'input', text: 'real disabled input' });
  assert.equal(f.captures.length, 0); assert.equal(JSON.stringify(f.raw), JSON.stringify(restored));
  f.view.editingEnabled = true; f.view.availabilityChanged();
  assert.equal(f.view.model.active, true); assert.equal(JSON.stringify(f.view.state.value), JSON.stringify(restored));
  assert.equal(f.captures.length, 0); f.view.aboutToDisappear();
});

test('initial disabled display callback with exact empty-minus-one preview is acknowledged once without a raw event', () => {
  const f = rowFixture({ enabled: false, value: text('first 汉字 🧪 é.', { selection_base: 15, selection_extent: 15, affinity: 0, directional: true }) });
  const raw = JSON.stringify(f.view.row.value), control = f.view.controller, serial = f.view.serial;
  f.view.changeFor(f.ticket, f.view.text, { value: '', offset: -1 });
  assert.equal(f.notifications.length, 0); assert.equal(f.inputs.length, 0); assert.equal(f.selections.length, 0);
  assert.equal(JSON.stringify(f.view.row.value), raw); assert.equal(f.view.controller, control); assert.equal(f.view.serial, serial);
  assert.equal(f.view.initialEcho, undefined);
  f.view.changeFor(f.ticket, f.view.text, { value: '', offset: -1 });
  assert.equal(f.notifications.length, 1);
  assert.deepEqual(JSON.parse(f.notifications[0][1]), { kind: 'input', text: 'first 汉字 🧪 é.', preview: { value: '', offset: -1 } });
  assert.equal(JSON.stringify(f.view.row.value), raw);
});

test('an absent preview initial callback is acknowledged once on either initial enabled state', () => {
  for (const enabled of [false, true]) {
    const f = rowFixture({ enabled }); f.view.changeFor(f.ticket, 'abc');
    assert.equal(f.notifications.length, 0); assert.equal(f.inputs.length, 0); assert.equal(f.view.text, 'abc');
    f.view.changeFor(f.ticket, 'abc');
    assert.equal(f.notifications.length, enabled ? 0 : 1); assert.equal(f.inputs.length, enabled ? 1 : 0);
  }
});

test('first different input consumes the initial capability and every later same-text event stays observable', () => {
  const f = rowFixture({ enabled: false });
  f.view.changeFor(f.ticket, 'different'); f.view.changeFor(f.ticket, 'abc', { value: '', offset: -1 });
  assert.deepEqual(f.notifications.map(row => JSON.parse(row[1])), [
    { kind: 'input', text: 'different' }, { kind: 'input', text: 'abc', preview: { value: '', offset: -1 } }
  ]);
  assert.equal(f.view.text, 'abc'); assert.equal(f.view.row.value.text, 'abc'); assert.equal(f.inputs.length, 0);
});

test('nonempty, other-offset, malformed or null preview cannot acknowledge even a matching initial display', () => {
  const previews = [{ value: '候😀', offset: -1 }, { value: '', offset: 0 }, { value: '', offset: 99 },
    { value: '', offset: ' -1' }, { value: undefined, offset: -1 }, {}, null];
  for (const preview of previews) {
    const f = rowFixture({ enabled: false }); f.view.changeFor(f.ticket, 'abc', preview);
    assert.equal(f.notifications.length, 1); assert.equal(f.view.initialEcho, undefined);
    assert.equal(f.view.row.value.text, 'abc'); assert.equal(f.view.text, 'abc'); assert.equal(f.inputs.length, 0);
    f.view.changeFor(f.ticket, 'abc', { value: '', offset: -1 }); assert.equal(f.notifications.length, 2);
  }
});

test('any admitted focus including disabled focus and blur revokes initial display acknowledgement', () => {
  for (const focus of [true, false]) {
    const f = rowFixture({ enabled: false }); f.view.focusFor(f.ticket, focus);
    assert.equal(f.view.focused, false); f.view.changeFor(f.ticket, 'abc', { value: '', offset: -1 });
    assert.equal(f.notifications.length, 1); assert.equal(f.inputs.length, 0); assert.equal(f.focuses.length, 0);
  }
});

test('same-text input after real focus and a disabled blur remains captured as a complete unresolved event', () => {
  const f = rowFixture(); f.view.focusFor(f.ticket, true); f.view.editingEnabled = false;
  f.view.changeFor(f.ticket, 'abc'); f.view.focusFor(f.ticket, false);
  f.view.changeFor(f.ticket, 'abc', { value: '', offset: -1 });
  assert.deepEqual(f.notifications.map(row => JSON.parse(row[1])), [
    { kind: 'input', text: 'abc' }, { kind: 'input', text: 'abc', preview: { value: '', offset: -1 } }
  ]);
  assert.equal(f.inputs.length, 0); assert.equal(f.view.text, 'abc'); assert.equal(f.view.focused, false);
});

test('a row refresh even with identical bytes never rearms the initial display capability', () => {
  const f = rowFixture({ enabled: false }); f.view.rowChanged();
  f.view.changeFor(f.view.session, 'abc', { value: '', offset: -1 });
  assert.equal(f.notifications.length, 1); assert.equal(f.view.initialEcho, undefined);
  f.view.row.incarnation++; f.view.rowChanged(); f.view.changeFor(f.view.session, 'abc');
  assert.equal(f.notifications.length, 2); assert.equal(f.inputs.length, 0);
});

test('old owner or incarnation input and focus cannot consume a new instance initial display capability', () => {
  for (const patch of [{ owner: 'old-owner' }, { incarnation: 0 }, { id: 'old-row' }]) {
    const f = rowFixture({ enabled: false }), old = Object.assign(new model.EditorTodoTicket(), f.ticket, patch);
    const echo = f.view.initialEcho; f.view.changeFor(old, 'abc', { value: 'old preview', offset: 0 });
    f.view.focusFor(old, true); f.view.focusFor(old, false);
    assert.equal(f.view.initialEcho, echo); assert.equal(f.notifications.length, 0); assert.equal(f.view.everFocused, false);
    f.view.changeFor(f.ticket, 'abc', { value: '', offset: -1 }); assert.equal(f.notifications.length, 0);
    f.view.changeFor(f.ticket, 'abc'); assert.equal(f.notifications.length, 1);
  }
});

test('complete initial raw snapshot checks every TextValue field instead of only equal text', () => {
  const changes = { text: 'different raw', selection_base: 0, selection_extent: 0, affinity: 1, directional: true,
    composing_start: 0, composing_end: 0 };
  for (const [field, value] of Object.entries(changes)) {
    const f = rowFixture({ enabled: false }); f.view.row.value[field] = value;
    const raw = JSON.stringify(f.view.row.value); f.view.changeFor(f.ticket, 'abc', { value: '', offset: -1 });
    assert.equal(f.notifications.length, 1, field); assert.equal(JSON.stringify(f.view.row.value), raw, field);
    assert.equal(f.inputs.length, 0); assert.equal(f.view.text, 'abc');
  }
});

test('pending, original composition or mismatched raw display do not qualify as initial display echoes', () => {
  const options = [{ pending: true }, { value: text('abc', { composing_start: 0, composing_end: 1 }) },
    { value: text('abc', { composing_start: 0, composing_end: 0 }) }, { display: 'different display' }];
  for (const option of options) {
    const f = rowFixture({ enabled: false, ...option }); const raw = JSON.stringify(f.view.row.value);
    f.view.changeFor(f.ticket, f.view.text, { value: '', offset: -1 });
    assert.equal(f.notifications.length, 1); assert.equal(JSON.stringify(f.view.row.value), raw); assert.equal(f.inputs.length, 0);
  }
  const pending = rowFixture({ enabled: false }); pending.view.row.pending = true;
  pending.view.changeFor(pending.ticket, 'abc'); assert.equal(pending.notifications.length, 1);
  const initiallyPending = rowFixture({ enabled: false, pending: true }); initiallyPending.view.row.pending = false;
  initiallyPending.view.changeFor(initiallyPending.ticket, 'abc'); assert.equal(initiallyPending.notifications.length, 1);
});

test('controller, display and displayed control mutations invalidate the frozen initial capability', () => {
  for (const change of [f => { f.view.controller = new Controller(); }, f => { f.view.row.display_text = 'changed'; }, f => { f.view.text = 'changed'; }]) {
    const f = rowFixture({ enabled: false }); change(f); f.view.changeFor(f.ticket, 'abc', { value: '', offset: -1 });
    assert.equal(f.notifications.length, 1); assert.equal(f.inputs.length, 0);
  }
});

test('enabled changes and repeated lifecycle appearances never create a second initial capability', () => {
  const f = rowFixture({ enabled: false }); f.view.changeFor(f.ticket, 'abc');
  f.view.editingEnabled = true; f.view.editingEnabled = false;
  f.view.changeFor(f.ticket, 'abc'); assert.equal(f.notifications.length, 1);
  f.view.aboutToDisappear(); f.view.changeFor(f.ticket, 'abc'); assert.equal(f.notifications.length, 1);
  f.view.aboutToAppear(); f.view.changeFor(f.view.session, 'abc', { value: '', offset: -1 });
  assert.equal(f.notifications.length, 2); assert.equal(f.view.initialEcho, undefined);
  const untouched = rowFixture({ enabled: false }); untouched.view.aboutToDisappear(); untouched.view.aboutToAppear();
  untouched.view.changeFor(untouched.view.session, 'abc'); assert.equal(untouched.notifications.length, 1);
});

test('matching initial display leaves complete model raw, epoch, status and prior Unknown untouched', async () => {
  const parent = fixture('old', { format: async () => { throw new Error('KnownUnknown'); } });
  await parent.view.inputFor(parent.ticket(), 'full kept 🧪'); await tick();
  parent.view.editingEnabled = false; parent.view.availabilityChanged();
  const notifications = [], child = new EditorTodoRowInput(); parent.view.onUncaptured = (...args) => notifications.push(args);
  child.owner = parent.view.ownerKey; child.row = parent.view.state.rows[0]; child.editingEnabled = false;
  child.onUncaptured = (ticket, event) => parent.view.uncapturedFor(ticket, event); child.aboutToAppear();
  const before = { raw: JSON.stringify(parent.raw), revision: parent.revision, status: JSON.stringify(parent.view.model.status()),
    statuses: parent.statuses.length, captures: parent.captures.length };
  child.changeFor(child.session, child.text, { value: '', offset: -1 });
  assert.equal(notifications.length, 0); assert.equal(JSON.stringify(parent.raw), before.raw); assert.equal(parent.revision, before.revision);
  assert.equal(JSON.stringify(parent.view.model.status()), before.status); assert.equal(parent.statuses.length, before.statuses);
  assert.equal(parent.captures.length, before.captures); assert.match(parent.view.model.status().format_error, /KnownUnknown/);
  assert.equal(parent.view.model.status().business_ready, false); child.aboutToDisappear(); parent.view.aboutToDisappear();
});

test('an incomplete preview with unmatched raw/display remains observable and cannot be cleared by equal control text', async () => {
  const parent = fixture('kept raw'); await parent.view.inputFor(parent.ticket(), 'different', { value: '候', offset: 99 });
  parent.view.editingEnabled = false; parent.view.availabilityChanged();
  const child = new EditorTodoRowInput(), notifications = [];
  parent.view.onUncaptured = (...args) => notifications.push(args);
  child.owner = parent.view.ownerKey; child.row = parent.view.state.rows[0]; child.editingEnabled = false;
  child.onUncaptured = (ticket, event) => parent.view.uncapturedFor(ticket, event); child.aboutToAppear();
  const raw = JSON.stringify(parent.raw), status = JSON.stringify(parent.view.model.status()), revision = parent.revision;
  child.changeFor(child.session, child.text);
  assert.equal(notifications.length, 1); assert.equal(JSON.stringify(parent.raw), raw); assert.equal(parent.revision, revision);
  assert.equal(JSON.stringify(parent.view.model.status()), status); assert.equal(parent.view.model.status().raw_capture_complete, false);
  assert.equal(parent.view.model.status().business_ready, false);
  child.changeFor(child.session, child.text); assert.equal(notifications.length, 2);
  child.aboutToDisappear(); parent.view.aboutToDisappear();
});
