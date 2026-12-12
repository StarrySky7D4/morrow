'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function compile(name) {
  const source = path.resolve(__dirname, '../entry/src/main/ets/model', name + '.ets');
  return new vm.Script(ts.transpileModule(fs.readFileSync(source, 'utf8'), {
    fileName: source + '.ts',
    compilerOptions: { experimentalDecorators: true, module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
  }).outputText, { filename: source });
}

const formScript = compile('PluginFormWorkbench');
const builtinScript = compile('BuiltinPluginWorkbench');
const strings = {};
compile('UiStrings').runInNewContext({ exports: strings });
const scope = 'active-library';
const binding = { id: 'org.morrow.workbench', revision: '9007199254740993', digest: 'ab'.repeat(32) };
const status = { ...binding, enabled: true, available: true, approved: true, writable: true };
const disabled = { ...status, revision: '9007199254740994', enabled: false, writable: false };
const settle = () => new Promise(resolve => setImmediate(resolve));

function fixture() {
  const calls = [], views = [], writable = [], configuring = [];
  const workbench = { sendRaw: (wire, scope, admit) => new Promise((resolve, reject) => {
    calls.push({ command: JSON.parse(wire), scope, admit, reject,
      reply: (plugin, ok = true) => resolve(JSON.stringify({ ok, plugin })) });
  }) };
  const form = {}, builtin = {};
  const load = name => {
    if (name === '@kit.ArkTS') return { util: { TextEncoder: class { encodeInto(text) { return new TextEncoder().encode(text); } } } };
    if (name === './Workbench') return { workbench };
    if (name === './PluginFormWorkbench') return form;
    if (name === './UiStrings') return strings;
    throw new Error(name);
  };
  formScript.runInNewContext({ exports: form, Observed: value => value, require: load });
  builtinScript.runInNewContext({ exports: builtin, require: load });
  const model = new builtin.BuiltinPluginWorkbench(scope, view => views.push(view),
    value => writable.push(value), busy => configuring.push(busy));
  return { model, calls, builtin, views, view: () => views.at(-1), writable, configuring };
}

function snapshot(text = '', preview = '输入后查看大写转换', count = 0, serial = 0) {
  function node(id, kind, fields) {
    return { id, kind, parent: 'root', label: '', text: '', action: '', checked: false,
      enabled: true, tone: 'normal', maxBytes: 0, ...fields };
  }
  return { revision: binding.revision, form: { view: 'plugin-ui-7', generation: '7',
    revision: String(serial + 1), serial: String(serial), failure: null,
    nodes: [node('root', 'column', { parent: '' }),
      node('heading', 'text', { text: '文字小工具', tone: 'emphasis' }),
      node('text', 'textInput', { label: '输入文字', text, action: 'text.edit', maxBytes: 1024 }),
      node('count', 'text', { tone: 'muted', text: count + ' 个字符 · 仅本次使用，不保存为卡片' }),
      node('preview', 'text', { text: preview })] } };
}

async function ready(state = status) {
  const f = fixture();
  const read = f.model.refresh();
  assert.deepEqual(f.calls[0].command, { action: 'builtin_state', plugin: {} });
  f.calls[0].reply(state);
  await read;
  return f;
}
async function opened() {
  const f = await ready();
  const opening = f.model.toggleTool();
  assert.deepEqual(f.calls[1].command, { action: 'builtin_ui_open', plugin: binding });
  f.calls[1].reply(snapshot());
  await opening;
  return f;
}

test('startup reads the host state exactly, rejecting malformed bindings and contradictory write grants', async () => {
  const f = fixture();
  const startup = f.builtin.readBuiltinState();
  assert.deepEqual(f.calls[0].command, { action: 'builtin_state', plugin: {} });
  f.calls[0].reply(status);
  assert.equal((await startup).revision, binding.revision);
  for (const override of [{ id: 'org.morrow.other' }, { digest: 'a' }, { revision: 5 }, { revision: '0001' },
    { revision: '18446744073709551616' }, { approved: false }, { enabled: false }, { writable: 1 }, { available: false }]) {
    const read = f.builtin.readBuiltinState();
    f.calls.at(-1).reply({ ...status, ...override });
    await assert.rejects(read, /BuiltinPluginStateUnknown/);
  }
});

