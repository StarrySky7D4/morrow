'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member, source } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const methods = [
  'foregroundSurfaceAvailable', 'workbenchShortcutAvailable', 'contextMenuAvailable', 'showKeyboardMenu',
  'keyboardMenuDismissed', 'menuItem', 'canUseSurfaceAction', 'setDailyCompletion', 'dailyTaskMenu',
  'surfaceMenu', 'cardMenu', 'captureIdea', 'beginMaterial', 'finishMaterial', 'backSettings', 'materialTitle',
  'escapeSettingsFromShortcut'
];
const dailyTasks = JSON.parse(source.match(/^const dailyTasks: string\[\] = (.*);$/m)[1].replaceAll("'", '"'));
const KeyCode = { KEYCODE_MENU: 2067, KEYCODE_F10: 2099 };
const KeyType = { Down: 1, Up: 2 };
const code = ts.transpileModule('export class ActualContextMenus {\n' + methods.map(name => member(name)).join('\n') + '\n}', {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual((code.diagnostics || []).filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
const context = { exports: {}, dailyTasks, KeyCode, KeyType, MaterialChoice: class MaterialChoice {} };
vm.runInNewContext(code.outputText, context);

function page(patch = {}) {
  const actions = [];
  const view = Object.assign(new context.exports.ActualContextMenus(), {
    pageAlive: true, ready: true, foreground: true, busy: false, pending: '', settingsOpen: false, settingsPage: '设置',
    editorOpen: false, detailId: '', draftsOpen: false, attachmentPreviewOpen: false, textureLinkOpen: false,
    keyboardMenuAnchor: '', businessWorking: false, section: '概览', search: '', capture: '', daily: [],
    cards: [], materials: [], musicView: { lyricsOpen: false, canWrite: true, library: { show_lyrics: false } },
    t: name => name, label: name => name, businessPending: () => false,
    getUIContext: () => ({ getFocusController: () => ({ clearFocus: () => actions.push(['clear-focus']) }) }),
    navigate(name) { this.section = name; actions.push(['navigate', name]); },
    newCard() { this.editorOpen = true; actions.push(['new']); return true; },
    editorInputChanged(field, text) { actions.push(['input', field, text]); },
    openSettings(name) { this.settingsPage = name; this.settingsOpen = true; actions.push(['settings', name]); },
    persistAppearance() { actions.push(['persist']); },
    musicAction(action, track, value) { actions.push([action, track, value]); },
    canChangeCard: () => true, canNudge: () => true,
    openDetail(card) { actions.push(['view', card.id]); },
    select(card) { actions.push(['edit', card.id]); },
    restoreDeleted(card) { actions.push(['restore', card.id]); }
  }, patch);
  return { view, actions };
}

function item(menu, label) {
  const found = menu.find(entry => entry.value === label);
  assert.ok(found, label);
  return found;
}

test('surface menus route to existing actions and recheck the active section and overlay on selection', () => {
  const { view, actions } = page({ search: 'sample' });
  const navigation = view.surfaceMenu('navigation');
  const hero = view.surfaceMenu('hero');
  assert.equal(view.surfaceMenu('search')[0].enabled, true);
  item(view.surfaceMenu('search'), '清空搜索').action();
  assert.equal(view.search, '');
  assert.equal(item(view.surfaceMenu('search'), '清空搜索').enabled, false);
  item(navigation, '实验').action();
  assert.equal(view.section, '实验');
  const section = view.surfaceMenu('summary');
  view.section = '收藏';
  item(section, '新建灵感').action();
  view.draftsOpen = true;
  item(hero, '新建灵感').action();
  assert.deepEqual(actions, [['navigate', '实验']]);
  view.draftsOpen = false;
  item(view.surfaceMenu('empty'), '新建灵感').action();
  assert.deepEqual(actions.at(-1), ['new']);
});

test('keyboard context keys are consumed only on a usable surface and a key-down', () => {
  const { view } = page();
  function key(keyCode, modifiers = [], type = KeyType.Down) {
    return { keyCode, type, getModifierKeyState: keys => keys.every(name => modifiers.includes(name)) };
  }
  for (const event of [key(KeyCode.KEYCODE_F10), key(KeyCode.KEYCODE_F10, ['Ctrl', 'Shift']),
    key(KeyCode.KEYCODE_MENU, [], KeyType.Up)]) {
    assert.equal(view.showKeyboardMenu(event, 'search'), false);
  }
  assert.equal(view.keyboardMenuAnchor, '');
  assert.equal(view.showKeyboardMenu(key(KeyCode.KEYCODE_F10, ['Shift']), 'search'), true);
  assert.equal(view.keyboardMenuAnchor, 'search');
  view.keyboardMenuDismissed('hero');
  assert.equal(view.keyboardMenuAnchor, 'search');
  view.keyboardMenuDismissed('search');
  assert.equal(view.showKeyboardMenu(key(KeyCode.KEYCODE_MENU), 'hero'), true);
  assert.equal(view.keyboardMenuAnchor, 'hero');
  view.keyboardMenuDismissed('hero');
  view.settingsOpen = true;
  assert.equal(view.showKeyboardMenu(key(KeyCode.KEYCODE_MENU), 'hero'), false);
  assert.equal(view.keyboardMenuAnchor, '');
  assert.equal(view.showKeyboardMenu(key(KeyCode.KEYCODE_MENU), 'daily', true), true);
  assert.equal(view.keyboardMenuAnchor, 'daily');
});

test('direct material settings return to the invoking surface and clone the retained choice', () => {
  const choice = { id: 'hero', radius: 22 };
  const { view, actions } = page({ materials: [choice] });
  item(view.surfaceMenu('hero'), '组件与卡片 · 独立设置').action();
  assert.deepEqual(actions, [['settings', '材质 / 首页引导']]);
  view.materialDraft.radius = 18;
  assert.equal(choice.radius, 22);
  view.backSettings();
  assert.equal(view.settingsOpen, false);
  view.settingsOpen = true;
  view.settingsPage = '设置';
  item(view.surfaceMenu('daily', true), '组件与卡片 · 独立设置').action();
  view.escapeSettingsFromShortcut();
  assert.equal(view.settingsPage, '设置');
  view.beginMaterial('hero');
  view.backSettings();
  assert.equal(view.settingsPage, '组件与卡片');
});

test('daily menus update one item or the current group and retain other completion keys', () => {
  const { view, actions } = page({ settingsOpen: true, daily: ['saved-extra'] });
  item(view.surfaceMenu('daily', true), '确认已完成').action();
  assert.deepEqual(Array.from(view.daily), ['saved-extra', ...dailyTasks]);
  item(view.dailyTaskMenu(dailyTasks[0], true), '确认未完成').action();
  assert.deepEqual(Array.from(view.daily), ['saved-extra', ...dailyTasks.slice(1)]);
  const markAll = item(view.surfaceMenu('daily', true), '确认未完成');
  view.settingsPage = '字体设置';
  markAll.action();
  assert.deepEqual(Array.from(view.daily), ['saved-extra', ...dailyTasks.slice(1)]);
  assert.deepEqual(actions, [['persist'], ['persist']]);
});

test('quick capture rejects whitespace and the footer delegates to the existing lyrics setting', () => {
  const { view, actions } = page({ capture: '  ' });
  view.captureIdea();
  assert.equal(item(view.surfaceMenu('quick'), '新建灵感').enabled, false);
  item(view.surfaceMenu('footer'), '底部显示歌词').action();
  const toggle = item(view.surfaceMenu('footer'), '底部显示歌词');
  view.musicView.canWrite = false;
  toggle.action();
  view.capture = 'draft input';
  item(view.surfaceMenu('quick'), '新建灵感').action();
  assert.equal(view.capture, '');
  assert.deepEqual(actions, [['lyrics_toggle', '', 1], ['new'], ['input', 'title', 'draft input']]);
});

test('a card menu keeps revision and delete-state checks when the commands are reused', () => {
  const card = { id: 'card', title: 'Example', source: 'old', category: '灵感', deleted: false };
  const { view, actions } = page({ cards: [card] });
  const menu = view.cardMenu(card);
  item(menu, '查看详情').action();
  item(menu, '编辑').action();
  view.cards = [{ ...card, source: 'new' }];
  item(menu, '编辑').action();
  item(menu, '组件与卡片 · 独立设置').action();
  assert.deepEqual(actions, [['view', 'card'], ['edit', 'card']]);
  const trash = { ...card, source: 'deleted', deleted: true };
  view.cards = [trash];
  const trashMenu = view.cardMenu(trash);
  assert.ok(!trashMenu.some(entry => entry.value === '编辑'));
  item(trashMenu, '撤销删除（8秒内）').action();
  assert.deepEqual(actions.at(-1), ['restore', 'card']);
});
