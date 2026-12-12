'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = file => readFileSync(resolve(__dirname, '../entry/src/main/ets', file), 'utf8');
function compile(input) {
  const result = ts.transpileModule(input, { reportDiagnostics: true, compilerOptions: {
    module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020
  } });
  assert.deepEqual(result.diagnostics, []);
  return result.outputText;
}

// Keep the component's conditions, event handlers, glyphs and translations.
// Convert only ArkUI's child blocks into callbacks for a recording view.
const containers = ['Row', 'Column', 'Button', 'List', 'ListItem', 'Scroll', 'Flex'];
function chromeSource() {
  const text = source('pages/CodexAssistant.ets');
  const file = ts.createSourceFile('CodexAssistant.ets', text, ts.ScriptTarget.Latest, true,
    ts.ScriptKind.ETS, { ets: { components: containers } });
  assert.deepEqual(file.parseDiagnostics, []);
  const component = file.statements.find(n => n.name?.text === 'CodexAssistant');
  const methods = ['useSystemKeyboard', 'canEditSessions', 'requestBusy', 'chat', 'activeChats', 'ComposerIcon',
    'ConversationHeader', 'References', 'ComposerField', 'modelPickerLabel', 'Compose', 'sessionLabel', 'SessionBar', 'build'];
  const bodies = methods.map(name => {
    const member = component.members.find(m => m.name?.text === name);
    const start = member.name.getStart(file);
    let body = text.slice(start, member.end);
    const insertions = [];
    function visit(node) {
      if (ts.isEtsComponentExpression(node) && node.body) {
        insertions.push([node.body.getStart(file) - start, '.children(() => '], [node.body.end - start, ')']);
      }
      ts.forEachChild(node, visit);
    }
    visit(member);
    for (const [offset, value] of insertions.sort((a, b) => b[0] - a[0])) {
      body = body.slice(0, offset) + value + body.slice(offset);
    }
    return body;
  });
  return compile('export class Chrome {\n' + bodies.join('\n') + '\n}');
}
const chrome = chromeSource();
const translations = {};
vm.runInNewContext(compile(source('model/UiStrings.ets')), { exports: translations });

function mount(props = {}) {
  const nodes = [], actions = [];
  let parent;
  function record(type, value) {
    const node = { type, value, parent };
    nodes.push(node);
    const chain = new Proxy({}, { get: (_, key) => arg => {
      if (key === 'children') {
        parent = node;
        arg();
        parent = node.parent;
      } else { node[key] = arg; }
      return chain;
    } });
    if (type === 'StyledInputFrame') chain.children(value.content);
    return chain;
  }
  const globals = { exports: {}, ...translations, codexActions: ['ask'], ForEach: (items, draw) => items.forEach(draw) };
  for (const name of [...containers, 'Text', 'Select', 'TextArea', 'StyledInputFrame', 'Divider', 'CodexTranscript', 'HardwareKeyboard']) {
    globals[name] = arg => record(name, arg);
  }
  for (const name of ['FontWeight', 'Color', 'ButtonType', 'TextOverflow', 'TextAlign', 'HorizontalAlign', 'VerticalAlign',
    'FlexWrap', 'ItemAlign', 'Alignment', 'BarState', 'MaxLinesMode']) globals[name] = {};
  vm.runInNewContext(chrome, globals);
  const view = Object.assign(new globals.exports.Chrome(), {
    locale: 'zh', active: true, catalog: { ready: true }, digest: 'fixture', action: 'ask',
    journal: { current: 'active', chats: [{ id: 'active', title: '', links: [], turns: [] }, { id: 'old', archived: true }] },
    openKeyboardOnFocus: true, question: 'draft', assistant: () => true, selectedConnection: () => undefined,
    canConfirmSend: () => true, flushDraft: () => true, onClose: () => actions.push('back'),
    sessionMenu: () => ['manage'], actionMenu: id => [id], showConnection: () => actions.push('connect'),
    createChat: () => actions.push('new'), openModelPicker: id => actions.push(['model', id]),
    openMessageDialog: (...args) => actions.push(args), workspace: { stop: () => actions.push('stop') },
    getUIContext: () => ({ getFocusController: () => ({ clearFocus: () => actions.push('blur') }) }),
    updateKeyboardLayout: active => actions.push(['keyboard', active])
  }, props);
  const render = () => { nodes.length = 0; view.build(); };
  render();
  const byId = id => nodes.find(n => n.id === 'codex-' + id);
  function icon(id, label, code, size) {
    const button = byId(id);
    assert.equal(button.accessibilityText, label);
    const glyph = nodes.find(n => n.fontFamily === 'MorrowIcons' && (n.parent === button || n.parent?.parent === button));
    assert.deepEqual([glyph.value.codePointAt(0), glyph.fontSize, glyph.accessibilityLevel], [code, size, 'no']);
    return button;
  }
  return { view, nodes, actions, byId, icon, render };
}

