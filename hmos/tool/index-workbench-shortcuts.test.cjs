'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member, source, TestNavPathStack } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const methods = ['topStudioDialog', 'foregroundSurfaceAvailable', 'settingsSurfaceVisible', 'workbenchShortcutAvailable',
  'openSettings', 'popSettings', 'settingsPaneChanged', 'settingsDestinationShown', 'focusWorkbenchSearch', 'newCardFromShortcut',
  'trackWorkbenchFocus', 'rememberWorkbenchFocus', 'rememberPaneFocus', 'restorePaneFocus', 'paneRoute',
  'canFlipToCodex', 'flipToCodex', 'closeCodex', 'codexVisible', 'appearancePaneActive',
  'pluginPageActive', 'openPluginIo', 'canOpenPluginCodex', 'openPluginCodex', 'returnToCodexRail', 'settingsTitle',
  'workspaceInputAutoKeyboard', 'workspaceUsesHardwareKeyboard',
  'focusFreshEditorTitle', 'escapeForegroundFromShortcut', 'onBackPress', 'closeTextureLink', 'studioDialogsAnimate',
  'beginStudioExit', 'finishStudioExit', 'requestMusicLyricsClose', 'requestMusicLyricsSearchClose', 'closeDrafts', 'closeImportDecisions',
  'draftHistorySplit', 'studioDialogWidth', 'clearDraftHistorySelection', 'selectFieldMenuChanged', 'canPickLanguage', 'canPickMaterialSource',
  'canPickSystemFont', 'fontRouteOwned', 'backSettings',
  'keyboardMenuDismissed', 'workbenchMenuOpen', 'openWorkbenchMenu', 'workbenchMenuOptions', 'cardContextMenuOptions',
  'initialWorkbenchMenuItem', 'contextMenuAvailable', 'surfaceContextMenuOptions',
  'editorRecoveryAvailable', 'editorRecoveryMenu', 'menuItem', 'openDrafts', 'draftActionsAvailable',
  'openSaveRecovery', 'openHandoffRecovery', 'canOpenImportDecisions', 'openImportDecisions', 'draftRecoveryBackLabel'];
