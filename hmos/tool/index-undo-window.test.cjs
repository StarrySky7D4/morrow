'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const methods = ['workspaceContentChanged', 'refreshUndoWindows', 'undoOpen', 'foregroundChanged', 'current',
  'editorDeletionAction', 'mutate', 'command', 'ownsEditorView', 'clearDeleteNotice', 'showDeleteNotice',
  'submitRestore', 'restoreDeleted', 'undoDeletion'];
const fields = ['deleteNotice', 'deleteNoticeTimer', 'undoTimes', 'undoExpiryTimer'];
const model = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/model/CardDeletion.ets'), 'utf8');
const code = ts.transpileModule(model + '\nexport class Page {\n' +
  [...fields.map(name => member(name, true)), ...methods.map(name => member(name))].join('\n') + '\n}', {
  reportDiagnostics: true, compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual(code.diagnostics.filter(d => d.category === ts.DiagnosticCategory.Error), []);

function card(id, time) {
  return { id, source: 'revision-' + id, deleted: true, deleted_at: String(time) };
}

function fixture(cards) {
  const clock = { now: 12000 }, timers = new Map(), sent = [];
  let token = 0;
  const context = {
    exports: {}, Date: { now: () => clock.now }, util: { generateRandomUUID: () => 'operation' },
    require(name) { assert.equal(name, './Workbench'); return { Command: class {} }; },
    setTimeout(fn, delay) {
      const key = ++token;
      timers.set(key, { delay, fire() { timers.delete(key); fn(); } });
      return key;
    },
    clearTimeout(key) { timers.delete(key); }
  };
  vm.runInNewContext(code.outputText, context);
  const page = Object.assign(new context.exports.Page(), {
    cards, pageAlive: true, foreground: true, builtinWritable: true, pending: '', busy: false, taskEditId: '',
    appearanceView: {}, updateWorkspaceCards() {}, workspaceConditionsChanged() {}, updateMarkdown() {}, refreshFont() {},
    workbenchShortcutAvailable: () => true, submit(command) { sent.push(command); }
  });
  page.workspaceContentChanged();
  return { page, clock, timers, sent };
}

test('two delete times expire independently even when the snackbar was dismissed', () => {
  const a = card('a', 5000), b = card('b', 10000);
  const { page, clock, timers, sent } = fixture([a, b, card('old', 4000), card('malformed', '01000'), card('future', 14000)]);
  page.showDeleteNotice({ id: b.id, source: b.source, deletedAt: b.deleted_at });
  page.clearDeleteNotice();
  assert.deepEqual(page.cards.map(c => page.undoOpen(c)), [true, true, false, false, false]);
  assert.equal(timers.size, 1);
  const timer = timers.get(page.undoExpiryTimer);
  assert.equal(timer.delay, 1000);
  clock.now = 12999;
  page.restoreDeleted(a);
  assert.deepEqual(sent.map(cmd => [cmd.id, cmd.action, cmd.source, cmd.now_ms]), [['a', 'restore', a.source, '12999']]);
  clock.now = 13000;
  page.restoreDeleted(a);
  assert.equal(sent.length, 1, 'the tap itself is rejected before the timer runs');
  timer.fire();
  assert.deepEqual([...page.undoTimes], [b.deleted_at]);
  assert.equal(page.undoOpen(a), false);
  assert.equal(page.undoOpen(b), true);
  const next = timers.get(page.undoExpiryTimer);
  assert.equal(next.delay, 5000);
  clock.now = 18000;
  next.fire();
  assert.equal(page.undoOpen(b), false);
  assert.equal(page.undoOpen(page.cards.at(-1)), false, 'an initially future timestamp cannot enter on an unrelated timer');
  assert.equal(timers.size, 0);
});

test('new snapshots cancel old timers and foregrounding rechecks the original deadline', () => {
  const a = card('a', 5000), b = card('b', 10000);
  const { page, clock, timers, sent } = fixture([a]);
  const stale = timers.get(page.undoExpiryTimer);
  page.cards = [b];
  page.workspaceContentChanged();
  const next = page.undoExpiryTimer;
  assert.equal(timers.size, 1);
  assert.equal(timers.get(next).delay, 6000);
  stale.fire();
  assert.equal(page.undoExpiryTimer, next);
  page.restoreDeleted(a);
  assert.equal(sent.length, 0);
  page.foreground = false;
  page.restoreDeleted(b);
  assert.equal(sent.length, 0);
  clock.now = 18000;
  page.foreground = true;
  page.foregroundChanged();
  assert.equal(timers.size, 0);
  assert.equal(page.undoExpiryTimer, -1);
  assert.equal(page.undoOpen(b), false);
});

test('an old notice or deleted-card surface cannot replace a pending write or undo another revision', () => {
  const a = card('a', 5000);
  const { page, clock, timers, sent } = fixture([a]);
  const notice = { id: a.id, source: a.source, deletedAt: a.deleted_at };
  page.showDeleteNotice(notice);
  page.pending = 'literal original request';
  page.restoreDeleted(a);
  page.undoDeletion(notice);
  clock.now = 13000;
  timers.get(page.undoExpiryTimer).fire();
  assert.equal(page.pending, 'literal original request');
  assert.equal(sent.length, 0);
  page.pending = '';
  page.undoDeletion(notice);
  assert.equal(sent.length, 0);
  page.showDeleteNotice(notice);
  assert.equal(timers.get(page.deleteNoticeTimer).delay, 3000);
  assert.equal(page.undoOpen(a), false);
  page.submitRestore('another', 'unrelated', a.deleted_at);
  assert.equal(page.deleteNotice, notice);
});

test('editor undo is bound to the rendered operation and cannot become a fresh delete', () => {
  const a = card('a', 5000);
  const { page, clock, sent } = fixture([a]);
  Object.assign(page, { selected: a.id, editorOpen: true, editorViewOwner: 'editor', attachmentEditorIdentity: 'editor' });
  page.editorDeletionAction(a, 'other');
  page.cards = [{ ...a, deleted: false, source: 'restored' }];
  page.editorDeletionAction(a, 'editor');
  page.cards = [{ ...a, deleted_at: '10000' }];
  page.editorDeletionAction(a, 'editor');
  assert.equal(sent.length, 0);
  page.cards = [a];
  page.editorDeletionAction(a, 'editor');
  assert.deepEqual(sent.map(cmd => [cmd.action, cmd.now_ms]), [['restore', '12000']]);
  clock.now = 13000;
  page.editorDeletionAction(a, 'editor');
  page.mutate('restore');
  assert.equal(sent.length, 1);
});
