'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { actualStrings, locales } = require('./task-decision-i18n.cjs');
const { uiText } = actualStrings();
const source = name => readFileSync(resolve(__dirname, '../entry/src/main/ets', name + '.ets'), 'utf8');
function compile(input) {
  const code = ts.transpileModule(input, { reportDiagnostics: true,
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  assert.deepEqual(code.diagnostics, []);
  return code.outputText;
}

// Use the actual parser and approval planner, with no storage or network provider.
const modules = {
  '@kit.ArkTS': { url: { URL: { parseURL: value => new URL(value) } },
    util: { TextEncoder: class { encodeInto(text) { return new TextEncoder().encode(text); } } } },
  './Workbench': {}, './CodexAssist': { codexTransportId: 'fixture' }
};
for (const name of ['CodexModels', 'PluginCredentials', 'PluginEndpoints', 'CodexSetup']) {
  const exports = modules['./' + name] = {};
  vm.runInNewContext(compile(source('model/' + name)), { exports, require: key => modules[key] });
}

// Record ArkUI constraints and execute the component's actual events.
const containers = ['Column', 'Scroll', 'Flex', 'Button'];
function dialogCode() {
  const input = source('pages/CodexConnectionDialog');
  const file = ts.createSourceFile('CodexConnectionDialog.ets', input, ts.ScriptTarget.Latest, true,
    ts.ScriptKind.ETS, { ets: { components: containers } });
  assert.deepEqual(file.parseDiagnostics, []);
  const edits = [];
  function visit(node) {
    if (ts.isEtsComponentExpression(node) && node.body) {
      edits.push([node.body.getStart(file), '.children(() => '], [node.body.end, ')']);
    }
    ts.forEachChild(node, visit);
  }
  visit(file);
  let text = input;
  for (const [i, addition] of edits.sort((a, b) => b[0] - a[0])) text = text.slice(0, i) + addition + text.slice(i);
  return compile(text.slice(text.indexOf('export struct')).replace('export struct', 'export class').replace(/@(State|Builder)\s+/g, ''));
}
const code = dialogCode();
const endpoint = { reference: 'fixture-a', revision: '7', usesCredential: true,
  policy: { origin: 'https://service.invalid', profile: 1, methods: ['GET', 'POST'] } };
function mount(props = {}) {
  const nodes = [], calls = [];
  let parent;
  const env = {
    exports: {}, ...modules['./CodexSetup'], ...modules['./PluginCredentials'], uiText,
    Scroller: class { scrollTo(options) { calls.push(['scroll', options.yOffset]); } },
    LengthMetrics: { vp: n => n }, defaultInputAppearance: {}, onAccent: () => '#FFFFFF',
    HardwareKeyboard: () => {}
  };
  for (const name of ['Color', 'FontWeight', 'InputType', 'EnterKeyType', 'AutoCapitalizationMode', 'CopyOptions',
    'HorizontalAlign', 'FlexAlign', 'FlexWrap', 'Alignment', 'BarState', 'LayoutPolicy', 'WordBreak',
    'ButtonType', 'TextAlign', 'ProgressType']) env[name] = new Proxy({}, { get: (_, key) => key });
  for (const kind of [...containers, 'Text', 'TextInput', 'Progress', 'StyledSelectField', 'StyledSwitch', 'StyledInputFrame']) {
    env[kind] = value => {
      const node = { kind, value, parent, id: value?.fieldId ?? value?.controlId };
      nodes.push(node);
      const chain = new Proxy({}, { get: (_, key) => arg => {
        if (key === 'children') { parent = node; arg(); parent = node.parent; }
        else node[key] = arg;
        return chain;
      } });
      if (kind === 'StyledInputFrame') chain.children(value.content);
      return chain;
    };
  }
  vm.runInNewContext(code, env);
  const focus = { requestFocus: id => calls.push(['focus', id]), clearFocus: () => calls.push(['clear']) };
  const view = Object.assign(new env.exports.CodexConnectionDialog(), {
    getUIContext: () => ({ getFocusController: () => focus }),
    onManage: () => calls.push(['manage']), ...props
  });
  const render = () => { nodes.length = 0; view.build(); };
  view.aboutToAppear();
  render();
  return { calls, nodes, view, render, by: id => nodes.find(node => node.id === 'codex-' + id) };
}

test('dialog reserves wrapping actions below a shrinkable form and keeps key and submission guidance visible', () => {
  const { view, render, by, calls } = mount({ openKeyboardOnFocus: false });
  assert.equal(by('connection-dialog').constraintSize.maxWidth, 498);
  assert.equal(by('connection-scroll').flexShrink, 1);
  assert.equal(by('connection-scroll').scrollBar, 'Off');
  const actions = by('save-connection').parent;
  assert.equal(actions.value.wrap, 'Wrap');
  assert.equal(actions.flexShrink, 0);
  assert.equal(by('connection-cancel').parent, actions);
  assert.equal(by('setup').parent.parent, by('connection-scroll'));
  for (const [field, next] of [['service-url', 'model'], ['model', 'api-key'], ['api-key', '']]) {
    const input = by(field);
    assert.equal(input.enableKeyboardOnFocus, false);
    assert.equal(typeof input.customKeyboard, 'function');
    assert.equal(input.enterKeyType, next ? 'Next' : 'Done');
    input.onSubmit(input.enterKeyType, { keepEditableState() { calls.push(['keep']); } });
  }
  assert.deepEqual(calls, [['keep'], ['focus', 'codex-model'], ['keep'], ['focus', 'codex-api-key']]);
  assert.equal(view.review, null);
  by('api-key').onChange('fixture-value');
  render();
  assert.equal(by('api-key').type, 'Password');
  assert.equal(by('api-key').showPasswordIcon, false);
  assert.equal(by('api-key').enableAutoFill, false);
  assert.equal(by('api-key').copyOption, 'None');
  assert.equal(by('key-help').value, '免密服务可留空');
  assert.match(by('connection-help').value, /问题和引用/);
  view.aboutToDisappear();
  assert.equal(view.secret, '');
});

test('endpoint selection clears the in-progress secret and URL inference keeps the selected API in sync', () => {
  const initialAddress = endpoint.policy.origin + '/v1/chat/completions';
  const { by, render } = mount({ endpoints: [endpoint, { ...endpoint, reference: 'fixture-b' }],
    initial: { ...endpoint, model: 'small', format: 'chat' }, initialAddress });
  const options = by('endpoint').value;
  assert.equal(options.selectedKey, endpoint.reference);
  assert.notEqual(options.options[1].value, options.options[2].value);
  assert.equal(by('key-help').value, '留空沿用已批准的凭据');
  assert.equal(by('format').value.selectedKey, 'chat');
  by('api-key').onChange('fixture-value');
  options.onChoose(0);
  render();
  assert.equal(by('api-key').value.text, '');
  assert.equal(by('service-url').value.text, '');
  by('service-url').onChange(endpoint.policy.origin + '/v1/responses');
  render();
  assert.equal(by('format').value.selectedKey, 'responses');
  by('format').value.onChoose(1);
  render();
  assert.equal(by('service-url').value.text, initialAddress);
  by('format').value.onMenuChanged(true);
  options.onMenuChanged(false);
  render();
  assert.equal(by('format').value.menuOpen, true);
});

test('retained builder content follows the selected endpoint, API format, input state and approval step', () => {
  const { by, view, nodes, render } = mount({ endpoints: [endpoint],
    initial: { ...endpoint, model: 'small', format: 'responses' }, initialAddress: endpoint.policy.origin + '/v1/responses' });
  // ArkUI can reuse the original builder arguments across a partial update.
  const field = by('service-url').parent.value.content;
  const secret = by('api-key').parent.value.content;
  const format = by('format').value, options = by('endpoint').value;
  const retained = new Map();
  const drawAction = view.action.bind(view);
  view.action = (...args) => { retained.set(args[0], () => drawAction(...args)); drawAction(...args); };
  render();
  const paint = () => {
    nodes.length = 0;
    field();
    secret();
    for (const draw of retained.values()) draw();
  };
  by('api-key').onChange('fixture-value');
  format.onChoose(1);
  paint();
  assert.equal(by('api-key').value.text, 'fixture-value');
  assert.equal(by('service-url').value.text, endpoint.policy.origin + '/v1/chat/completions');
  options.onChoose(0);
  paint();
  assert.equal(by('api-key').value.text, '');
  assert.equal(by('service-url').value.text, '');
  by('service-url').onChange('https://service.invalid', { value: 'x' });
  paint();
  assert.equal(by('save-connection').enabled, false);
  by('service-url').onChange('https://service.invalid');
  paint();
  assert.equal(by('save-connection').enabled, true);
  by('save-connection').onClick();
  paint();
  assert.equal(by('connection-cancel').accessibilityText, '返回修改');
  by('connection-cancel').onClick();
  paint();
  assert.equal(by('connection-cancel').accessibilityText, '取消');
});

test('validation reveals the problem above the form and marks the corresponding themed field', () => {
  const { by, render, nodes, calls } = mount({ inputTheme: { dark: true } });
  for (const [id, message, correction] of [
    ['service-url', /服务基础地址/, 'https://service.invalid/v1'],
    ['model', /模型名称/, 'test-model'], ['api-key', /API Key/, '']
  ]) {
    if (id === 'api-key') by(id).onChange('contains space');
    by('save-connection').onClick();
    render();
    assert.deepEqual(calls.at(-1), ['scroll', 0]);
    assert.match(by('connection-error').value, message);
    assert.ok(nodes.indexOf(by('connection-error')) < nodes.indexOf(by('service-url')));
    assert.equal(by(id).parent.value.errorColor, '#FFB4AB');
    by(id).onChange(correction);
    render();
    assert.equal(by('connection-error'), undefined);
  }
});

test('a custom path requires explicit approval, retry after local failure does not repeat approval', async () => {
  let approve = 0, save = 0;
  const { by, render, nodes, view } = mount({
    onApprove: async (plan, key) => { approve++; return { target: plan.address.target, model: plan.model }; },
    onSave: () => ++save > 1
  });
  by('service-url').onChange('https://service.invalid/custom');
  by('model').onChange('model');
  by('api-key').onChange('fixture-value');
  render();
  by('exact-path').value.onChange(true);
  const preview = by('save-connection').onClick;
  preview();
  preview();
  render();
  assert.equal(approve, 0);
  assert.equal(by('connection-scope').value, 'https://service.invalid/custom');
  assert.equal(by('connection-methods').value, 'GET, POST · 29 天');
  assert.ok(!nodes.some(n => n.kind === 'Text' && n.value.includes('fixture-value')));
  by('connection-cancel').onClick();
  render();
  assert.equal(by('exact-path').value.checked, true);
  by('save-connection').onClick();
  render();
  const confirm = by('approve-connection').onClick;
  confirm();
  confirm();
  render();
  assert.equal(by('approve-connection').enabled, false);
  assert.equal(by('connection-cancel').enabled, false);
  assert.equal(by('connection-progress').value.type, 'Linear');
  assert.equal(view.secret, '');
  await new Promise(setImmediate);
  render();
  assert.equal(by('approve-connection').accessibilityText, '重试保存');
  by('approve-connection').onClick();
  assert.deepEqual([approve, save], [1, 2]);
});

test('all supported locales describe the connection and approval period without localizing the actual model', () => {
  for (const locale of locales) {
    const { by, render } = mount({ locale });
    assert.equal(by('connection-title').value, uiText('模型连接', locale));
    assert.equal(by('format').value.label, uiText('接口格式', locale));
    if (locale !== 'zh') {
      assert.notEqual(by('connection-help').value, '此连接用于选择模型，并在你发送时提交问题和引用。');
      assert.notEqual(by('save-connection').accessibilityText, '保存连接');
    }
    by('service-url').onChange('https://service.invalid/v1');
    by('model').onChange('custom-model');
    by('save-connection').onClick();
    render();
    assert.equal(by('connection-model').value, 'Responses · custom-model');
    assert.equal(by('connection-methods').value, 'GET, POST · ' + uiText('{days} 天', locale).replace('{days}', '30'));
    assert.doesNotMatch(by('connection-methods').value, /\{days\}/);
  }
});

test('uncommitted input cannot approve a previous model or transfer focus', () => {
  const { by, render, calls } = mount();
  by('service-url').onChange('https://service.invalid/v1');
  by('model').onChange('old');
  by('model').onChange('preview', { value: '中' });
  render();
  assert.equal(by('save-connection').enabled, false);
  by('save-connection').onClick();
  by('model').onSubmit('Next', { keepEditableState: () => calls.push('keep') });
  assert.deepEqual(calls, []);
  by('model').onChange('new', { value: '' });
  render();
  assert.equal(by('save-connection').enabled, true);
  by('save-connection').onClick();
  render();
  assert.equal(by('connection-model').value, 'Responses · new');
});

test('an uncertain approval cannot be repeated and offers endpoint management', async () => {
  const { by, render, calls } = mount({
    onApprove: async () => { throw new Error('CodexApprovalUnconfirmed'); }
  });
  by('service-url').onChange('https://service.invalid/v1');
  by('model').onChange('model');
  by('save-connection').onClick();
  render();
  by('approve-connection').onClick();
  await new Promise(setImmediate);
  render();
  assert.match(by('connection-error').value, /待核对/);
  assert.equal(by('approve-connection'), undefined);
  assert.equal(by('save-connection'), undefined);
  by('setup').onClick();
  assert.deepEqual(calls.at(-1), ['manage']);
});