const layoutFrame = source.match(/^class AfterLayoutFrame extends FrameCallback \{\r?\n[\s\S]*?^\}/m)?.[0];
assert.ok(layoutFrame, 'current Index frame callback');
const code = ts.transpileModule(layoutFrame + '\nexport class ActualShortcuts {\n' + methods.map(name => member(name)).join('\n') + '\n}', {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual((code.diagnostics || []).filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
const context = { exports: {}, BlurStyle: { NONE: 0 }, FrameCallback: class {} };
vm.runInNewContext(code.outputText, context);

function page(patch = {}) {
  const actions = [];
  const frames = [];
  const view = Object.assign(new context.exports.ActualShortcuts(), {
    pageAlive: true, foreground: true, ready: true, settingsOpen: false, settingsPage: '设置', editorOpen: false, detailId: '',
    draftsOpen: false, draftsReturnToWorkbench: false, attachmentPreviewOpen: false, textureLinkOpen: false, musicView: { lyricsOpen: false },
    editorViewOwner: '', editorViewVisible: true, editorTitleFocusOwner: '', keyboardMenuAnchor: '', selectFieldMenu: '',
    textureMotionReduced: true, studioClosing: '', textureRouteEpoch: 0, settingsOpeners: [], settingsShown: '',
    settingsRoutes: new TestNavPathStack(patch.settingsOpen ? [patch.settingsPage || '设置'] : []),
    fontView: { revision: '0' }, legacyFontFamily: '',
    getUIContext: () => ({ postFrameCallback: frame => frames.push(frame), getFocusController: () => ({
      requestFocus: id => actions.push(['focus', id]),
      activate: current => actions.push(['activate-focus', current]),
      clearFocus: () => actions.push(['clear-focus'])
    }) }),
    rememberWorkspace() {}, rememberSettingsScroll() {}, restoreSettingsScroll() {}, restoreWorkspace() {}, refreshWorkspaceCovers() {},
    newCard() {
      actions.push(['new-card']);
      this.editorOpen = true;
      this.editorViewOwner = 'editor-1';
      this.editorTitleFocusOwner = this.editorViewOwner;
      return true;
    },
    ownsEditorView(owner) { return this.editorOpen && owner === this.editorViewOwner; },
    editorTextEnabled() { return true; },
    closeDetail() { actions.push(['close-detail']); this.detailId = ''; },
    closeColorCompass() { actions.push(['close-compass']); this.colorCompass = undefined; },
    closeEditor() { actions.push(['close-editor']); this.editorOpen = false; },
    persistAppearance() { actions.push(['persist', this.codexFace, this.showAppearance]); },
    releaseStudioInput() {},
    t(label) { return label; },
    surface() { return '#ffffff'; },
    loadBusinessIntents() { actions.push(['read-editor-intents']); },
    refreshDraftList() { actions.push(['read-drafts']); },
    refreshSaveRecovery() { actions.push(['read-pending-edits']); },
    refreshHandoffRecovery() { actions.push(['read-handoffs']); },
    refreshImportDecisions() { actions.push(['read-import-decisions']); },
    musicAction(action) {
      actions.push([action]);
      if (action === 'lyrics_search_close') { this.musicView.lyricsSearch = undefined; }
      if (action === 'lyrics_close') { this.musicView.lyricsOpen = false; }
    }
  }, patch);
  return { view, actions, layout: () => frames.splice(0).forEach(frame => frame.onIdle(0)) };
}

test('the shortcuts use the normal search component and new-card entry point', () => {
  const { view, actions } = page();
  view.focusWorkbenchSearch();
  view.newCardFromShortcut();
  view.newCardFromShortcut();
  view.focusFreshEditorTitle('previous-editor');
  view.focusFreshEditorTitle('editor-1');
  view.focusFreshEditorTitle('editor-1');
  assert.deepEqual(actions, [['focus', 'workbench-search'], ['new-card'], ['focus', 'draft-title']]);
});

test('focus returns once to the workbench control recorded before the editor took focus', () => {
  const { view, actions, layout } = page({ libraryScope: 'one', section: '概览' });
  view.trackWorkbenchFocus('workbench-search', true);
  view.rememberWorkbenchFocus();
  view.trackWorkbenchFocus('workbench-search', false);
  view.editorOpen = true;
  view.rememberWorkbenchFocus();
  view.editorOpen = false;
  view.restorePaneFocus();
  view.restorePaneFocus();
  layout();
  assert.deepEqual(actions, [['focus', 'workbench-search']]);
});

test('a closing dialog cannot restore focus into a newly opened dialog or a changed library', () => {
  for (const change of [{ detailId: 'other-card' }, { libraryScope: 'two' }]) {
    const { view, actions, layout } = page({ libraryScope: 'one', section: '概览' });
    view.trackWorkbenchFocus('card-open:original', true);
    view.rememberWorkbenchFocus();
    view.restorePaneFocus();
    Object.assign(view, change);
    layout();
    assert.deepEqual(actions, []);
  }
});

test('closing the color compass returns focus to its launcher on the same settings route', () => {
  const { view, actions, layout } = page({ libraryScope: 'one', settingsOpen: true, settingsPage: '材质 / 首页引导' });
  view.rememberPaneFocus('material-color-compass');
  view.colorCompass = { target: 'material' };
  view.escapeForegroundFromShortcut();
  view.restorePaneFocus();
  layout();
  assert.deepEqual(actions, [['close-compass'], ['focus', 'material-color-compass'], ['activate-focus', true]]);
});

test('fresh title focus yields to the field already focused in that editor', () => {
  const { view, actions } = page({ editorFieldFocus: { owner: 'editor-1', name: 'description' } });
  view.newCardFromShortcut();
  view.focusFreshEditorTitle('editor-1');
  view.editorFieldFocus = null;
  view.focusFreshEditorTitle('editor-1');
  assert.deepEqual(actions, [['new-card']]);
});

test('Ctrl+K and Ctrl+N leave the actual foreground modal or inactive page in control', () => {
  for (const state of [
    { settingsOpen: true }, { editorOpen: true }, { draftsOpen: true }, { detailId: 'a' }, { importDecisionOpen: true },
    { attachmentPreviewOpen: true }, { textureLinkOpen: true }, { musicView: { lyricsOpen: true } }, { musicView: { lyricsSearch: {} } },
    { foreground: false }, { ready: false }, { pageAlive: false }
  ]) {
    const { view, actions } = page(state);
    view.focusWorkbenchSearch();
    view.newCardFromShortcut();
    assert.deepEqual(actions, []);
  }
});

test('Esc exits the settings surface and leaves the transition to hand over focus', () => {
  const { view, actions } = page({ settingsOpen: true, settingsPage: '字体设置' });
  view.escapeForegroundFromShortcut();
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, false);
  assert.deepEqual(actions, []);
});

test('Esc still closes the top overlay first when settings is underneath', () => {
  const { view, actions } = page({ settingsOpen: true, textureLinkOpen: true, musicView: { lyricsOpen: true } });
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.equal(view.textureLinkOpen, false);
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.deepEqual(actions, [['lyrics_close']]);
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, false);
  assert.deepEqual(actions, [['lyrics_close']]);
});

test('only the visible pane owns commands and focus transfers at the rendered midpoint', () => {
  const { view, actions, layout } = page({ libraryScope: 'one', section: '概览', settingsPaneVisible: false });
  view.openSettings('设置', 'settings-expand');
  view.settingsDestinationShown('设置');
  view.settingsTransitionBusy = true;
  assert.equal(view.workbenchShortcutAvailable(), true);
  layout();
  assert.deepEqual(actions, []);
  view.settingsPaneChanged(true);
  assert.equal(view.workbenchShortcutAvailable(), false);
  layout();
  assert.deepEqual(actions, [['focus', 'settings-back']]);
  view.backSettings();
  assert.equal(view.workbenchShortcutAvailable(), false);
  view.settingsPaneChanged(false);
  assert.equal(view.workbenchShortcutAvailable(), true);
  layout();
  assert.deepEqual(actions, [['focus', 'settings-back'], ['focus', 'settings-expand']]);
});

test('a rapid reversal supersedes settings focus before the next frame', () => {
  const { view, actions, layout } = page({ libraryScope: 'one', section: '概览', settingsPaneVisible: false });
  view.openSettings('设置', 'appearance-toggle');
  view.settingsDestinationShown('设置');
  view.settingsTransitionBusy = true;
  view.settingsPaneChanged(true);
  view.backSettings();
  view.settingsPaneChanged(false);
  layout();
  assert.deepEqual(actions, [['focus', 'appearance-toggle']]);
});

test('Esc and Back pop a single settings route and return focus to its original opener', () => {
  const { view, actions, layout } = page({ libraryScope: 'one', section: '概览', settingsPaneVisible: false });
  view.openSettings('设置', 'settings-expand');
  view.settingsPaneChanged(true);
  view.settingsDestinationShown('设置');
  layout();
  view.openSettings('组件与卡片', 'component-settings');
  assert.equal(view.settingsDirectEntry, false);
  view.settingsDestinationShown('组件与卡片');
  layout();
  view.openSettings('材质 / 搜索框', 'component-entry:search');
  view.settingsDestinationShown('材质 / 搜索框');
  layout();
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.equal(view.settingsPage, '组件与卡片');
  view.settingsDestinationShown('材质 / 搜索框');
  view.settingsDestinationShown('组件与卡片');
  layout();
  view.onBackPress();
  assert.equal(view.settingsPage, '设置');
  view.settingsDestinationShown('设置');
  layout();
  assert.deepEqual(actions.slice(-2), [['focus', 'component-entry:search'], ['focus', 'component-settings']]);
  view.onBackPress();
  view.settingsPaneChanged(false);
  layout();
  assert.deepEqual(actions.at(-1), ['focus', 'settings-expand']);
  view.openSettings('字体设置', 'settings-link:字体设置');
  assert.equal(view.settingsDirectEntry, true);
  assert.deepEqual(view.settingsRoutes.getAllPathName(), ['字体设置']);
  view.backSettings();
  assert.equal(view.settingsOpen, false);
});

test('Esc cancels an in-flight lyrics query at the start of the exit and retains the form until the animation finishes', () => {
  const query = { phase: 'loading', title: 'Selected track' };
  const { view, actions } = page({ settingsOpen: true, musicView: { lyricsSearch: query }, textureMotionReduced: false });
  view.escapeForegroundFromShortcut();
  assert.equal(view.studioClosing, 'lyrics-search');
  assert.equal(view.lyricsSearchExitView, query);
  assert.equal(view.musicView.lyricsSearch, undefined);
  assert.deepEqual(actions, [['lyrics_search_close']]);
  assert.equal(view.onBackPress(), true);
  view.finishStudioExit('lyrics');
  assert.equal(view.lyricsSearchExitView, query);
  view.finishStudioExit('lyrics-search');
  assert.equal(view.lyricsSearchExitView, undefined);
  assert.equal(view.settingsOpen, true);
});

test('settings retains its route if the page has left the foreground', () => {
  const { view, actions } = page({ settingsOpen: true, foreground: false });
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.deepEqual(actions, []);
});

test('Back leaves the draft save picker flow in progress and closes the drawer after it returns', () => {
  const { view } = page({ draftsOpen: true, draftActionBusy: true, draftDrawerStatus: 'working' });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.draftsOpen, true);
  assert.equal(view.draftDrawerStatus, 'working');
  view.draftActionBusy = false;
  assert.equal(view.onBackPress(), true);
  assert.equal(view.draftsOpen, false);
  assert.equal(view.draftDrawerStatus, '');
});