test('read-only workbenches can enable the plugin, but only the host restores edit access', async () => {
  const f = await ready(disabled);
  assert.match(f.view().status(), /尚未启用/);
  const configure = f.model.configure();
  await f.model.configure();
  await f.model.refresh();
  await settle();
  assert.equal(f.view().busy, true);
  assert.equal(f.calls.length, 2);
  assert.deepEqual(f.calls[1].command, { action: 'builtin_configure',
    plugin: { ...binding, revision: disabled.revision, enabled: true } });
  f.calls[1].reply({ ...status, revision: '9007199254740995', writable: false });
  await configure;
  assert.match(f.view().status(), /当前工作台只读/);
  assert.ok(f.writable.every(value => !value));
  assert.deepEqual(f.configuring, [true, false]);
  const refresh = f.model.refresh();
  f.calls[2].reply({ ...status, revision: '9007199254740995' });
  await refresh;
  assert.equal(f.writable.at(-1), true);
});

test('ambiguous writes trigger one read and no replay, even if the read fails', async () => {
  for (const confirmed of [true, false]) {
    const f = await ready(disabled);
    const configure = f.model.configure();
    await settle();
    f.calls[1].reject(new Error('lost completion'));
    await settle();
    assert.equal(f.calls[2].command.action, 'builtin_state');
    assert.equal(f.writable.at(-1), false);
    assert.deepEqual(f.configuring, [true]);
    f.calls[2].reply({ ...status, revision: '9007199254740995' }, confirmed);
    await configure;
    assert.match(f.view().message, /插件设置未确认/);
    assert.equal(f.writable.at(-1), confirmed);
    if (!confirmed) {
      assert.match(f.view().status(), /无法读取/);
      await f.model.configure();
    }
    assert.deepEqual(f.configuring, [true, false]);
    assert.equal(f.calls.length, 3);
  }
});

test('a stale or unrelated configuration receipt cannot re-enable editing', async () => {
  for (const receipt of [status, { ...status, revision: disabled.revision },
    { ...status, revision: '9007199254740995', digest: 'cd'.repeat(32) }]) {
    const f = await ready(disabled);
    const configure = f.model.configure();
    await settle();
    f.calls[1].reply(receipt);
    await settle();
    assert.equal(f.calls[2].command.action, 'builtin_state');
    assert.ok(f.writable.every(value => !value));
    f.calls[2].reply(disabled);
    await configure;
    assert.equal(f.view().state.enabled, false);
    assert.equal(f.writable.at(-1), false);
  }
});

test('built-in edits keep the last host preview, pass UTF-8 input intact and reset on reopen', async () => {
  const f = await opened();
  const labels = () => f.builtin.builtinToolLabels(f.view().tool.root, 'en');
  assert.equal(labels().preview, 'Enter text to preview uppercase');
  f.model.submit('text', 'text.edit', 'editText', '🍎'.repeat(257), false);
  assert.equal(f.calls.length, 2);
  f.model.submit('text', 'text.edit', 'editText', 'abc', false);
  assert.equal(labels().preview, 'Enter text to preview uppercase');
  assert.deepEqual(f.calls[2].command, { action: 'builtin_ui_event', plugin: { ...binding, form: {
    view: 'plugin-ui-7', generation: '7', revision: '1', serial: '1', node: 'text', action: 'text.edit',
    kind: 'editText', text: 'abc', checked: false } } });
  f.calls[2].reply(snapshot('abc', 'ABC', 3, 1));
  await settle();
  assert.equal(labels().preview, 'ABC');
  assert.match(labels().count, /^3 characters/);
  f.model.submit('text', 'text.edit', 'editText', 'ß🍎', false);
  assert.equal(f.calls[3].command.plugin.form.text, 'ß🍎');
  f.calls[3].reply(snapshot('ß🍎', 'SS🍎', 2, 2));
  await settle();
  assert.equal(labels().preview, 'SS🍎');
  const closing = f.model.toggleTool();
  assert.deepEqual(f.calls[4].command, { action: 'builtin_ui_close',
    plugin: { ...binding, form: { view: 'plugin-ui-7', generation: '7' } } });
  f.calls[4].reply({});
  await closing;
  assert.equal(f.view().tool, undefined);
  const reopening = f.model.toggleTool();
  f.calls[5].reply(snapshot());
  await reopening;
  assert.equal(f.view().tool.root.children[1].text, '');
  assert.match(labels().count, /^0 characters/);
  assert.ok(f.calls.every(call => call.scope === scope && call.command.action.startsWith('builtin_')));
});

