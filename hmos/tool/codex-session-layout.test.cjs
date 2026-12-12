'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const { actualStrings, locales, uiPath } = require('./task-decision-i18n.cjs');
const { uiText, messages } = actualStrings();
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
function mount(locale = 'zh', kind = 'archive', empty = false) {
  const nodes = [], changes = [];
  let parent, view;
  const env = {
    exports: {}, uiText, ForEach: (items, draw) => items.forEach(draw),
    CodexSessionDialog: props => Object.assign(new env.exports.Dialog(), props),
    CustomDialogController: class {
      constructor(options) { view = options.builder; }
      open() { view.aboutToAppear(); }
      close() {}
    },
    changeCodexSession: (journal, id, action) => { changes.push([id, action]); return journal; }
  };
  for (const name of ['Color', 'ButtonType', 'TextAlign', 'TextOverflow', 'HorizontalAlign',
    'FontWeight', 'BarState', 'DialogAlignment', 'Alignment', 'WordBreak', 'FlexWrap', 'FlexAlign', 'EnterKeyType']) {
    env[name] = new Proxy({}, { get: (_, key) => key });
  }
  for (const type of [...containers, 'Text', 'TextInput', 'Blank']) env[type] = value => {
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
    useSystemKeyboard: () => true, flushDraft: () => true, save: () => true,
    renameSession: (id, name) => { changes.push([id, name]); return true; }
  });
  if (empty) host.journal.chats.splice(1);
  host.openSessionDialog(kind, 'current');
  const render = () => { nodes.length = 0; view.build(); };
  render();
  return { nodes, changes, host, render, byId: id => nodes.find(n => n.id === 'codex-' + id) };
}

test('conversation translations regenerate without an external ARB checkout and preserve placeholders', () => {
  const file = resolve(__dirname, 'generate-ui-strings.cjs');
  let result;
  const fs = {
    readFileSync: () => '{}',
    writeFileSync(target, value) { assert.equal(target, uiPath); result = value; },
  };
  const context = {
    __dirname, process: { argv: [], env: {} },
    require: id => id === 'node:fs' ? fs : require(id),
  };
  vm.runInNewContext(readFileSync(file, 'utf8') + '\nthis.keys = Object.keys(codexConversations);', context);
  const generated = JSON.parse(result.slice(result.indexOf('= {') + 2, result.lastIndexOf('};') + 1));
  for (const key of ['编辑长文', '存为新卡', '搜索要引用的卡片', '已归档会话', '重试加载问答',
    '草稿未能保存，请重试。', '回答尚未保存，关闭资料库前请重试。']) assert.ok(context.keys.includes(key));
  for (const key of context.keys) {
    assert.equal(uiText(key, 'zh'), key);
    for (const locale of locales.filter(id => id !== 'zh')) {
      const label = messages[locale][key];
      assert.ok(label?.trim(), locale + '/' + key);
      assert.equal(label, generated[locale][key]);
      assert.deepEqual(label.match(/\{\w+\}/g), key.match(/\{\w+\}/g));
      if (locale !== 'ja') assert.doesNotMatch(label, /[\u4e00-\u9fff]/);
    }
  }
});

for (const locale of locales) test(locale + ' sessions localize rename, archive and deletion without translating user input', () => {
  const t = key => uiText(key, locale);
  const rename = mount(locale, 'rename');
  assert.equal(rename.nodes.find(n => n.type === 'Text').value, t('重命名会话'));
  const input = rename.byId('name-field');
  assert.equal(input.value.placeholder, t('会话名称'));
  assert.equal(input.value.text, long);
  assert.equal(rename.byId('session-cancel').value, t('取消'));
  assert.equal(rename.byId('name-save').value, t('保存'));
  assert.equal(rename.byId('name-save').parent.value.wrap, 'Wrap');
  input.onChange('  ');
  rename.render();
  assert.equal(rename.byId('name-save').enabled, false);
  rename.byId('name-field').onChange('  新会话  ');
  rename.byId('name-field').onSubmit();
  assert.deepEqual(rename.changes, [['current', '新会话']]);

  const archive = mount(locale);
  assert.ok(archive.nodes.some(n => n.value === t('已归档会话')));
  assert.ok(archive.nodes.some(n => n.value === t('新会话')));
  assert.equal(archive.byId('archive-close').value, t('关闭'));
  for (const [id, key] of [['restore:b', '恢复并打开'], ['archive-delete:b', '删除会话']]) {
    const button = archive.byId(id);
    assert.equal(button.accessibilityText, t(key));
    assert.equal(button.bindTips, t(key));
  }
  archive.byId('archive-delete:b').onClick();
  archive.render();
  assert.ok(archive.nodes.some(n => n.value === t('删除此会话？')));
  const confirmation = archive.nodes.find(n => n.parent === archive.byId('delete-scroll'));
  assert.equal(confirmation.value, t('将永久删除「{name}」的问答、草稿和引用记录。').replace('{name}', () => long));
  assert.equal(archive.byId('confirm-delete').value, t('删除会话'));
  archive.host.unsavedAnswerChat = 'b';
  archive.byId('confirm-delete').onClick();
  archive.render();
  assert.ok(archive.nodes.some(n => n.value === t('未能保存会话改动，请核对后重试。')));
  assert.deepEqual(archive.changes, []);
  assert.ok(mount(locale, 'archive', true).nodes.some(n => n.value === t('暂时没有已归档的会话。')));
});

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