test('Back from saved draft review returns to the list before closing the dialog', () => {
  const { view } = page({ draftsOpen: true, draftReview: { generation: '2' }, draftDrawerStatus: 'exported' });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.draftsOpen, true);
  assert.equal(view.editorOpen, false);
  assert.equal(view.draftReview, undefined);
  assert.equal(view.draftDrawerStatus, '');
  assert.equal(view.onBackPress(), true);
  assert.equal(view.draftsOpen, false);
});

test('Back exits import decision recovery before its parent draft surface', () => {
  const { view } = page({ draftsOpen: true, importDecisionOpen: true, importDecisionBusy: true });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.importDecisionOpen, true);
  view.importDecisionBusy = false;
  assert.equal(view.onBackPress(), true);
  assert.equal(view.importDecisionOpen, false);
  assert.equal(view.draftsOpen, true);
});

test('Back navigates narrow retired draft details, history, then the draft list', () => {
  const { view } = page({ draftsOpen: true, draftHistoryOpen: true, viewportWidth: 440,
    draftHistorySelected: { generation: '2' }, draftHistoryRecord: { active: false } });
  assert.equal(view.onBackPress(), true);
  assert.equal(view.draftHistoryOpen, true);
  assert.equal(view.draftHistoryRecord, undefined);
  assert.equal(view.onBackPress(), true);
  assert.equal(view.draftHistoryOpen, false);
  assert.equal(view.draftsOpen, true);
  assert.equal(view.onBackPress(), true);
  assert.equal(view.draftsOpen, false);
});