test('only the first-party shape is localized and nonempty output remains verbatim in every locale', async () => {
  const f = await opened();
  const root = f.view().tool.root;
  const labels = locale => f.builtin.builtinToolLabels(root, locale);
  const setCount = n => { root.children[2].text = n + ' 个字符 · 仅本次使用，不保存为卡片'; };
  for (const locale of ['zh', 'en', 'de', 'ja', 'ko', 'es', 'fr', 'pt', 'ru']) {
    setCount(0);
    if (locale !== 'zh') {
      assert.notEqual(labels(locale).heading, '文字小工具');
      assert.notEqual(labels(locale).input, '输入文字');
      assert.notEqual(labels(locale).preview, '输入后查看大写转换');
      assert.doesNotMatch(labels(locale).count, /个字符/);
    }
    setCount(1);
    assert.equal(labels(locale).preview, '输入后查看大写转换');
  }
  for (const [n, expected] of [[1, 'символ'], [2, 'символа'], [5, 'символов'], [11, 'символов'],
    [12, 'символов'], [21, 'символ'], [1024, 'символа']]) {
    setCount(n);
    assert.equal(labels('ru').count.split(' ')[1], expected);
  }
  for (const invalid of ['01', '1025', '1.0']) {
    setCount(invalid);
    assert.equal(labels('en'), undefined);
  }
  setCount(1);
  root.children[1].action = 'other';
  assert.equal(labels('en'), undefined);
});

test('configuration waits for an outstanding open to release its handle before changing approval', async () => {
  const f = await ready();
  const opening = f.model.toggleTool();
  const configure = f.model.configure();
  assert.equal(f.view().tool, undefined);
  assert.equal(f.writable.at(-1), false);
  assert.equal(f.calls[1].admit(), false);
  f.calls[1].reply(snapshot());
  await settle();
  assert.equal(f.calls.length, 3);
  assert.equal(f.calls[2].command.action, 'builtin_ui_close');
  assert.equal(f.calls[2].admit(), true);
  f.calls[2].reply({});
  await opening;
  await settle();
  assert.deepEqual(f.calls[3].command, { action: 'builtin_configure', plugin: { ...binding, enabled: false } });
  f.calls[3].reply(disabled);
  await configure;
  assert.equal(f.view().state.enabled, false);
  assert.deepEqual(f.configuring, [true, false]);
});

test('foreground or library changes invalidate queued work and suppress every stale response', async () => {
  const f = fixture();
  const read = f.model.refresh();
  f.model.dispose();
  assert.equal(f.calls[0].admit(), false);
  f.calls[0].reply(status);
  await read;
  assert.deepEqual(f.writable, []);
  const g = await ready(disabled);
  const write = g.model.configure();
  await settle();
  assert.equal(g.calls[1].admit(), true);
  const count = g.views.length;
  g.model.dispose();
  assert.equal(g.calls[1].admit(), false);
  g.calls[1].reply({ ...status, revision: '9007199254740995' });
  await write;
  assert.equal(g.writable.at(-1), false);
  assert.deepEqual(g.configuring, [true, false]);
  assert.equal(g.views.length, count);
  assert.equal(g.calls.length, 2);
});

test('refresh keeps drafts for the same revision and releases the old tool on a catalog change', async () => {
  const f = await opened();
  const root = f.view().tool.root;
  const refresh = f.model.refresh();
  f.calls[2].reply(status);
  await refresh;
  assert.equal(f.view().tool.root, root);
  const changed = f.model.refresh();
  f.calls[3].reply(disabled);
  await settle();
  assert.equal(f.calls[4].command.action, 'builtin_ui_close');
  assert.equal(f.calls[4].command.plugin.revision, binding.revision);
  f.calls[4].reply({}, false);
  await changed;
  assert.equal(f.view().tool, undefined);
  assert.equal(f.writable.at(-1), false);
});
