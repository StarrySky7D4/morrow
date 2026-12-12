'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const { actualStrings, locales } = require('./task-decision-i18n.cjs');
const { uiText } = actualStrings();
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = file => readFileSync(resolve(__dirname, '../entry/src/main/ets', file + '.ets'), 'utf8');
const containers = ['Column', 'Row', 'List', 'ListItem', 'Button', 'Flex'];
// Keep the production model source, component state, lifecycle and event callbacks.
// Only replace ArkUI child syntax with recordings of the builder hierarchy.
function compile() {
  let text = source('pages/CodexModelPicker');
  const file = ts.createSourceFile('CodexModelPicker.ets', text, ts.ScriptTarget.Latest, true,
    ts.ScriptKind.ETS, { ets: { components: containers } });
  assert.deepEqual(file.parseDiagnostics, []);
  const edits = [];
  function visit(node) {
    if (ts.isEtsComponentExpression(node) && node.body)
      edits.push([node.body.getStart(file), '.children(() => '], [node.body.end, ')']);
    ts.forEachChild(node, visit);
  }
  visit(file);
  for (const [at, s] of edits.sort((a,b) => b[0] - a[0])) text = text.slice(0, at) + s + text.slice(at);
  const result = ts.transpileModule((source('model/CodexModels') + '\n' + text)
    .replace(/^import .*$/gm, '').replace(/@(CustomDialog|Builder|State)\b/g, '').replace('export struct', 'export class'), {
    reportDiagnostics: true, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  });
  assert.deepEqual(result.diagnostics, []);
  return result.outputText;
}
const code = compile();
const settle = () => new Promise(resolve => setImmediate(resolve));
function deferred() {
  const task = {};
  task.promise = new Promise((resolve, reject) => { task.resolve = resolve; task.reject = reject; });
  return task;
}

function mount(props = {}) {
  const nodes = [], selected = [];
  let parent;
  const env = {
    exports: {}, Error, defaultInputAppearance: {}, onAccent: () => '#ffffff', uiText, HardwareKeyboard: () => {},
    util: { TextEncoder: class { encodeInto(s) { return Buffer.from(s); } } },
    LazyForEach(data, build, key) {
      const seen = new Set();
      for (let i = 0; i < data.totalCount(); i++) {
        const model = data.getData(i);
        assert.ok(!seen.has(key(model)));
        seen.add(key(model));
        build(model);
      }
    }
  };
  for (const kind of ['Color', 'FontWeight', 'ButtonType', 'TextAlign', 'WordBreak', 'LayoutPolicy',
    'HorizontalAlign', 'FlexWrap', 'FlexAlign', 'BarState', 'EnterKeyType']) {
    env[kind] = new Proxy({}, { get: (_, value) => value });
  }
  for (const type of [...containers, 'Text', 'TextInput', 'StyledInputFrame', 'LoadingProgress']) env[type] = value => {
    const node = { type, parent, value };
    nodes.push(node);
    const chain = new Proxy({}, { get: (_, key) => arg => {
      if (key === 'children') { parent = node; arg(); parent = node.parent; }
      else node[key] = arg;
      return chain;
    } });
    if (type === 'StyledInputFrame') chain.children(value.content);
    return chain;
  };
  vm.runInNewContext(code, env);
  const view = Object.assign(new env.exports.CodexModelPicker(), {
    origin: 'https://provider.test', current: 'active', saved: ['saved', 'active'],
    onSelect(value) { selected.push(value); return true; }, ...props
  });
  function render() { nodes.length = 0; view.build(); }
  view.aboutToAppear();
  render();
  return { view, nodes, render, selected, byId: key => nodes.find(n => n.id === 'codex-model-' + key),
    options: () => nodes.filter(n => n.id?.startsWith('codex-model-option:')).map(n => n.accessibilityText) };
}