test('Esc reaches the normal dialog close routes while the workbench is underneath', () => {
  const { view, actions } = page({ detailId: 'existing', editorOpen: true, textureLinkOpen: true });
  view.escapeForegroundFromShortcut();
  assert.equal(view.textureLinkOpen, false);
  assert.equal(view.editorOpen, true);
  view.escapeForegroundFromShortcut();
  assert.equal(view.editorOpen, false);
  assert.equal(view.detailId, 'existing');
  view.escapeForegroundFromShortcut();
  assert.equal(view.detailId, '');
  assert.deepEqual(actions, [['close-editor'], ['close-detail']]);
});

test('only a stable wide workspace with an explicit opt-in opens the keyboard on focus', () => {
  for (const width of [350, 1049, 1050, 1107]) {
    for (const optedIn of [false, true]) {
      const { view } = page({ viewportWidth: width, workspaceSoftKeyboard: optedIn });
      assert.equal(view.workspaceUsesHardwareKeyboard(), width >= 1050 && !optedIn);
      assert.equal(view.workspaceInputAutoKeyboard(), width >= 1050 && optedIn);
      view.settingsOpen = true;
      assert.equal(view.workspaceInputAutoKeyboard(), false);
      view.settingsTransitionBusy = true;
      view.settingsOpen = false;
      assert.equal(view.workspaceInputAutoKeyboard(), false);
      view.settingsTransitionBusy = false;
      assert.equal(view.workspaceInputAutoKeyboard(), width >= 1050 && optedIn);
    }
  }
});

