'use strict';
// Exercise the actual menu callbacks, detail button and PlainClipboard with a controlled system pasteboard.
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT_PATH || process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const methods = ['copyCard', 'copyTask', 'actionItem', 'menuItem', 'cardMenu', 'cardFavoriteLabel', 'workspaceQueryPending',
  'workbenchShortcutAvailable', 'settingsSurfaceVisible', 'foregroundSurfaceAvailable', 'topStudioDialog', 'workbenchMenuOpen',
  'canSelectDetailText', 'detailReceiptText', 'taskMenu', 'taskMenuCurrent', 'taskMenuAnchor', 'keyboardMenuDismissed',
  'taskContextCurrent', 'taskCardCurrent', 'taskCardComplete', 'hasVersionedTasks', 'sameTaskRows', 'renderedTaskEpoch', 'ownsEditorView'];
const click = member('DetailCopy').match(/\.onClick\((.+)\)\.id\('detail-copy'\)/)?.[1];
assert.ok(click, 'detail copy button handler');
const clipboard = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/model/PlainClipboard.ets'), 'utf8');
const result = ts.transpileModule(clipboard + '\nexport class Page {\n' + methods.map(name => member(name)).join('\n') +
  '\nbutton(card, library, epoch) { return ' + click + '; }\n}', {
  reportDiagnostics: true, compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual(result.diagnostics, []);

function fixture(surface, deleted = false) {
  const writes = [], pasteboard = {
    MIMETYPE_TEXT_PLAIN: 'text/plain', ShareOption: { LOCALDEVICE: 'local' },
    createData(type, text) {
      return { type, text, getProperty: () => ({ shareOption: 'default' }), setProperty(p) { this.share = p.shareOption; } };
    },
    getSystemPasteboard: () => ({ setDataSync(data) {
      writes.push([data.type, data.share, data.text]);
      if (pasteboard.fail) throw new Error('write failed');
    } })
  };
  const context = { exports: {}, require: name => { assert.equal(name, '@kit.BasicServicesKit'); return { pasteboard }; } };
  vm.runInNewContext(result.outputText, context);
  const task = { id: 't', text: '  保留换行\n🚲 ', completion: 2 };
  const card = { id: 'c', title: '标题 ', description: '  A\r\n\nB 🚲\n', source: 'abcd', revision: '8',
    content_kind: 'v2', tasks: [task], deleted };
  const editor = surface === 'editor', list = surface === 'list';
  const view = Object.assign(new context.exports.Page(), {
    cards: [card], pageAlive: true, foreground: true, ready: true, libraryScope: 'one', editorInputEpoch: 3,
    detailId: editor || list ? '' : card.id, selected: list ? '' : card.id, editorOpen: editor, editorViewOwner: 'owner',
    attachmentEditorIdentity: 'owner', section: deleted ? '回收站' : '概览', workspaceCards: { indexOf: () => 0 },
    musicView: {}, message: 'prior', keyboardMenuAnchor: '', t: text => text, canConfigureMaterial: () => false,
    undoOpen: () => false, currentEditorCardComplete: () => true, taskWriteReady: () => false
  });
  const action = menu => {
    const entry = menu.find(item => item.value === '复制');
    assert.equal(entry.enabled, true);
    return entry.action;
  };
  const copy = surface === 'detail' ? view.button(card, view.libraryScope, view.editorInputEpoch) :
    action(list ? view.cardMenu(card) : view.taskMenu(card, task, editor ? 'owner' : '', view.editorInputEpoch, true));
  return { view, writes, pasteboard, copy, card };
}

test('list and detail copy the exact card locally, including read-only and deleted cards', () => {
  for (const surface of ['list', 'detail']) for (const deleted of [false, true]) {
    const { view, writes, copy } = fixture(surface, deleted);
    view.pending = 'unconfirmed';
    copy();
    assert.deepEqual(writes, [['text/plain', 'local', '标题 \n\n  A\r\n\nB 🚲\n']]);
    assert.equal(view.message, '已复制卡片文字');
    assert.match(view.detailReceiptText(), /操作结果尚未确认.*已复制卡片文字/);
  }
});

test('task text remains copyable in read-only detail and editor menus, including after editor caret motion', () => {
  for (const surface of ['task', 'editor']) {
    const { view, writes, copy } = fixture(surface);
    if (surface === 'editor') view.editorInputEpoch++;
    copy();
    assert.deepEqual(writes, [['text/plain', 'local', '  保留换行\n🚲 ']]);
    assert.equal(view.message, 'prior');
  }
});

test('stale controls leave both the clipboard and the new page message untouched', () => {
  for (const surface of ['list', 'detail', 'task', 'editor']) {
    const { view, card, writes, copy } = fixture(surface);
    const patches = [{ foreground: false }, { pageAlive: false }, { libraryScope: 'other' }, { attachmentPreviewOpen: true },
      ...[{ source: 'ef' }, { revision: '9' }, { deleted: true }].map(change => ({ cards: [{ ...card, ...change }] }))];
    if (surface === 'list') patches.push({ section: '收藏' }, { queryPhase: 'loading' }, { detailId: card.id });
    else patches.push({ selected: 'other' });
    if (surface === 'editor') patches.push({ editorViewOwner: 'another' }, { editorViewRevoked: true });
    if (surface === 'task' || surface === 'detail') patches.push({ editorInputEpoch: 5 }, { detailId: 'other' });
    for (const patch of patches) {
      const key = Object.keys(patch)[0], before = view[key];
      Object.assign(view, patch);
      copy();
      assert.deepEqual(writes, [], surface + ' ' + key);
      assert.equal(view.message, 'prior');
      view[key] = before;
    }
  }
});

test('a failed local write reports immediately without a later callback replacing the next message', async () => {
  for (const surface of ['list', 'detail', 'task', 'editor']) {
    const { view, pasteboard, copy, writes } = fixture(surface);
    pasteboard.fail = true;
    copy();
    assert.equal(view.message, ['task', 'editor'].includes(surface) ? '复制失败' : '卡片文字未能复制，请重试。');
    view.message = 'next';
    await Promise.resolve();
    assert.equal(view.message, 'next');
    assert.equal(writes.length, 1);
  }
});
