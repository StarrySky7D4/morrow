'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const methods = ['topStudioDialog', 'foregroundSurfaceAvailable', 'workbenchShortcutAvailable', 'focusWorkbenchSearch', 'newCardFromShortcut',
  'focusFreshEditorTitle', 'escapeForegroundFromShortcut', 'onBackPress', 'closeTextureLink', 'studioDialogsAnimate',
  'beginStudioExit', 'finishStudioExit', 'requestMusicLyricsClose', 'requestMusicLyricsSearchClose', 'closeDrafts', 'closeImportDecisions',
  'draftHistorySplit', 'studioDialogWidth', 'clearDraftHistorySelection', 'cardSelectorMenuChanged'];
const code = ts.transpileModule('export class ActualShortcuts {\n' + methods.map(name => member(name)).join('\n') + '\n}', {
  reportDiagnostics: true,
  compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS }
});
assert.deepEqual((code.diagnostics || []).filter(diagnostic => diagnostic.category === ts.DiagnosticCategory.Error), []);
const context = { exports: {} };
vm.runInNewContext(code.outputText, context);

function page(patch = {}) {
  const actions = [];
  const view = Object.assign(new context.exports.ActualShortcuts(), {
    pageAlive: true, foreground: true, ready: true, settingsOpen: false, settingsPage: '设置', editorOpen: false, detailId: '',
    draftsOpen: false, attachmentPreviewOpen: false, textureLinkOpen: false, musicView: { lyricsOpen: false },
    editorViewOwner: '', editorViewVisible: true, editorTitleFocusOwner: '', keyboardMenuAnchor: '', cardSelectorMenu: '',
    textureMotionReduced: true, studioClosing: '', textureRouteEpoch: 0,
    getUIContext: () => ({ getFocusController: () => ({
      requestFocus: id => actions.push(['focus', id]),
      clearFocus: () => actions.push(['clear-focus'])
    }) }),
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
    closeEditor() { actions.push(['close-editor']); this.editorOpen = false; },
    dismissCompactCodex() { actions.push(['close-codex']); this.compactCodexOpen = false; },
    releaseStudioInput() {},
    musicAction(action) {
      actions.push([action]);
      if (action === 'lyrics_search_close') { this.musicView.lyricsSearch = undefined; }
      if (action === 'lyrics_close') { this.musicView.lyricsOpen = false; }
    }
  }, patch);
  return { view, actions };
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

test('Esc exits the settings surface from a nested route and clears its focus', () => {
  const { view, actions } = page({ settingsOpen: true, settingsPage: '字体设置' });
  view.escapeForegroundFromShortcut();
  view.escapeForegroundFromShortcut();
  assert.equal(view.settingsOpen, false);
  assert.deepEqual(actions, [['clear-focus']]);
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
  assert.deepEqual(actions, [['lyrics_close'], ['clear-focus']]);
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

test('Esc closes the visible compact Codex dialog and restores workbench shortcuts', () => {
  const { view, actions } = page({ compactCodexOpen: true, viewportWidth: 440 });
  assert.equal(view.topStudioDialog(), 'codex');
  view.focusWorkbenchSearch();
  view.escapeForegroundFromShortcut();
  view.focusWorkbenchSearch();
  assert.deepEqual(actions, [['close-codex'], ['focus', 'workbench-search']]);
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
  view.cardSelectorMenuChanged('detail-category', true);
  view.cardSelectorMenuChanged('detail-stage', true);
  view.cardSelectorMenuChanged('detail-category', false);
  assert.equal(view.cardSelectorMenu, 'detail-stage');
  view.escapeForegroundFromShortcut();
  assert.equal(view.cardSelectorMenu, '');
  assert.equal(view.detailId, 'existing');
  assert.deepEqual(actions, []);
  view.escapeForegroundFromShortcut();
  assert.deepEqual(actions, [['close-detail']]);
});

test('system Back closes the draft selector and keeps the editor open', () => {
  const { view, actions } = page({ editorOpen: true });
  view.cardSelectorMenuChanged('detail-category', true);
  assert.equal(view.cardSelectorMenu, '');
  view.cardSelectorMenuChanged('draft-category', true);
  assert.equal(view.onBackPress(), true);
  assert.equal(view.cardSelectorMenu, '');
  assert.equal(view.editorOpen, true);
  assert.deepEqual(actions, []);
  view.onBackPress();
  assert.deepEqual(actions, [['close-editor']]);
});