test('Esc leaves the compact Codex page without changing the saved face', () => {
  const { view, actions } = page({ settingsOpen: true, settingsPaneVisible: true, codexFace: true, viewportWidth: 440 });
  assert.equal(view.topStudioDialog(), '');
  assert.equal(view.codexVisible(), true);
  view.focusWorkbenchSearch();
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, false);
  assert.equal(view.codexFace, true);
  assert.equal(view.codexVisible(), false);
  view.settingsPaneChanged(false);
  view.focusWorkbenchSearch();
  assert.deepEqual(actions, [['focus', 'workbench-search']]);
  view.openSettings('设置', 'appearance-toggle');
  assert.equal(view.codexVisible(), false);
  view.settingsPaneChanged(true);
  assert.equal(view.codexVisible(), true);
});

test('Codex flips back to the same appearance pane and returns focus to its launcher', () => {
  for (const full of [false, true]) {
    const { view, actions, layout } = page({ settingsOpen: full, settingsPaneVisible: full, codexWorkspace: {},
      viewportWidth: full ? 350 : 1107, codexFace: false, showAppearance: true });
    view.flipToCodex(!full);
    assert.deepEqual(actions, []);
    view.flipToCodex(full);
    assert.equal(view.codexVisible(), true);
    view.flipToCodex(full);
    view.closeCodex();
    assert.equal(view.settingsOpen, full);
    assert.equal(view.codexVisible(), false);
    view.restorePaneFocus();
    layout();
    assert.deepEqual(actions, [['clear-focus'], ['persist', true, true], ['clear-focus'],
      ['persist', false, true], ['focus', 'workspace-codex']]);
  }
});

test('a hidden or stale appearance launcher cannot change faces or write preferences', () => {
  for (const patch of [{ settingsTransitionBusy: true }, { foreground: false }, { busy: true }, { pending: 'check' },
    { selectFieldMenu: 'appearance-language' }, { detailId: 'open' }, { codexWorkspace: undefined },
    { settingsPage: '插件管理' }, { settingsPaneVisible: false }, { settingsOpen: false }]) {
    const { view, actions } = page({ settingsOpen: true, settingsPaneVisible: true, codexWorkspace: {},
      viewportWidth: 350, codexFace: false, showAppearance: false, ...patch });
    view.flipToCodex(true);
    assert.equal(view.codexFace, false);
    assert.deepEqual(actions, []);
  }
});

test('settings show the Flutter labels without changing stored navigation identities', () => {
  const { view } = page();
  assert.equal(view.settingsTitle('插件管理'), '插件与服务');
  assert.equal(view.settingsTitle('字体设置'), '字体');
  assert.equal(view.settingsTitle('网络与文件访问'), '网络与文件访问');
});

test('the IO page returns to the plugin launcher, then to appearance, with a single chat route', () => {
  const { view, actions, layout } = page({ settingsOpen: true, settingsPaneVisible: true,
    codexWorkspace: {}, codexFace: false, viewportWidth: 350 });
  view.openSettings('插件管理', 'settings-link:插件管理');
  assert.equal(view.openPluginIo(), true);
  assert.equal(view.openPluginIo(), false);
  view.openPluginCodex();
  assert.deepEqual(view.settingsRoutes.getAllPathName(), ['设置', '插件管理', '网络与文件访问']);
  assert.deepEqual(actions, []);
  view.backSettings();
  assert.equal(view.settingsFocus, 'settings-link:网络与文件访问');
  view.openPluginCodex();
  assert.deepEqual(view.settingsRoutes.getAllPathName(), ['设置']);
  assert.equal(view.settingsFocus, 'codex-close');
  assert.equal(view.codexVisible(), true);
  view.settingsDestinationShown('设置');
  layout();
  assert.deepEqual(actions, [['clear-focus'], ['persist', true, true], ['focus', 'codex-close']]);
  view.backSettings();
  assert.equal(view.settingsOpen, false);
});

test('direct plugin launch uses the rail unless the device folded while the plugin page was open', () => {
  for (const width of [1050, 350]) {
    const { view, actions } = page({ viewportWidth: 1107, codexWorkspace: {}, codexFace: false });
    view.openSettings('插件管理', 'settings-link:插件管理');
    view.settingsPaneVisible = true;
    view.viewportWidth = width;
    view.openPluginCodex();
    assert.deepEqual(actions, [['clear-focus'], ['persist', true, true]]);
    if (width === 350) {
      assert.deepEqual(view.settingsRoutes.getAllPathName(), ['设置']);
      assert.equal(view.settingsFocus, 'codex-close');
      assert.equal(view.settingsReturnFocus.id, 'appearance-toggle');
      assert.equal(view.settingsDirectEntry, false);
    } else {
      assert.equal(view.settingsOpen, false);
      assert.equal(view.settingsReturnFocus.id, 'codex-close');
      view.settingsPaneVisible = false;
    }
    assert.equal(view.codexVisible(), true);
  }
});