test('model choices preserve exact IDs, distinguish matching prefixes and merge remote, current and saved IDs once', async () => {
  const first = 'a'.repeat(127) + '1', current = 'a'.repeat(127) + '2';
  const remote = deferred();
  let loads = 0, reloads = 0;
  const { view, selected, nodes, byId, options, render } = mount({
    current, saved: [first, current, 'saved', 'bad\nid'], loadModels() { loads++; return remote.promise; }
  });
  const listener = { onDataReloaded() { reloads++; } };
  view.options.registerDataChangeListener(listener);
  view.options.registerDataChangeListener(listener);
  assert.deepEqual(options(), [current, first, 'saved']);
  assert.ok(byId('loading'));
  byId('custom').onChange('unsaved');
  view.aboutToAppear();
  await view.refresh();
  assert.equal(loads, 1);
  remote.resolve([first, 'remote', 'remote', '', '🚀'.repeat(33)]);
  await settle();
  render();
  assert.equal(reloads, 1);
  assert.equal(byId('loading'), undefined);
  assert.equal(byId('custom').value.text, 'unsaved');
  assert.deepEqual(options(), [first, 'remote', current, 'saved']);
  for (const model of [first, current]) {
    const label = nodes.find(n => n.value === model && n.type === 'Text');
    const option = byId('option:' + model);
    assert.equal(label.wordBreak, 'BREAK_ALL');
    assert.equal(label.maxLines, undefined);
    assert.equal(option.height, 'wrapContent');
    assert.equal(option.constraintSize.minHeight, 48);
    assert.equal(option.accessibilitySelected, model === current);
  }
  const check = nodes.find(n => n.fontFamily === 'MorrowIcons');
  assert.equal(check.value.codePointAt(0), 0xe156);
  assert.equal(check.parent.parent, byId('option:' + current));
  byId('option:' + first).onClick();
  byId('apply').onClick();
  assert.deepEqual(selected, [first]);
});

test('custom model keeps its label and input frame, ignores IME preview, then submits the final Enter event exactly once', () => {
  const { byId, render, selected, view } = mount({ openKeyboardOnFocus: false });
  const input = byId('custom');
  assert.equal(input.enableKeyboardOnFocus, false);
  assert.equal(input.parent.value.theme, view.inputTheme);
  input.onFocus();
  input.onChange('tentative', { value: 'tentative' });
  render();
  assert.equal(byId('custom').parent.value.focused, true);
  assert.equal(byId('custom').value.text, 'active');
  assert.equal(byId('apply').enabled, false);
  byId('custom').onSubmit('Done', { text: 'tentative' });
  byId('option:saved').onClick();
  byId('apply').onClick();
  assert.deepEqual(selected, []);
  byId('custom').onChange('final', { value: '' });
  render();
  assert.equal(byId('apply').enabled, true);
  byId('custom').onSubmit('Done', { text: '  final-模型  ' });
  byId('apply').onClick();
  assert.deepEqual(selected, ['final-模型']);
});

test('manual choice needs no discovery and preserves the exact input on save failure', () => {
  const attempts = [];
  const { byId, render } = mount({ onSelect(value) { attempts.push(value); return attempts.length > 1; } });
  assert.equal(byId('loading'), undefined);
  for (const text of ['', '  ', 'bad\nid', 'a'.repeat(129), '🚀'.repeat(33)]) {
    byId('custom').onChange(text);
    render();
    assert.equal(byId('apply').enabled, false);
    byId('apply').onClick();
    byId('custom').onSubmit('Done', { text });
  }
  assert.deepEqual(attempts, []);
  const model = '🚀'.repeat(32);
  byId('custom').onChange('  ' + model);
  render();
  byId('apply').onClick();
  render();
  assert.equal(byId('save-failed').value, '未能保存模型选择，请重试。');
  assert.equal(byId('custom').value.text, '  ' + model);
  byId('apply').onClick();
  assert.deepEqual(attempts, [model, model]);
});

test('stale completion cannot replace another connection or stop its loader, and cancel ends ownership immediately', async () => {
  const requests = [];
  let closes = 0;
  const { view, render, byId, options, selected } = mount({
    loadModels() { const request = deferred(); requests.push(request); return request.promise; },
    onClose() { closes++; }
  });
  view.aboutToDisappear();
  Object.assign(view, { current: 'other', origin: 'https://other.test', saved: [] });
  view.aboutToAppear();
  requests[0].resolve(['stale']);
  await settle();
  render();
  assert.ok(byId('loading'));
  assert.deepEqual(options(), ['other']);
  assert.equal(byId('origin').value, 'https://other.test');
  byId('cancel').onClick();
  byId('cancel').onClick();
  byId('apply').onClick();
  requests[1].reject(new Error('CodexAuthenticationFailed'));
  await settle();
  await view.refresh();
  assert.equal(view.loadError, '');
  assert.equal(closes, 1);
  assert.equal(requests.length, 2);
  assert.deepEqual(selected, []);
});

test('only known discovery failures get a provider-specific hint, retry retains draft and saved choices', async () => {
  for (const code of ['CodexAuthenticationFailed', 'CodexEndpointNotFound', 'CodexRateLimited',
    'CodexServiceUnavailable', 'CodexAuthenticationFailed: private provider detail']) {
    const expected = code.includes(':') ? '暂时无法读取模型列表。' : 'hint ' + code;
    let count = 0;
    const { render, byId, options } = mount({
      async loadModels() { if (!count++) throw new Error(code); return ['new']; },
      errorMessage: code => 'hint ' + code
    });
    await settle();
    render();
    assert.equal(byId('error').value, expected);
    assert.deepEqual(options(), ['active', 'saved']);
    byId('custom').onChange('independent draft');
    byId('retry').onClick();
    byId('retry').onClick();
    await settle();
    render();
    assert.equal(count, 2);
    assert.equal(byId('error'), undefined);
    assert.deepEqual(options(), ['new', 'active', 'saved']);
    assert.equal(byId('custom').value.text, 'independent draft');
  }
});

