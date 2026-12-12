'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { test } = require('node:test');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const pluginSource = fs.readFileSync(path.resolve(__dirname, '../entry/src/main/ets/pages/PluginLibrary.ets'), 'utf8');
const methods = ['available', 'canOpenIo', 'openIo', 'resumeFromIo', 'ioEntryOpen', 'toggleIoEntry'].map(name => {
  const begin = pluginSource.indexOf('  private ' + name + '(');
  assert.ok(begin > 0, name);
  const prefix = 'class PluginPage {\n';
  const parsed = ts.createSourceFile('plugin.ts', prefix + pluginSource.slice(begin), ts.ScriptTarget.ES2020, true);
  const member = parsed.statements[0].members[0];
  assert.equal(member.name.getText(parsed), name);
  return member.getText(parsed);
});
const code = ts.transpileModule('export class PluginPage {\n' + methods.join('\n') + '\n}', {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
});
const exportsForTest = {};
vm.runInNewContext(code.outputText, { exports: exportsForTest });

function page(patch = {}) {
  const actions = [];
  const view = Object.assign(new exportsForTest.PluginPage(), {
    foreground: true, ioMode: false, allowIo: true, returningFromIo: false, expandedIo: [],
    view: { ready: true, busy: false }, openFormId: 'entry', openFormDigest: 'digest',
    workbench: { refresh() { actions.push('refresh'); } },
    onOpenIo() { actions.push('open'); return true; },
  }, patch);
  return { view, actions };
}

test('returning to the plugin page reloads its catalog once, even across extra lifecycle events', () => {
  const { view, actions } = page();
  view.resumeFromIo();
  view.openIo();
  view.openIo();
  assert.equal(view.openFormId, '');
  assert.equal(view.openFormDigest, '');
  view.foreground = false;
  view.resumeFromIo();
  assert.deepEqual(actions, ['open']);
  view.foreground = true;
  view.resumeFromIo();
  view.resumeFromIo();
  assert.deepEqual(actions, ['open', 'refresh']);
  assert.equal(view.canOpenIo(), true);
});

test('failed or covered navigation leaves the current form and approval preview alone', () => {
  for (const patch of [{ view: { busy: true } }, { view: { preview: {} } }, { contentDialog: {} },
    { foreground: false }, { allowIo: false }, { ioMode: true }, { workbench: undefined }, { onOpenIo: () => false }]) {
    const { view, actions } = page(patch);
    view.openIo();
    view.foreground = true;
    view.resumeFromIo();
    assert.deepEqual(actions, []);
    assert.equal(view.openFormId, 'entry');
    assert.equal(view.openFormDigest, 'digest');
    assert.equal(view.returningFromIo, false);
  }
});

test('permissions expand independently per installed version and never toggle on a hidden page', () => {
  const a = { id: 'one', digest: 'a' };
  const b = { id: 'two', digest: 'b' };
  const { view, actions } = page({ ioMode: true });
  view.toggleIoEntry(a);
  view.toggleIoEntry(b);
  assert.ok(view.ioEntryOpen(a) && view.ioEntryOpen(b));
  assert.equal(view.ioEntryOpen({ ...a, digest: 'replacement' }), false);
  view.toggleIoEntry(a);
  assert.equal(view.ioEntryOpen(a), false);
  view.foreground = false;
  view.toggleIoEntry(b);
  view.foreground = true;
  view.view.busy = true;
  view.toggleIoEntry(b);
  assert.equal(view.ioEntryOpen(b), true);
  assert.deepEqual(actions, []);
});