test('launching Codex from full settings or a nested plugin page uses the current desktop width', () => {
  for (const fromPlugins of [false, true]) {
    const { view, actions, layout } = page({ viewportWidth: 350, codexWorkspace: {}, codexFace: false });
    view.openSettings('设置', 'appearance-toggle');
    view.settingsPaneVisible = true;
    if (fromPlugins) view.openSettings('插件管理', 'settings-link:插件管理');
    view.viewportWidth = 1050;
    if (fromPlugins) view.openPluginCodex();
    else view.flipToCodex(true);
    assert.equal(view.settingsOpen, false);
    assert.equal(view.codexVisible(), false);
    view.settingsPaneChanged(false);
    layout();
    assert.equal(view.codexVisible(), true);
    assert.deepEqual(actions, [['clear-focus'], ['persist', true, true], ['focus', 'codex-close']]);
    view.closeCodex();
    view.openSettings('设置', 'settings-expand');
    assert.deepEqual(view.settingsRoutes.getAllPathName(), ['设置']);
  }
});

test('covered and inactive plugin pages cannot open IO or switch the current library to chat', () => {
  for (const patch of [{ foreground: false }, { ready: false }, { settingsPaneVisible: false }, { pageAlive: false },
    { settingsTransitionBusy: true }, { themeView: { preview: {} } }, { detailId: 'reading' }]) {
    const { view, actions } = page({ settingsOpen: true, settingsPaneVisible: true, settingsPage: '插件管理',
      viewportWidth: 350, codexWorkspace: {}, codexFace: false, ...patch });
    assert.equal(view.openPluginIo(), false);
    view.openPluginCodex();
    assert.deepEqual(view.settingsRoutes.getAllPathName(), ['插件管理']);
    assert.deepEqual(actions, []);
  }
});

test('connection management returns to the same conversation without exposing shortcuts behind it', () => {
  const { view, actions } = page({ settingsOpen: true, settingsPaneVisible: true, codexFace: true, viewportWidth: 350 });
  view.openSettings('网络与文件访问', 'codex-connection');
  assert.equal(view.codexVisible(), false);
  view.closeCodex();
  view.focusWorkbenchSearch();
  assert.deepEqual(actions, []);
  view.backSettings();
  assert.equal(view.codexVisible(), true);
  assert.equal(view.settingsFocus, 'codex-connection');
});

test('stacked dialogs keep the upper layer current through its exit and then return to its parent', () => {
  const { view } = page({ draftsOpen: true, importDecisionOpen: true, textureMotionReduced: false });
  assert.equal(view.topStudioDialog(), 'import-decisions');
  view.escapeForegroundFromShortcut();
  assert.equal(view.topStudioDialog(), 'import-decisions');
  assert.equal(view.foregroundSurfaceAvailable(), false);
  view.finishStudioExit('import-decisions');
  assert.equal(view.topStudioDialog(), 'drafts');
  assert.equal(view.foregroundSurfaceAvailable(), false);
});

test('Esc leaves the component menu to handle its own dismissal', () => {
  const { view, actions } = page({ settingsOpen: true, keyboardMenuAnchor: 'daily' });
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.deepEqual(actions, []);
});

test('Esc closes the active card selector before its dialog', () => {
  const { view, actions } = page({ detailId: 'existing' });
  view.selectFieldMenuChanged('detail-category', true);
  view.selectFieldMenuChanged('detail-stage', true);
  view.selectFieldMenuChanged('detail-category', false);
  assert.equal(view.selectFieldMenu, 'detail-stage');
  view.escapeForegroundFromShortcut();
  assert.equal(view.selectFieldMenu, '');
  assert.equal(view.detailId, 'existing');
  assert.deepEqual(actions, []);
  view.escapeForegroundFromShortcut();
  assert.deepEqual(actions, [['close-detail']]);
});