test('the compact header uses the Flutter conversation title and a guarded flip back to appearance', () => {
  const { view, byId, icon, actions, nodes } = mount();
  assert.equal(byId('title').value, 'Codex 对话');
  assert.equal(nodes.find(n => n.fontFamily === 'MorrowIcons').value.codePointAt(0), 0xf0b0);
  assert.equal(byId('soft-keyboard'), undefined);
  icon('connection', '模型连接', 0xe683, 19).onClick();
  const back = icon('close', '翻回外观设置', 0xf08a, 19);
  view.flushDraft = () => false;
  back.onClick();
  assert.deepEqual(actions, ['connect']);
  view.flushDraft = () => true;
  back.onClick();
  assert.deepEqual(actions, ['connect', 'back']);
});

test('wide keyboard control clears focus and updates the icon and label together', () => {
  const { icon, render, byId, actions } = mount({ locale: 'en', openKeyboardOnFocus: false });
  assert.equal(byId('title').value, 'Codex conversations');
  assert.equal(typeof byId('prompt').customKeyboard, 'function');
  icon('soft-keyboard', 'Enable soft keyboard', 0xe351, 19).onClick();
  render();
  icon('soft-keyboard', 'Disable soft keyboard', 0xe359, 19);
  assert.equal(byId('prompt').customKeyboard, undefined);
  assert.equal(byId('prompt').enableKeyboardOnFocus, true);
  assert.deepEqual(actions, ['blur', ['keyboard', true]]);
});

test('session and composer icons keep their real targets and disable editing during composition', () => {
  const { icon, view, render, byId, actions } = mount({ selectedConnection: () => ({ model: 'chosen' }) });
  assert.equal(byId('sessions').value, '新会话');
  icon('new-session', '新建会话', 0xe047, 20).onClick();
  assert.deepEqual(icon('session-menu', '会话管理', 0xe402, 20).bindMenu, ['manage']);
  icon('add-card', '添加卡片引用', 0xe0b1, 18);
  icon('long-edit', '展开输入框', 0xe45b, 16).onClick();
  assert.deepEqual(icon('actions', '卡片操作', 0xeeab, 17).bindMenu, ['active']);
  icon('model-picker', '选择模型 · chosen', 0xe098, 17).onClick();
  assert.deepEqual(actions, ['new', ['active', 'draft', true], ['model', 'active']]);
  view.promptComposing = true;
  render();
  assert.equal(byId('long-edit').enabled, false);
  assert.equal(byId('actions').enabled, false);
});

test('running requests keep the stop button and lock model and connection changes', () => {
  const { icon, byId, actions } = mount({ runningChat: 'active', locale: 'en' });
  assert.equal(byId('connection').enabled, false);
  assert.equal(icon('model-picker', 'Choose model', 0xe098, 17).enabled, false);
  assert.equal(byId('send'), undefined);
  icon('stop', 'Stop', 0xe606, 15).onClick();
  assert.deepEqual(actions, ['stop']);
});
