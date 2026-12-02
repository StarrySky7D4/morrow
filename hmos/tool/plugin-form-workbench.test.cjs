'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = path.resolve(__dirname, '../entry/src/main/ets/model/PluginFormWorkbench.ets');
const script = ts.transpileModule(fs.readFileSync(source, 'utf8'), {
  fileName: source + '.ts',
  compilerOptions: { experimentalDecorators: true, module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
}).outputText;

function fixture() {
  const calls = [];
  const exports = {};
  const workbench = { sendRaw: wire => new Promise((resolve, reject) => {
    calls.push({ command: JSON.parse(wire),
      reply: plugin => resolve(JSON.stringify({ ok: true, plugin })), reject });
  }) };
  vm.runInNewContext(script, { exports, Observed: value => value, require: name => {
    if (name === '@kit.ArkTS') return { util: { TextEncoder: class { encodeInto(text) { return new TextEncoder().encode(text); } } } };
    if (name === './Workbench') return { workbench };
    throw new Error(name);
  } }, { filename: source });
  let view;
  const model = new exports.PluginFormWorkbench('org.morrow.example.form', 'ab'.repeat(32), '7', next => { view = next; });
  return { model, calls, view: () => view };
}

function node(id, kind, fields = {}) {
  return { id, kind, parent: '', label: '', text: '', action: '', checked: false, enabled: true, tone: 'normal', maxBytes: 0, ...fields };
}

function snapshot(revision, serial, text = '', failure = null) {
  return { form: { view: 'plugin-ui-5', generation: '5', revision, serial, failure,
    nodes: failure ? null : [node('root', 'column'),
      node('title', 'textInput', { parent: 'root', label: 'Title', action: 'title.edit', text, maxBytes: 32 }),
      node('apply', 'button', { parent: 'root', label: 'Apply', action: 'apply' })] } };
}

const settle = () => new Promise(resolve => setImmediate(resolve));

async function opened() {
  const f = fixture();
  const ready = f.model.open();
  assert.equal(f.calls[0].command.action, 'plugin_ui_open');
  f.calls[0].reply(snapshot('1', '0'));
  await ready;
  return f;
}

test('forms keep the newest edit visible while earlier edits complete and send only the latest queued value', async () => {
  const f = await opened();
  f.model.submit('title', 'title.edit', 'editText', 'a', false);
  f.model.submit('title', 'title.edit', 'editText', 'ab', false);
  f.model.submit('title', 'title.edit', 'editText', 'abc', false);
  f.model.submit('apply', 'apply', 'activate', '', false);
  assert.equal(f.calls.length, 2);
  assert.equal(f.view().actionsEnabled, false);
  const field = f.view().root.children[0];
  assert.equal(field.text, 'abc');
  f.calls[1].reply(snapshot('2', '1', 'a'));
  await settle();
  assert.equal(f.view().root.children[0], field);
  assert.equal(field.text, 'abc');
  assert.deepEqual(f.calls[2].command.plugin.form, { view: 'plugin-ui-5', generation: '5', revision: '2', serial: '2',
    node: 'title', action: 'title.edit', kind: 'editText', text: 'abc', checked: false });
  f.calls[2].reply(snapshot('3', '2', 'abc'));
  await settle();
  assert.equal(f.view().actionsEnabled, true);
  assert.equal(f.calls.length, 3);
});

test('forms retain confirmed counters after guest rejection and interrupt without retry after transport loss', async () => {
  const f = await opened();
  f.model.submit('apply', 'apply', 'activate', '', false);
  f.calls[1].reply(snapshot('1', '1', '', { kind: 'plugin', message: 'Guest rejected' }));
  await settle();
  assert.equal(f.view().message, 'Guest rejected');
  f.model.submit('title', 'title.edit', 'editText', 'unsent', false);
  f.model.submit('title', 'title.edit', 'editText', 'queued instead', false);
  assert.equal(f.calls[2].command.plugin.form.serial, '2');
  f.calls[2].reject(new Error('lost completion'));
  await settle();
  assert.equal(f.view().canEdit, false);
  assert.equal(f.view().problem, 'connectionLost');
  assert.equal(f.view().root.children[0].text, 'queued instead');
  f.model.submit('title', 'title.edit', 'editText', 'do not resend', false);
  assert.equal(f.calls.length, 3);
});

test('closing during open releases the returned view without rendering it', async () => {
  const f = fixture();
  const ready = f.model.open();
  f.model.dispose();
  f.calls[0].reply(snapshot('1', '0'));
  await settle();
  assert.equal(f.view(), undefined);
  assert.equal(f.calls[1].command.action, 'plugin_ui_close');
  assert.deepEqual(f.calls[1].command.plugin.form, { view: 'plugin-ui-5', generation: '5' });
  f.calls[1].reply({});
  await ready;
});