test('system Back closes the draft selector and keeps the editor open', () => {
  const { view, actions } = page({ editorOpen: true });
  view.selectFieldMenuChanged('detail-category', true);
  assert.equal(view.selectFieldMenu, '');
  view.selectFieldMenuChanged('draft-category', true);
  assert.equal(view.onBackPress(), true);
  assert.equal(view.selectFieldMenu, '');
  assert.equal(view.editorOpen, true);
  assert.deepEqual(actions, []);
  view.onBackPress();
  assert.deepEqual(actions, [['close-editor']]);
});

test('Escape dismisses the material source menu without abandoning its draft', () => {
  const { view, actions } = page({ settingsOpen: true, settingsPage: '材质 / 搜索框', materialDraft: { id: 'search' } });
  view.selectFieldMenuChanged('appearance-language', true);
  assert.equal(view.selectFieldMenu, '');
  view.selectFieldMenuChanged('component-follow-source', true);
  assert.equal(view.selectFieldMenu, 'component-follow-source');
  view.escapeForegroundFromShortcut();
  assert.equal(view.selectFieldMenu, '');
  assert.equal(view.settingsPage, '材质 / 搜索框');
  assert.deepEqual(actions, []);
  view.materialSaving = true;
  view.selectFieldMenuChanged('component-follow-source', true);
  assert.equal(view.selectFieldMenu, '');
});

test('the font menu stays in its settings route and cannot open during composition', () => {
  const { view } = page({ settingsOpen: true, settingsPage: '字体设置', fontRouteEpoch: 1,
    fontView: { canChange: true }, fontDraftComposing: true });
  view.selectFieldMenuChanged('font-system', true);
  assert.equal(view.selectFieldMenu, '');
  view.fontDraftComposing = false;
  view.selectFieldMenuChanged('font-system', true);
  assert.equal(view.selectFieldMenu, 'font-system');
  view.escapeForegroundFromShortcut();
  assert.equal(view.selectFieldMenu, '');
  assert.equal(view.settingsPage, '字体设置');
});

test('the workspace recovery menu opens each route and Escape restores its launcher', () => {
  const routes = [
    ['保留的草稿', ['read-editor-intents', 'read-drafts']],
    ['待核对编辑', ['read-pending-edits']],
    ['核对附件放弃决定', ['read-import-decisions']],
    ['草稿交接恢复', ['read-handoffs']]
  ];
  for (const [index, [label, reads]] of routes.entries()) {
    const { view, actions, layout } = page({ keyboardMenuAnchor: 'editor-recovery', libraryScope: 'one', section: '概览' });
    const menu = view.editorRecoveryMenu();
    assert.deepEqual(Array.from(menu, item => item.value), routes.map(([title]) => title));
    assert.equal(menu[index].value, label);
    menu[index].action();
    assert.deepEqual(actions, reads.map(read => [read]));
    assert.equal(view.keyboardMenuAnchor, '');
    assert.equal(view.draftsOpen, index !== 2);
    assert.equal(Boolean(view.saveRecoveryOpen), index === 1);
    assert.equal(Boolean(view.importDecisionOpen), index === 2);
    assert.equal(Boolean(view.handoffRecoveryOpen), index === 3);
    view.escapeForegroundFromShortcut();
    assert.equal(view.topStudioDialog(), '');
    view.restorePaneFocus();
    layout();
    assert.deepEqual(actions.slice(reads.length), [['focus', 'workspace-drafts'], ['activate-focus', true]]);
  }
});

test('recovery within the draft journal returns to its list', () => {
  const { view } = page();
  view.openDrafts();
  view.openSaveRecovery();
  assert.equal(view.draftRecoveryBackLabel(), '返回草稿列表');
  view.onBackPress();
  assert.equal(view.draftsOpen, true);
  assert.equal(view.saveRecoveryOpen, false);
});

test('a linked handoff returns to the same save receipt before closing the recovery route', () => {
  const { view } = page();
  const receipt = { row: { status: 'handoff' } };
  view.openDrafts('edits');
  view.saveRecoveryDetail = receipt;
  view.openHandoffRecovery();
  view.onBackPress();
  assert.equal(view.handoffRecoveryOpen, false);
  assert.equal(view.saveRecoveryOpen, true);
  assert.equal(view.saveRecoveryDetail, receipt);
  view.onBackPress();
  assert.equal(view.saveRecoveryDetail, undefined);
  view.onBackPress();
  assert.equal(view.topStudioDialog(), '');
});

