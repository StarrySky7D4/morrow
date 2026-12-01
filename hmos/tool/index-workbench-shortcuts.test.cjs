'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const { member } = require('./index-appearance-test-harness.cjs');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const methods = ['foregroundSurfaceAvailable', 'workbenchShortcutAvailable', 'focusWorkbenchSearch', 'newCardFromShortcut',
  'focusShortcutTitle', 'escapeSettingsFromShortcut', 'onBackPress'];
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
    editorViewOwner: '', shortcutTitleOwner: '',
    getUIContext: () => ({ getFocusController: () => ({
      requestFocus: id => actions.push(['focus', id]),
      clearFocus: () => actions.push(['clear-focus'])
    }) }),
    newCard() { actions.push(['new-card']); this.editorOpen = true; this.editorViewOwner = 'editor-1'; return true; },
    ownsEditorView(owner) { return this.editorOpen && owner === this.editorViewOwner; },
    musicAction(action) { actions.push([action]); this.musicView.lyricsOpen = false; }
  }, patch);
  return { view, actions };
}

test('the shortcuts use the normal search component and new-card entry point', () => {
  const { view, actions } = page();
  view.focusWorkbenchSearch();
  view.newCardFromShortcut();
  view.newCardFromShortcut();
  view.focusShortcutTitle('previous-editor');
  view.focusShortcutTitle('editor-1');
  view.focusShortcutTitle('editor-1');
  assert.deepEqual(actions, [['focus', 'workbench-search'], ['new-card'], ['focus', 'draft-title']]);
});

test('Ctrl+K and Ctrl+N leave the actual foreground modal or inactive page in control', () => {
  for (const state of [
    { settingsOpen: true }, { editorOpen: true }, { draftsOpen: true }, { detailId: 'a' },
    { attachmentPreviewOpen: true }, { textureLinkOpen: true }, { musicView: { lyricsOpen: true } },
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
  view.escapeSettingsFromShortcut();
  view.escapeSettingsFromShortcut();
  assert.equal(view.settingsOpen, false);
  assert.deepEqual(actions, [['clear-focus']]);
});

test('Esc still closes the top overlay first when settings is underneath', () => {
  const { view, actions } = page({ settingsOpen: true, textureLinkOpen: true, musicView: { lyricsOpen: true } });
  view.escapeSettingsFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.equal(view.textureLinkOpen, false);
  view.escapeSettingsFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.deepEqual(actions, [['lyrics_close']]);
  view.escapeSettingsFromShortcut();
  assert.equal(view.settingsOpen, false);
  assert.deepEqual(actions, [['lyrics_close'], ['clear-focus']]);
});

test('settings retains its route if the page has left the foreground', () => {
  const { view, actions } = page({ settingsOpen: true, foreground: false });
  view.escapeSettingsFromShortcut();
  assert.equal(view.settingsOpen, true);
  assert.deepEqual(actions, []);
});
