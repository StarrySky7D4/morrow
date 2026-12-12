'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member, source, TestNavPathStack } = require('./index-appearance-test-harness.cjs');
const { MaterialChoice, TipTexts, canFollow, blockedMaterialSources, normalizeMaterials, resolveMaterial, materialModes, materialPreset, summaryMaterialId, summaryMaterialIds,
  defaultDailyTipIds: dailyTasks, tipCompletion, tipComponentIds, workspaceTipItems } = require('./appearance-preferences-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const methods = [
  'contextMenuKey', 'canChangeDaily', 'animateDaily', 'appearancePaneActive',
  'undoOpen',
  'topStudioDialog', 'foregroundSurfaceAvailable', 'settingsSurfaceVisible', 'workbenchShortcutAvailable', 'contextMenuAvailable', 'showKeyboardMenu',
  'keyboardMenuDismissed', 'workbenchMenuOpen', 'menuItem', 'actionItem', 'canUseSurfaceAction', 'setDailyCompletion', 'dailyTaskMenu',
  'surfaceMenu', 'cardMenu', 'cardFavoriteLabel', 'workspaceQueryPending', 'workspaceSearchChanged', 'clearWorkspaceSearch', 'canCaptureIdea',
  'canConfigureMaterial', 'beginMaterial', 'popSettings', 'backSettings', 'materialTitle', 'pluginMaterialTitles',
  'escapeForegroundFromShortcut', 'onBackPress', 'themeOverridesMaterials', 'material', 'materialIds', 'materialSource', 'materialSourceOptions', 'previewMaterials',
  'previewMaterial', 'applyMaterial', 'changeMaterial', 'setMaterialValue', 'editingOwnMaterial', 'statLabel', 'statCount', 'loadTipDraft', 'dailyTipIds'
];
const KeyCode = { KEYCODE_MENU: 2067, KEYCODE_F10: 2099 };
const KeyType = { Down: 1, Up: 2 };
const deletionModel = require('node:fs').readFileSync(require('node:path').resolve(__dirname, '../entry/src/main/ets/model/CardDeletion.ets'), 'utf8');
const code = ts.transpileModule(deletionModel + '\nexport class ActualContextMenus {\n' + methods.map(name => member(name)).join('\n') + '\n}', {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual((code.diagnostics || []).filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
const context = { exports: {}, defaultDailyTipIds: dailyTasks, KeyCode, KeyType, MaterialChoice, canFollow, blockedMaterialSources, normalizeMaterials,
  resolveMaterial, materialModes, materialPreset, summaryMaterialId, summaryMaterialIds, tipCompletion, tipComponentIds, workspaceTipItems };
vm.runInNewContext(code.outputText, context);

function page(patch = {}) {
  const actions = [];
  const view = Object.assign(new context.exports.ActualContextMenus(), {
    pageAlive: true, ready: true, builtinWritable: true, foreground: true, busy: false, pending: '', settingsOpen: false, settingsPage: '设置',
    editorOpen: false, detailId: '', draftsOpen: false, attachmentPreviewOpen: false, textureLinkOpen: false,
    keyboardMenuAnchor: '', businessWorking: false, section: '概览', search: '', capture: '', daily: [], showAppearance: true,
    settingsRoutes: new TestNavPathStack(), settingsOpeners: [],
    queryPhase: 'ready', queryRefreshing: false, workspaceCards: { indexOf: () => 0 },
    cards: [], materials: [], mode: '磨砂', glassOpacity: 76, locale: 'zh', tipTexts: new TipTexts(), tipRevision: 0, tipEpoch: 0,
    musicView: { lyricsOpen: false, canWrite: true, library: { show_lyrics: false } },
    t: name => name, label: name => name, businessPending: () => false,
    getUIContext: () => ({ getFocusController: () => ({ clearFocus: () => actions.push(['clear-focus']) }) }),
    navigate(name) { this.section = name; actions.push(['navigate', name]); },
    newCard() { this.editorOpen = true; actions.push(['new']); return true; },
    captureIdea() { actions.push(['capture', this.capture]); },
    openSettings(name, opener) {
      if (!this.settingsOpen) { this.settingsRoutes.clear(); }
      this.settingsRoutes.pushPath({ name });
      this.settingsPage = name;
      this.settingsOpen = true;
      actions.push(['settings', name]);
      if (opener) { actions.push(['settings-opener', opener]); }
    },
    persistAppearance() { actions.push(['persist']); },
    animateGlass(update) { update(); },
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
  const section = view.surfaceMenu(summaryMaterialId('实验'));
  view.section = '收藏';
  item(section, '新建灵感').action();
  item(section, '组件与卡片 · 独立设置').action();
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
  view.openSettings('设置');
  item(view.surfaceMenu('daily', true), '组件与卡片 · 独立设置').action();
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsPage, '设置');
  view.openSettings('组件与卡片');
  view.beginMaterial('hero');
  view.backSettings();
  assert.equal(view.settingsPage, '组件与卡片');
});

test('new component drafts seed the active glass preset and saved drafts keep their exact values', () => {
  for (const [mode, blur, opacity] of [['磨砂', 22, 63], ['超透', 1, 10], ['液体玻璃', 6, 18]]) {
    const saved = Object.assign(new MaterialChoice(), { id: 'search', mode: '液体玻璃', blur: 4, opacity: 48 });
    const { view } = page({ mode, glassOpacity: 63, materials: [saved] });
    view.beginMaterial('hero');
    assert.equal(view.materialDraft.mode, '跟随主题');
    assert.equal(view.materialDraft.enabled, false);
    assert.deepEqual([view.materialDraft.blur, view.materialDraft.opacity], [blur, opacity]);
    view.beginMaterial('search');
    assert.notEqual(view.materialDraft, saved);
    assert.deepEqual([view.materialDraft.mode, view.materialDraft.blur, view.materialDraft.opacity], ['液体玻璃', 4, 48]);
  }
});

test('mode chips apply Flutter presets only to an independently editable draft', () => {
  const { view, actions } = page({ glassOpacity: 58 });
  view.beginMaterial('hero');
  view.changeMaterial('mode', '超透');
  assert.equal(view.materialDraft.mode, '跟随主题');
  view.changeMaterial('enabled', 'true');
  Object.assign(view.materialDraft, { color: '#328477', radius: 14, inheritRadius: false, depth: .6 });
  for (const [mode, blur, opacity] of [['超透', 1, 10], ['液体玻璃', 6, 18], ['磨砂', 22, 58], ['跟随主题', 22, 58]]) {
    view.changeMaterial('mode', mode);
    const draft = view.materialDraft;
    assert.deepEqual([draft.mode, draft.blur, draft.opacity], [mode, blur, opacity]);
    assert.deepEqual([draft.color, draft.radius, draft.inheritRadius, draft.depth], ['#328477', 14, false, .6]);
  }
  view.changeMaterial('follow', 'search');
  view.changeMaterial('mode', '液体玻璃');
  view.setMaterialValue('opacity', 13);
  assert.equal(view.materialDraft.mode, '跟随主题');
  view.changeMaterial('follow', '');
  assert.deepEqual([view.materialDraft.blur, view.materialDraft.opacity], [22, 58]);
  assert.deepEqual(view.materials, []);
  assert.deepEqual(actions, [['settings', '材质 / 首页引导']]);
});

test('theme takeover hides unavailable material actions but keeps editable tips and card actions', () => {
  const card = { id: 'one', category: '灵感', source: 'abcd', title: 'Example' };
  const { view, actions } = page({ cards: [card] });
  const label = '组件与卡片 · 独立设置';
  const oldSurface = item(view.surfaceMenu('hero'), label);
  const oldCard = item(view.cardMenu(card), label);
  view.themeView = { presentation: { entry: { overrideMaterials: true } } };
  oldSurface.action();
  oldCard.action();
  assert.deepEqual(actions, []);
  for (const target of ['hero', 'quick', 'search', 'appearance', 'music', 'empty', 'navigation', summaryMaterialId('实验')]) {
    assert.ok(!view.surfaceMenu(target).some(entry => entry.value === label), target);
  }
  assert.ok(!view.cardMenu(card).some(entry => entry.value === label));
  assert.equal(item(view.cardMenu(card), '编辑').enabled, true);
  for (const target of ['daily', 'footer', 'corner-tips']) assert.equal(item(view.surfaceMenu(target), label).enabled, true);
});

test('a theme takeover leaves stored materials intact and still allows tip text to be saved', () => {
  const { view, actions } = page();
  view.beginMaterial('hero');
  view.changeMaterial('enabled', 'true');
  view.themeView = { presentation: { entry: { overrideMaterials: true } } };
  view.applyMaterial();
  assert.deepEqual(view.materials, []);
  assert.deepEqual(actions, [['settings', '材质 / 首页引导']]);
  view.beginMaterial('search');
  assert.equal(view.materialDraft.id, 'hero');
  view.beginMaterial('daily');
  view.tipChanged = true;
  view.materialDraft.opacity = 1;
  const saved = [];
  view.saveTipSettings = materials => saved.push(materials);
  view.applyMaterial();
  assert.deepEqual(saved, [[]]);
});

test('plugin and IO settings have individual addressable materials, including Windows overrides', () => {
  const { view } = page();
  const ids = view.materialIds();
  const expected = ['plugin-settings', 'plugin-library', 'protection-backup', 'io:permissions', 'io:ServiceManager',
    'io:ServiceRunManager', 'io:FileTaskManager', 'io:DirectoryTaskManager', 'io:FsWatchManager', 'io:HttpTaskManager',
    'io:CredentialManager', 'io:EndpointManager'];
  for (const id of expected) {
    assert.ok(ids.includes(id));
    assert.notEqual(view.materialTitle(id), id);
  }
  view.beginMaterial('io:ServiceManager');
  view.changeMaterial('enabled', 'true');
  view.materialDraft.inheritRadius = false;
  view.materialDraft.radius = 13;
  view.applyMaterial();
  assert.equal(view.materials.length, 1);
  assert.equal(view.materials[0].id, 'io:ServiceManager');
  assert.equal(view.materials[0].radius, 13);
  assert.equal(view.material('io:permissions'), undefined);
  assert.equal(view.materialIds().filter(id => id === 'io:ServiceManager').length, 1);
});

test('section menu edits its own material and starts with the inherited legacy preview', () => {
  const legacy = Object.assign(new MaterialChoice(), { id: 'summary', enabled: true, radius: 13 });
  const { view, actions } = page({ section: '灵感', materials: [legacy] });
  const inbox = summaryMaterialId('灵感');
  const projects = summaryMaterialId('进行中');
  item(view.surfaceMenu(inbox), '组件与卡片 · 独立设置').action();
  assert.equal(view.settingsPage, '材质 / 灵感收件箱 · 概览');
  assert.equal(view.materialDraft.id, inbox);
  assert.equal(view.materialDraft.follow, legacy.id);
  assert.equal(view.previewMaterial().radius, 13);
  assert.deepEqual(view.materials, [legacy]);
  assert.ok(summaryMaterialIds.every(id => view.materialIds().includes(id)));

  view.materialDraft.follow = '';
  view.materialDraft.enabled = true;
  view.materialDraft.radius = 0;
  view.applyMaterial();
  assert.equal(view.settingsOpen, false);
  assert.equal(view.material(inbox).radius, 0);
  assert.equal(view.material(projects).radius, 13);
  assert.deepEqual(actions, [['settings', '材质 / 灵感收件箱 · 概览'], ['persist']]);
});

test('legacy material editor rejects a follow back through an inherited section', () => {
  const materials = [Object.assign(new MaterialChoice(), { id: 'summary', enabled: true })];
  const { view, actions } = page({ materials });
  view.beginMaterial('summary');
  const projects = summaryMaterialId('进行中');
  const candidate = view.materialSourceOptions('summary').find(option => option.optionKey === projects);
  assert.equal(candidate.disabled, true);
  assert.match(candidate.value, /会形成循环/);
  view.changeMaterial('follow', projects);
  assert.equal(view.materialDraft.follow, '');
  view.materialDraft.follow = projects;
  view.applyMaterial();
  assert.equal(view.settingsOpen, true);
  assert.equal(view.materials, materials);
  assert.match(view.message, /循环跟随/);
  assert.deepEqual(actions, [['settings', '材质 / 分区摘要']]);
});

test('a previously selected shared summary source stays editable without a saved definition', () => {
  const { view } = page();
  assert.equal(view.materialIds().includes('summary'), false);
  view.materials = [Object.assign(new MaterialChoice(), { id: 'hero', follow: 'summary' })];
  assert.equal(view.materialIds().includes('summary'), true);
  view.beginMaterial('hero');
  const candidate = view.materialSourceOptions('hero').find(option => option.optionKey === 'summary');
  assert.equal(candidate.disabled, false);
});

test('favorites summary counts records and attachments while excluding deleted cards', () => {
  const { view } = page({ section: '收藏', cards: [
    { favorite: true, deleted: false, assets: ['image', 'file'] },
    { favorite: true, deleted: false, assets: ['audio'] },
    { favorite: true, deleted: true, assets: ['deleted image'] },
    { favorite: false, deleted: false, assets: ['other file'] }
  ] });
  assert.equal(view.statLabel(false), '收藏记录');
  assert.equal(view.statCount(false), 2);
  assert.equal(view.statLabel(true), '收藏附件');
  assert.equal(view.statCount(true), 3);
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

test('a daily tap and open menus recheck ownership and writability before persisting', () => {
  for (const patch of [{builtinWritable:false}, {pending:'unknown'}, {busy:true}, {businessWorking:true},
    {businessPending:()=>true}, {foreground:false}, {settingsTransitionBusy:true}, {showAppearance:false},
    {codexFace:true}, {settingsOpen:true}, {editorOpen:true}, {draftsOpen:true}, {pageAlive:false}]) {
    const {view, actions} = page();
    const one = view.dailyTaskMenu(dailyTasks[0], false)[0];
    const group = item(view.surfaceMenu('daily'), '确认已完成');
    assert.equal(one.enabled && group.enabled, true);
    Object.assign(view, patch);
    assert.equal(view.dailyTaskMenu(dailyTasks[0], false)[0].enabled, false);
    assert.equal(item(view.surfaceMenu('daily'), '确认已完成').enabled, false);
    one.action();
    group.action();
    view.setDailyCompletion([dailyTasks[0]], true, false);
    assert.deepEqual(Array.from(view.daily), []);
    assert.deepEqual(actions, []);
  }
});

test('daily actions use stable IDs, ignore removed items and avoid duplicate saves', () => {
  const {view, actions} = page({settingsOpen:true, settingsPaneVisible:true, showAppearance:false});
  const rows = [{id:'daily:a',text:'one'}, {id:'daily:b',text:'one'}];
  view.tipTexts.daily = rows;
  const first = view.dailyTaskMenu('daily:a',true)[0];
  const second = view.dailyTaskMenu('daily:b',true)[0];
  view.tipTexts.daily = [{...rows[1], text:'renamed'}];
  first.action();
  view.setDailyCompletion(['daily:a'],true,true);
  second.action();
  second.action();
  assert.deepEqual(Array.from(view.daily), ['daily:b']);
  assert.deepEqual(actions, [['persist']]);
  view.setDailyCompletion(['daily:b'],false,true);
  assert.deepEqual(Array.from(view.daily), []);
  assert.deepEqual(actions, [['persist'], ['persist']]);
  assert.equal(view.animateDaily(true),true);
  assert.equal(view.animateDaily(false),false);
  view.textureMotionReduced = true;
  assert.equal(view.animateDaily(true),false);
});

test('escape closes the keyboard task menu without dismissing its owning dialog', () => {
  for (const anchor of ['daily', 'daily:abc', 'saved-task:abc']) {
    const {view} = page({keyboardMenuAnchor:anchor, detailId: 'card'});
    view.escapeForegroundFromShortcut();
    assert.equal(view.keyboardMenuAnchor,'');
    assert.equal(view.detailId,'card');
  }
});

test('quick capture menu, catalog and source picker edit one Flutter component including existing imports', () => {
  for (const id of ['quick', 'quick-capture']) {
    const materials = normalizeMaterials([Object.assign(new MaterialChoice(), { id, enabled: true, opacity: 41 }),
      Object.assign(new MaterialChoice(), { id: 'hero', follow: id })]);
    const { view } = page({ materials });
    const quick = 'quick-capture';
    assert.deepEqual(Array.from(view.materialIds()).filter(x => x.startsWith('quick')), [quick]);
    item(view.surfaceMenu('quick'), '组件与卡片 · 独立设置').action();
    assert.equal(view.materialDraft.id, quick);
    assert.equal(view.settingsPage, '材质 / 快捷记录');
    assert.equal(view.previewMaterial().opacity, 41);
    assert.equal(view.materialSourceOptions(quick).find(x => x.optionKey === 'hero').disabled, true);
    view.changeMaterial('follow', 'hero');
    assert.equal(view.materialDraft.follow, '');
    view.setMaterialValue('opacity', 29);
    view.applyMaterial();
    assert.equal(view.material('hero').opacity, 29);
    assert.equal(view.material(quick).opacity, 29);
    assert.equal(view.materials.length, 2);
    view.beginMaterial('hero');
    const options = Array.from(view.materialSourceOptions('hero')).filter(x => x.optionKey.startsWith('quick'));
    assert.equal(options.length, 1);
    assert.equal(options[0].optionKey, quick);
    assert.equal(options[0].value, '快捷记录');
  }
});

test('quick capture menu delegates only with input and the footer uses the existing lyrics setting', () => {
  const { view, actions } = page({ capture: '  ' });
  assert.equal(item(view.surfaceMenu('quick'), '新建灵感').enabled, false);
  item(view.surfaceMenu('footer'), '底部显示歌词').action();
  const toggle = item(view.surfaceMenu('footer'), '底部显示歌词');
  view.musicView.canWrite = false;
  toggle.action();
  view.capture = 'draft input';
  item(view.surfaceMenu('quick'), '新建灵感').action();
  assert.deepEqual(actions, [['lyrics_toggle', '', 1], ['capture', 'draft input']]);
});

test('the localized bookmark action names the card, preserving literal title text and fallback titles', () => {
  const card = { id: 'one', title: '  Idea $& $$ {title}  ', category: '灵感', source: 'abcd', favorite: false };
  const { view } = page({ cards: [card] });
  assert.ok(item(view.cardMenu(card), '收藏 Idea $& $$ {title}').enabled);
  card.favorite = true;
  view.t = key => ({'取消收藏 {title}': 'Unfavorite {title}', '还没起名字的想法': 'Untitled'})[key] ?? key;
  assert.ok(item(view.cardMenu(card), 'Unfavorite Idea $& $$ {title}').enabled);
  card.title = '  ';
  assert.ok(item(view.cardMenu(card), 'Unfavorite Untitled').enabled);
});

test('workbench commands follow Flutter icon and label order with local actions last', () => {
  const card = { id: 'card', category: '灵感', title: 'W'.repeat(60), source: 'source', revision: 7, deleted: false };
  const { view } = page({ cards: [card] });
  const commands = list => Array.from(list, entry => [entry.value, entry.glyph]);
  assert.deepEqual(commands(view.cardMenu(card)), [
    ['查看', 0xe45c], ['前移卡片', 0xe0a0], ['后移卡片', 0xe097], ['编辑', 0xf00d], ['复制', 0xef7f],
    ['转为项目', 0xe20a], ['删除', 0xe1bb], ['收藏 ' + card.title, 0xeee0], ['组件与卡片 · 独立设置', 0xe683],
    ['引用到 Codex', 0xe380], ['复制卡片 ID', 0xe640]
  ]);
  assert.deepEqual(commands(view.surfaceMenu('navigation')).slice(0, 6),
    ['概览', '灵感', '进行中', '实验', '收藏', '回收站'].map(name => [name, 0xf090]));
  assert.deepEqual(commands(view.surfaceMenu('hero')), [['新建灵感', 0xe047], ['组件与卡片 · 独立设置', 0xe683]]);
  assert.deepEqual(commands(view.surfaceMenu('daily')).slice(0, 2), [['确认已完成', 0xe1f7], ['确认未完成', 0xe531]]);
  assert.equal(view.surfaceMenu('quick')[0].glyph, 0xf22e);
  assert.equal(view.surfaceMenu('search')[0].glyph, 0xe568);
  card.category = '项目';
  card.favorite = true;
  assert.ok(!view.cardMenu(card).some(entry => entry.value === '转为项目'));
  assert.equal(item(view.cardMenu(card), '取消收藏 ' + card.title).glyph, 0xeee4);
});

test('read-only menus keep inspection and copying, without re-enabling old callbacks', () => {
  const card = { id: 'card', title: 'Example', source: 'old', category: '灵感', deleted: false };
  const { view, actions } = page({ cards: [card], builtinWritable: false, capture: 'text' });
  const menu = view.cardMenu(card);
  assert.deepEqual(Array.from(menu.filter(entry => entry.enabled), entry => entry.value), ['查看', '复制', '复制卡片 ID']);
  for (const id of ['hero', 'quick', 'daily', 'footer']) {
    assert.ok(view.surfaceMenu(id).every(entry => !entry.enabled), id);
  }
  view.builtinWritable = true;
  item(menu, '编辑').action();
  assert.deepEqual(actions, []);
});

test('stale library, section, revision, deletion and lyrics choices cannot perform actions', () => {
  const card = { id: 'card', title: 'Example', revision: 1, source: 'old', category: '灵感', deleted: false };
  const { view, actions } = page({ cards: [card], libraryScope: 'original' });
  const open = item(view.cardMenu(card), '查看');
  const create = item(view.surfaceMenu('hero'), '新建灵感');
  view.libraryScope = 'other';
  open.action();
  create.action();
  view.libraryScope = 'original';
  view.section = '收藏';
  open.action();
  create.action();
  view.section = '概览';
  view.cards = [{ ...card, revision: 2 }];
  open.action();
  view.cards = [{ ...card, deleted: true }];
  open.action();
  const toggle = item(view.surfaceMenu('footer'), '底部显示歌词');
  assert.equal(toggle.glyph, 0xf06f9);
  view.musicView.library.show_lyrics = true;
  toggle.action();
  assert.equal(view.surfaceMenu('footer')[0].glyph, 0xe156);
  assert.deepEqual(actions, []);
});

test('a card menu keeps revision and delete-state checks when the commands are reused', () => {
  const card = { id: 'card', title: 'Example', source: 'old', category: '灵感', deleted: false };
  const { view, actions } = page({ cards: [card] });
  const menu = view.cardMenu(card);
  item(menu, '查看').action();
  item(menu, '编辑').action();
  view.cards = [{ ...card, source: 'new' }];
  item(menu, '编辑').action();
  item(menu, '组件与卡片 · 独立设置').action();
  assert.deepEqual(actions, [['view', 'card'], ['edit', 'card']]);
  const trash = { ...card, source: 'deleted', deleted: true, deleted_at: String(Date.now()) };
  view.undoTimes = [trash.deleted_at];
  view.cards = [trash];
  const trashMenu = view.cardMenu(trash);
  assert.ok(!trashMenu.some(entry => entry.value === '编辑'));
  item(trashMenu, '撤销删除（8秒内）').action();
  assert.deepEqual(actions.at(-1), ['restore', 'card']);
  view.undoTimes = [];
  item(trashMenu, '撤销删除（8秒内）').action();
  assert.equal(actions.filter(action => action[0] === 'restore').length, 1);
  assert.ok(!view.cardMenu(trash).some(entry => entry.value === '撤销删除（8秒内）'));
  assert.equal(item(view.cardMenu(trash), '查看').enabled, true);
});

test('card material settings keep the invoking card menu as the focus target', () => {
  const card = { id: 'card', title: 'Example', source: 'old', category: '灵感', deleted: false };
  const { view, actions } = page({ cards: [card] });
  item(view.cardMenu(card), '组件与卡片 · 独立设置').action();
  assert.deepEqual(actions, [['settings', '材质 / Example'], ['settings-opener', 'card-menu:card']]);
});

test('a pending or changed result disables the menu of an old workbench card', () => {
  const card = { id: 'card', title: 'Example', source: 'old', category: '灵感', deleted: false };
  const { view, actions } = page({ cards: [card] });
  const open = item(view.cardMenu(card), '查看');
  view.queryPhase = 'loading';
  open.action();
  view.queryPhase = 'ready';
  view.workspaceCards.indexOf = () => -1;
  open.action();
  assert.deepEqual(actions, []);
});