test('the recovery menu owns Escape and keeps workspace shortcuts behind it', () => {
  const { view, actions } = page({ keyboardMenuAnchor: 'editor-recovery' });
  const [drafts] = view.editorRecoveryMenu();
  view.focusWorkbenchSearch();
  view.newCardFromShortcut();
  assert.deepEqual(actions, []);
  view.escapeForegroundFromShortcut();
  assert.equal(view.keyboardMenuAnchor, '');
  view.focusWorkbenchSearch();
  assert.deepEqual(actions, [['focus', 'workbench-search']]);
  view.editorOpen = true;
  drafts.action();
  assert.equal(view.draftsOpen, false);
  assert.deepEqual(actions, [['focus', 'workbench-search']]);
});

test('workbench navigation, sort and card menus intercept shortcuts until dismissed', () => {
  for (const anchor of ['workbench-menu:navigation', 'workbench-menu:sort', 'workbench-menu:stage:c',
    'workbench-menu:card:c', 'card:c']) {
    const { view, actions } = page();
    view.openWorkbenchMenu(anchor);
    view.openWorkbenchMenu('workbench-menu:other');
    view.keyboardMenuDismissed('workbench-menu:other');
    assert.equal(view.keyboardMenuAnchor, anchor);
    view.focusWorkbenchSearch();
    view.newCardFromShortcut();
    assert.deepEqual(actions, []);
    view.escapeForegroundFromShortcut();
    assert.equal(view.keyboardMenuAnchor, '');
    view.focusWorkbenchSearch();
    assert.deepEqual(actions, [['focus', 'workbench-search']]);
  }
});

test('workbench menus prefer their current enabled item and fall back to the first enabled action', () => {
  const { view } = page();
  const disabled = { value: 'Unavailable', enabled: false };
  const first = { value: 'First action' };
  const current = { value: 'Current order', enabled: true };
  const items = [disabled, first, current];
  assert.equal(view.initialWorkbenchMenuItem(items, current.value), 2);
  assert.equal(view.initialWorkbenchMenuItem(items, disabled.value), 1);
  assert.equal(view.initialWorkbenchMenuItem(items, ''), 1);
  assert.equal(view.initialWorkbenchMenuItem([disabled], disabled.value), -1);
  assert.equal(view.initialWorkbenchMenuItem([], ''), -1);
});

test('the native pointer menu blocks shortcuts until its own dismissal callback', () => {
  const { view, actions } = page();
  const menu = view.cardContextMenuOptions({ id: 'c' });
  menu.onWillAppear();
  view.newCardFromShortcut();
  view.escapeForegroundFromShortcut();
  assert.equal(view.keyboardMenuAnchor, 'card-context:c');
  assert.deepEqual(actions, []);
  menu.onWillDisappear();
  view.newCardFromShortcut();
  assert.deepEqual(actions, [['new-card']]);
});

test('component context menus own shortcuts until closed and ignore a late dismissal from another component', () => {
  const { view, actions } = page();
  const menu = view.surfaceContextMenuOptions('hero');
  menu.onWillAppear();
  assert.equal(view.keyboardMenuAnchor, 'surface-context:hero');
  view.focusWorkbenchSearch();
  view.newCardFromShortcut();
  view.escapeForegroundFromShortcut();
  view.surfaceContextMenuOptions('search').onWillDisappear();
  assert.equal(view.keyboardMenuAnchor, 'surface-context:hero');
  assert.deepEqual(actions, []);
  menu.onWillDisappear();
  assert.equal(view.keyboardMenuAnchor, '');
  for (const id of ['hero', 'navigation', 'summary:ideas', 'corner-tips', 'search', 'quick', 'empty', 'footer']) {
    view.keyboardMenuAnchor = id;
    view.escapeForegroundFromShortcut();
    assert.equal(view.keyboardMenuAnchor, '', id);
  }
  view.settingsOpen = true;
  view.settingsPage = '设置';
  menu.onWillAppear();
  assert.equal(view.keyboardMenuAnchor, '');
  const daily = view.surfaceContextMenuOptions('daily', true);
  daily.onWillAppear();
  assert.equal(view.keyboardMenuAnchor, 'surface-context:daily');
  daily.onWillDisappear();
  assert.equal(view.keyboardMenuAnchor, '');
});
