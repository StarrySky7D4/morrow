'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

// Record real dialog builders and host callbacks. This tests the layout constraints,
// node hierarchy and actions, without claiming a device layout measurement.
const containers = ['Row', 'Column', 'List', 'ListItem', 'Button', 'Scroll', 'Flex'];
function methods(name, only) {
  const source = readFileSync(resolve(__dirname, '../entry/src/main/ets/pages', name + '.ets'), 'utf8');
  const file = ts.createSourceFile(name + '.ets', source, ts.ScriptTarget.Latest, true,
    ts.ScriptKind.ETS, { ets: { components: containers } });
  assert.deepEqual(file.parseDiagnostics, []);
  const component = file.statements.find(s => s.name?.text === name);
  return component.members.filter(m => ts.isMethodDeclaration(m) && (!only || only.includes(m.name.text))).map(m => {
    const offset = m.name.getStart(file);
    let body = source.slice(offset, m.end);
    const edits = [];
    function visit(node) {
      if (ts.isEtsComponentExpression(node) && node.body) {
        edits.push([node.body.getStart(file) - offset, '.children(() => '], [node.body.end - offset, ')']);
      }
      ts.forEachChild(node, visit);
    }
    visit(m);
    for (const [pos, value] of edits.sort((a, b) => b[0] - a[0])) body = body.slice(0, pos) + value + body.slice(pos);
    return body;
  }).join('\n');
}
const hostMethods = ['chat', 'canEditSessions', 'changeSession', 'openSessionDialog', 'closeSessionDialog'];
const code = ts.transpileModule('export class Dialog {\n' + methods('CodexSessionDialog') +
  '\n}\nexport class Host {\n' + methods('CodexAssistant', hostMethods) + '\n}', {
  reportDiagnostics: true, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
});
assert.deepEqual(code.diagnostics, []);

const long = '🎧 $& $1 {name} ' + 'x'.repeat(4096);
function mount(locale = 'zh', kind = 'archive') {
  const nodes = [], changes = [];
  let parent, view;
  const env = {
    exports: {}, ForEach: (items, draw) => items.forEach(draw),
    CodexSessionDialog: props => Object.assign(new env.exports.Dialog(), props),
    CustomDialogController: class {
      constructor(options) { view = options.builder; }
      open() { view.aboutToAppear(); }
      close() {}
    },
    changeCodexSession: (journal, id, action) => { changes.push([id, action]); return journal; }
  };
  for (const name of ['Color', 'ButtonType', 'TextAlign', 'TextOverflow', 'HorizontalAlign',
    'FontWeight', 'BarState', 'DialogAlignment', 'Alignment', 'WordBreak', 'FlexWrap', 'FlexAlign']) {
    env[name] = new Proxy({}, { get: (_, key) => key });
  }
  for (const type of [...containers, 'Text', 'Blank']) env[type] = value => {
    const node = { type, value, parent };
    nodes.push(node);
    const chain = new Proxy({}, { get: (_, key) => arg => {
      if (key === 'children') { parent = node; arg(); parent = node.parent; }
      else node[key] = arg;
      return chain;
    } });
    return chain;
  };
  vm.runInNewContext(code.outputText, env);
  const host = Object.assign(new env.exports.Host(), {
    active: true, locale, family: 'custom', ink: '#111111', accent: '#227755', muted: '#444444',
    journal: { current: 'current', chats: [{ id: 'current', title: long }, { id: 'a', title: '', archived: true },
      { id: 'b', title: long, archived: true }] },
    useSystemKeyboard: () => true, flushDraft: () => true, save: () => true
  });
  host.openSessionDialog(kind, 'current');
  const render = () => { nodes.length = 0; view.build(); };
  render();
  return { nodes, changes, host, render, byId: id => nodes.find(n => n.id === 'codex-' + id) };
}

for (const locale of ['zh-CN', 'en']) test(locale + ' archive has two fixed icon targets beside a flexible title', () => {
  const { byId, nodes, changes, host } = mount(locale);
  const zh = locale === 'zh-CN';
  assert.ok(nodes.some(n => n.value === (zh ? '新会话' : 'New conversation')));
  const title = nodes.find(n => n.value === long);
  assert.equal(title.fontFamily, host.family);
  assert.equal(title.layoutWeight, 1);
  assert.equal(title.maxLines, 2);
  assert.equal(title.textOverflow.overflow, 'Ellipsis');
  for (const [id, label, glyph, color] of [
    ['restore:b', zh ? '恢复并打开' : 'Restore and open', 0xf46e, host.accent],
    ['archive-delete:b', zh ? '删除会话' : 'Delete conversation', 0xe1bb, host.muted]
  ]) {
    const button = byId(id);
    assert.equal(button.parent, title.parent);
    assert.equal(button.accessibilityText, label);
    assert.deepEqual([button.width, button.height, button.padding], [48, 48, 0]);
    const icon = nodes.find(n => n.parent === button);
    assert.equal(icon.fontFamily, 'MorrowIcons');
    assert.equal(icon.value, String.fromCodePoint(glyph));
    assert.equal(icon.fontColor, color);
    assert.equal(icon.accessibilityLevel, 'no');
  }
  byId('restore:b').onClick();
  assert.deepEqual(changes, [['b', 'restore']]);
  assert.equal(host.sessionDialog, undefined);
});

test('long names scroll intact with both controls outside the scroll and archive cancellation preserved', () => {
  const { byId, nodes, changes, render, host } = mount('en');
  byId('archive-delete:b').onClick();
  render();
  const body = byId('delete-scroll');
  assert.equal(body.constraintSize.maxHeight, '52%');
  assert.equal(body.scrollBar, 'Auto');
  const text = nodes.find(n => n.parent === body);
  assert.equal(text.value, 'Permanently delete the messages, draft and references for “' + long + '”.');
  assert.equal(text.wordBreak, 'BREAK_WORD');
  const controls = byId('confirm-delete').parent;
  assert.equal(controls.parent, body.parent);
  assert.equal(controls.value.wrap, 'Wrap');
  assert.equal(byId('session-cancel').parent, controls);
  byId('session-cancel').onClick();
  render();
  assert.ok(byId('archive-list'));
  assert.deepEqual(changes, []);
  byId('archive-delete:a').onClick();
  render();
  byId('confirm-delete').onClick();
  assert.deepEqual(changes, [['a', 'delete']]);
  assert.equal(host.sessionDialog, undefined);
});

test('running and busy sessions reject mutations even after opening the dialog', () => {
  const { byId, changes, render, host, nodes } = mount();
  host.runningChat = 'a';
  byId('restore:a').onClick();
  render();
  assert.ok(nodes.some(n => n.value === '未能保存会话改动，请核对后重试。'));
  byId('archive-delete:b').onClick();
  render();
  host.runningChat = '';
  host.busy = true;
  byId('confirm-delete').onClick();
  assert.deepEqual(changes, []);
  assert.ok(host.sessionDialog);
  host.busy = false;
  byId('confirm-delete').onClick();
  assert.deepEqual(changes, [['b', 'delete']]);
});

test('direct deletion keeps the same scrollable confirmation and cancel closes the dialog', () => {
  const { byId, host, changes } = mount('zh', 'delete');
  assert.ok(byId('delete-scroll'));
  byId('session-cancel').onClick();
  assert.equal(host.sessionDialog, undefined);
  assert.deepEqual(changes, []);
});