test('picker actions wrap outside the shrinkable list and localized labels never translate a provider model ID', () => {
  for (const locale of locales) {
    const { byId } = mount({ locale, current: '取消' });
    for (const [id, key] of [['title', '选择模型'], ['cancel', '取消'], ['label', '其他模型 ID'], ['apply', '使用此模型']]) {
      assert.equal(byId(id).value, uiText(key, locale));
      if (locale !== 'zh') assert.notEqual(byId(id).value, key);
    }
    assert.equal(byId('custom').accessibilityText, byId('label').value);
    assert.equal(byId('custom').value.text, '取消');
    assert.equal(byId('options').flexShrink, 1);
    assert.equal(byId('apply').parent.value.wrap, 'Wrap');
    assert.equal(byId('apply').parent.parent, byId('dialog'));
    assert.equal(byId('cancel').parent, byId('apply').parent);
  }
});

test('the host offers discovery only for an approved GET path and rejects a choice after the bound session changes', async () => {
  const file = ts.createSourceFile('CodexAssistant.ets', source('pages/CodexAssistant'), ts.ScriptTarget.Latest, true,
    ts.ScriptKind.ETS, { ets: { components: containers } });
  const same = file.statements.find(n => n.name?.text === 'sameConnection');
  const host = file.statements.find(n => n.name?.text === 'CodexAssistant');
  const methods = ['chat', 'modelScope', 'connectionEndpoint', 'openModelPicker', 'closeModelPicker'];
  const program = ts.transpileModule([source('model/CodexModels').replace(/^import .*$/gm, ''), same.getText(),
    'export class Host {', ...methods.map(name => host.members.find(m => m.name?.text === name).getText()), '}'].join('\n'),
    { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  let picker, lookups = 0;
  const env = {
    exports: {}, util: { TextEncoder: class { encodeInto(s) { return Buffer.from(s); } } },
    DialogAlignment: { Center: 0 }, CodexModelPicker: props => props,
    CustomDialogController: class {
      constructor(options) { this.props = options.builder; }
      open() { picker = mount(this.props); }
      close() { picker.view.aboutToDisappear(); }
    }
  };
  vm.runInNewContext(program.outputText, env);
  const reference = 'a'.repeat(64), origin = 'https://provider.test';
  const scope = { reference, origin, target: '/v1/models' };
  const endpoint = { reference, revision: '1', policy: { methods: ['POST'], origin } };
  const connection = { reference, revision: '1', format: 'chat', model: 'base', target: '/v1/chat/completions' };
  const journal = { current: 'a', connection, chats: [
    { id: 'a', models: [{ ...scope, model: 'override' }] },
    { id: 'b', models: [{ ...scope, model: 'another' }, { ...scope, target: '/v2/models', model: 'other scope' }] }
  ] };
  const changes = [];
  const view = Object.assign(new env.exports.Host(), {
    alive: true, active: true, locale: 'zh', journal, choices: () => [endpoint], requestBusy: () => false,
    assistant: () => ({}), useSystemKeyboard: () => false, flushDraft: () => true,
    loadModelOptions: async () => { lookups++; return ['discovered']; },
    changeChat(id, update) { changes.push([id, update.models]); return true; }
  });
  view.openModelPicker('a');
  assert.deepEqual(picker.options(), ['override', 'base', 'another']);
  assert.equal(lookups, 0);
  picker.byId('option:another').onClick();
  assert.deepEqual(JSON.parse(JSON.stringify(changes)), [['a', [{ ...scope, model: 'another' }]]]);
  endpoint.policy.methods.push('GET');
  view.openModelPicker('a');
  await settle();
  picker.render();
  assert.equal(lookups, 1);
  assert.deepEqual(picker.options(), ['discovered', 'override', 'base', 'another']);
  journal.current = 'b';
  picker.byId('option:discovered').onClick();
  picker.render();
  assert.ok(picker.byId('save-failed'));
  picker.byId('cancel').onClick();
  journal.current = 'a';
  connection.target = '/custom';
  view.openModelPicker('a');
  assert.deepEqual(picker.options(), ['base']);
  assert.equal(lookups, 1);
  assert.equal(changes.length, 1);
});
