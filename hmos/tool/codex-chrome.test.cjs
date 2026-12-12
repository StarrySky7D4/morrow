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
    'serviceReady', 'assistant', 'loadLocalHistory', 'checkService', 'refresh', 'enable', 'loadModelOptions', 'review',
    'openModelPicker', 'actionMenu', 'label', 'prompt', 'canConfirmSend', 'confirmSend', 'changeChat', 'addLink',
    'promptChanged', 'editPrompt', 'flushDraft', 'initialChanged',
    't', 'message', 'save', 'useCurrentChat', 'createChat', 'selectChat', 'focusNewSessionPrompt', 'releaseNewSessionFocus', 'activityChanged',
    'ConversationHeader', 'referenceChips', 'removeLink', 'References', 'ComposerField', 'modelPickerLabel', 'Compose',
    'sessionMenu', 'sessionLabel', 'SessionBar', 'build'];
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
    return (member.modifiers?.some(m => m.kind === ts.SyntaxKind.AsyncKeyword) ? 'async ' : '') + body;
  });
  return compile('export class Chrome {\n' + bodies.join('\n') + '\n}');
}
const chrome = chromeSource();
const translations = {};
vm.runInNewContext(compile(source('model/UiStrings.ets')), { exports: translations });

function mount(props = {}) {
  const nodes = [], actions = [];
  let sequence = 0;
  const keys = new Map();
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
  const frames = [];
  const globals = { exports: {}, ...translations, codexActions: ['ask', 'rewrite'], alpha: color => color,
    codexPackageId: 'codex-assist', codexPackageVersion: '1', codexPackage: 'fixture.bundle',
    readEndpointApprovals: revision => props.readApprovals?.(revision) ?? Promise.resolve([]),
    canAskCodex: () => true, codexTransport: () => ({}), updateCodexChat: (chat, update) => ({ ...chat, ...update }),
    CodexRun: class { constructor() { actions.push('network'); } },
    codexProposal: () => actions.push('proposal'),
    setTimeout: callback => frames.push(callback),
    newCodexChat: () => ({ id: 'new-' + (++sequence), title: '', links: [], turns: [] }),
    ForEach: (items, draw, key) => items.forEach(item => {
      if (key) keys.set(item.id, key(item));
      draw(item);
    }) };
  for (const name of [...containers, 'Text', 'Select', 'TextArea', 'StyledInputFrame', 'Divider', 'CodexTranscript', 'HardwareKeyboard', 'LoadingProgress']) {
    globals[name] = arg => record(name, arg);
  }
  for (const name of ['FontWeight', 'Color', 'ButtonType', 'TextOverflow', 'TextAlign', 'HorizontalAlign', 'VerticalAlign',
    'FlexWrap', 'ItemAlign', 'Alignment', 'BarState', 'MaxLinesMode', 'WordBreak']) globals[name] = {};
  vm.runInNewContext(chrome, globals);
  const view = Object.assign(new globals.exports.Chrome(), {
    locale: 'zh', active: true, alive: true, digest: 'fixture', action: 'ask', cardListRevision: 0, hasReferenceCards: true,
    catalog: { ready: true, revision: '1', entries: [
      { id: 'codex-assist', version: '1', digest: 'fixture', enabled: true, runnable: true }
    ] },
    journal: { current: 'active', chats: [{ id: 'active', title: '', links: [], turns: [] }, { id: 'old', archived: true }] },
    openKeyboardOnFocus: true, question: 'draft', selectedConnection: () => undefined, connectionEndpoint: () => ({}),
    flushDraft: () => true, onClose: () => actions.push('back'),
    sessionMenu: () => ['manage'], actionMenu: id => [id], showConnection: () => actions.push('connect'),
    cancelDraftWrite() {}, clearSendReview() {}, closeLinkPicker() {}, readCurrentTurns() {}, initialChanged() {},
    closeSessionDialog() {}, closeMessageDialog() {}, closeModelPicker() {}, closeConnection() {},
    openModelPicker: id => actions.push(['model', id]), openMessageDialog: (...args) => actions.push(args),
    workspace: { stop: () => actions.push('stop'), save: next => { view.journal = next; actions.push(['save', next.current]); } },
    getUIContext: () => ({ getFocusController: () => ({
      clearFocus: () => actions.push('blur'), requestFocus: id => actions.push(['focus', id])
    }) }),
    updateKeyboardLayout: active => actions.push(['keyboard', active])
  }, props);
  const render = () => { nodes.length = 0; keys.clear(); view.build(); };
  render();
  const byId = id => nodes.find(n => n.id === 'codex-' + id);
  function icon(id, label, code, size) {
    const button = byId(id);
    assert.equal(button.accessibilityText, label);
    if (id !== 'stop') assert.equal(button.bindTips, label);
    const glyph = nodes.find(n => n.fontFamily === 'MorrowIcons' && (n.parent === button || n.parent?.parent === button));
    assert.deepEqual([glyph.value.codePointAt(0), glyph.fontSize, glyph.accessibilityLevel], [code, size, 'no']);
    return button;
  }
  return { view, nodes, actions, keys, byId, icon, render, frame: () => frames.splice(0).forEach(run=>run()) };
}

test('offline conversations keep their transcript, local drafts and links without starting the service', async () => {
  const { view, byId, nodes, render, frame, actions } = mount({
    library: { refresh: async () => actions.push('refresh') },
    selectedConnection: () => ({ model: 'saved' }), currentCardTitle: () => 'local card'
  });
  delete view.flushDraft;
  delete view.openModelPicker;
  delete view.actionMenu;
  const staleAction = view.actionMenu('active')[0];
  const transcript = () => nodes.find(node => node.type === 'CodexTranscript').value;
  view.chat().turns.push({ question: 'previous', answer: 'saved locally' });
  assert.equal(byId('send').enabled, true);
  view.catalog.entries[0].enabled = false;
  render();
  assert.equal(byId('enable').enabled, true);
  assert.equal(transcript().turns[0].answer, 'saved locally');
  assert.equal(transcript().busy, true);
  for (const id of ['sessions', 'new-session', 'session-menu', 'add-card', 'long-edit', 'prompt']) {
    assert.equal(byId(id).enabled, true);
  }
  for (const id of ['model-picker', 'send']) assert.equal(byId(id).enabled, false);
  assert.equal(byId('actions'), undefined);
  assert.ok(nodes.indexOf(byId('sessions')) < nodes.indexOf(byId('enable')));
  assert.ok(nodes.indexOf(byId('enable')) < nodes.findIndex(node => node.type === 'CodexTranscript'));
  assert.equal(byId('model-picker').accessibilityText, '选择模型');
  staleAction.action();
  assert.equal(view.action, 'ask');
  byId('model-picker').onClick();
  await view.review(transcript().turns[0], true);
  await view.confirmSend();
  await assert.rejects(view.loadModelOptions({}, () => true), /CodexModelListUnavailable/);
  assert.deepEqual(actions, []);
  byId('prompt').onChange('only on this device');
  frame();
  assert.equal(view.chat().draft, 'only on this device');
  view.addLink({ id: 'one', source: 'local', title: 'saved card' });
  byId('new-session').onClick();
  render();
  assert.equal(view.journal.current, 'new-1');
  byId('sessions').onSelect(1);
  render();
  assert.equal(view.question, 'only on this device');
  assert.equal(byId('open-reference:one').enabled, true);
  assert.ok(actions.every(action => action[0] === 'save'));
});

test('the add button follows live card availability and keeps any unavailable linked card removable', () => {
  const { view, render, byId } = mount({ hasReferenceCards: false, currentCardTitle: () => undefined });
  assert.equal(byId('add-card'), undefined);
  view.chat().links = [{ id: 'lost', title: 'Removed' }];
  render();
  assert.equal(byId('open-reference:lost').enabled, false);
  assert.equal(byId('unlink:lost').enabled, true);
  view.hasReferenceCards = true;
  render();
  assert.equal(byId('add-card').enabled, true);
});

test('a local-only retry is offered for an unsaved result, even when the assistant becomes unavailable', async () => {
  const { view, byId, render, actions } = mount({ unsavedAnswerChat: 'active',
    selectedConnection: () => ({ model: 'fixture' }), status: 'CodexHistoryUnavailable' });
  delete view.sessionMenu;
  view.workspace.retryAnswer = () => { actions.push('save locally'); return true; };
  assert.equal(byId('send').enabled, false);
  await view.confirmSend();
  assert.equal(view.sessionMenu()[1].enabled, false);
  assert.equal(view.sessionMenu()[3].enabled, false);
  const retry = byId('retry-answer');
  assert.ok(byId('answer-unsaved'));
  view.active = false;
  retry.onClick();
  assert.deepEqual(actions, []);
  view.active = true;
  view.catalog.entries = [];
  render();
  assert.equal(byId('retry-answer').enabled, true);
  byId('retry-answer').onClick();
  assert.deepEqual(actions, ['save locally']);
  assert.equal(view.status, '');
  view.unsavedAnswerChat = '';
  render();
  assert.equal(byId('retry-answer'), undefined);
  retry.onClick();
  assert.deepEqual(actions, ['save locally']);
});

test('a failed book read retries once without consuming the initial card or subscribing twice', () => {
  const handled = [];
  const { view, byId, render } = mount({
    journal: undefined, serviceFailed: true, currentCardTitle: () => 'linked',
    initial: { link: { id: 'one', source: 'revision', title: 'linked' }, nonce: 'pending' },
    onLinkHandled: nonce => handled.push(nonce)
  });
  delete view.initialChanged;
  let subscriptions = 0;
  view.workspace.subscribe = listener => {
    if (++subscriptions === 1) throw Error('unavailable');
    listener({ journal: { current: 'a', chats: [{ id: 'a', turns: [], draft: 'unsent', links: [] }] } });
    return () => {};
  };
  view.loadLocalHistory();
  view.initialChanged();
  render();
  assert.deepEqual(handled, []);
  assert.equal(byId('sessions'), undefined);
  const retry = byId('book-retry');
  retry.onClick(); retry.onClick(); render();
  assert.equal(subscriptions, 2);
  assert.deepEqual(handled, ['pending']);
  assert.equal(byId('book-retry'), undefined);
  assert.equal(byId('prompt').value.text, 'unsent');
  assert.equal(byId('open-reference:one').enabled, true);
  assert.equal(byId('send').enabled, false);
});

test('local settings checks coalesce and fail closed, and only explicit activation enables the bundle', async () => {
  const { view, byId, actions, render } = mount({
    selectedConnection: () => ({ model: 'saved' }), endpoints: [{ reference: 'old' }],
    library: {
      async refresh() { actions.push('catalog'); },
      async enableBundledTransform() { actions.push('enable'); view.catalog.entries[0].enabled = true; }
    },
    readApprovals: async revision => {
      actions.push('approvals-' + revision);
      if (revision === '1') throw Error('local read failed');
      return [{ reference: 'new' }];
    }
  });
  view.catalog.error = 'stale catalog';
  const first = view.checkService();
  view.checkService();
  render();
  assert.ok(byId('service-loading'));
  assert.equal(byId('prompt').enabled, true);
  assert.equal(byId('send').enabled, false);
  await first;
  render();
  assert.equal(view.endpoints.length, 0);
  assert.equal(byId('enable'), undefined);
  view.catalog.error = '';
  const retry = byId('service-retry');
  retry.onClick(); retry.onClick();
  await new Promise(setImmediate);
  render();
  assert.equal(view.endpoints.length, 0);
  assert.equal(byId('send').enabled, false);
  assert.equal(byId('connection').enabled, false);
  assert.equal(byId('model-picker').enabled, false);
  await view.enable();
  assert.deepEqual(actions, ['catalog', 'catalog', 'approvals-1']);
  view.catalog.revision = '2';
  view.catalog.entries[0].enabled = false;
  byId('service-retry').onClick();
  await new Promise(setImmediate);
  render();
  assert.equal(byId('service-retry'), undefined);
  assert.equal(byId('send').enabled, false);
  assert.equal(view.endpoints[0].reference, 'new');
  assert.deepEqual(actions, ['catalog', 'catalog', 'approvals-1', 'catalog', 'approvals-2']);
  byId('enable').onClick();
  await new Promise(setImmediate);
  render();
  assert.equal(byId('enable'), undefined);
  assert.equal(byId('send').enabled, true);
  assert.equal(actions.at(-1), 'enable');
});

test('digest failure leaves the conversation usable, and disabling during a model refresh blocks lookup', async () => {
  const { view, actions, render, byId } = mount({
    digest: '', selectedConnection: () => ({ model: 'configured' }),
    library: { async refresh() { actions.push('catalog'); view.catalog.entries[0].enabled = false; } }
  });
  await view.checkService();
  render();
  assert.ok(byId('service-retry'));
  assert.equal(byId('prompt').enabled, true);
  assert.equal(byId('enable'), undefined);
  assert.equal(byId('send').enabled, false);
  assert.deepEqual(actions, []);
  view.digest = 'fixture';
  view.serviceFailed = false;
  await assert.rejects(view.loadModelOptions({}, () => true), /CodexModelListUnavailable/);
  render();
  assert.deepEqual(actions, ['catalog']);
  assert.ok(byId('enable'));
  assert.equal(byId('model-picker').enabled, false);
});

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

test('long conversation titles can wrap inside the rail without shrinking its three controls', () => {
  for (const locale of ['de', 'fr', 'es', 'pt', 'ru', 'en']) {
    const { byId } = mount({ locale, openKeyboardOnFocus: false });
    const title = byId('title');
    assert.ok(title.value.includes('Codex'));
    assert.equal(title.bindTips, title.value);
    assert.deepEqual([title.layoutWeight, title.minFontSize, title.maxFontSize, title.maxLines], [1, 13, 16, 2]);
    for (const id of ['soft-keyboard', 'connection', 'close']) {
      assert.deepEqual([byId(id).width, byId(id).height], [48, 48]);
    }
  }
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
  assert.deepEqual(icon('session-menu', '会话管理', 0xe402, 20).bindMenu, ['manage']);
  icon('add-card', '添加卡片引用', 0xe0b1, 18);
  icon('long-edit', '展开输入框', 0xe45b, 16).onClick();
  assert.deepEqual(icon('actions', '卡片操作', 0xeeab, 17).bindMenu, ['active']);
  icon('model-picker', '选择模型 · chosen', 0xe098, 17).onClick();
  icon('new-session', '新建会话', 0xe047, 20).onClick();
  assert.deepEqual(actions, [['active', 'draft', true], ['model', 'active'], ['save', 'new-1']]);
  view.promptComposing = true;
  render();
  assert.equal(byId('long-edit').enabled, false);
  assert.equal(byId('actions').enabled, false);
});

test('a touch can create the session before the button receives focus, but blur still cancels delivery', () => {
  for (const when of ['before', 'after', 'blur', 'never']) {
    const h = mount({ openKeyboardOnFocus: false });
    const button = h.byId('new-session');
    button.onClick(); h.render();
    if (when === 'before') button.onFocus();
    h.byId('prompt').onAreaChange();
    if (when === 'after' || when === 'blur') button.onFocus();
    if (when === 'blur') button.onBlur();
    h.frame();
    assert.deepEqual(h.actions.slice(1), ['before', 'after'].includes(when) ? [['focus','codex-prompt']] : []);
  }
});

test('new conversation hands focus to the field on its first layout only, never to the previous draft', () => {
  const { view, byId, render, actions, frame } = mount({ openKeyboardOnFocus: false });
  const old = byId('prompt'), button = byId('new-session');
  assert.equal(button.focusOnTouch, true);
  button.onFocus();
  button.onClick();
  assert.equal(view.question, '');
  old.onAreaChange();
  render();
  assert.deepEqual(actions, [['save', 'new-1']]);
  const first = byId('prompt');
  first.onAreaChange(); first.onAreaChange(); frame();
  assert.deepEqual(actions, [['save', 'new-1'], ['focus', 'codex-prompt']]);
  button.onBlur();
  button.onFocus();
  button.onClick(); render();
  const second = byId('prompt');
  button.onClick(); render();
  second.onAreaChange(); byId('prompt').onAreaChange(); frame();
  assert.deepEqual(actions.slice(2), [['save', 'new-2'], ['save', 'new-3'], ['focus', 'codex-prompt']]);
});

test('new conversation never opens the system keyboard or steals focus on navigation or late layout', () => {
  for (const [initial, change] of [
    [{ openKeyboardOnFocus: true }], [{ softKeyboard: true }],
    [{}, h => { h.view.softKeyboard = true; }],
    [{}, h => { h.view.openKeyboardOnFocus = true; }],
    [{}, h => { h.byId('new-session').onBlur(); h.byId('new-session').onFocus(); }],
    [{}, h => { h.view.selectChat('active'); h.view.selectChat('new-1'); }],
    [{}, h => { h.view.active = false; h.view.activityChanged(); h.view.active = true; h.view.activityChanged(); }],
    [{}, h => { h.view.alive = false; }],
    [{}, h => { h.view.sessionDialog = {}; }],
    [{}, h => { h.view.focusedInput = 'reference'; }],
    [{}, h => { h.view.promptComposing = true; }],
  ]) {
    const h = mount({ openKeyboardOnFocus: false, ...initial });
    h.byId('new-session').onFocus(); h.byId('new-session').onClick(); h.render();
    assert.equal(h.view.journal.current, 'new-1');
    change?.(h);
    h.byId('prompt').onAreaChange(); h.frame();
    assert.ok(!h.actions.some(action => action[0] === 'focus'));
  }
});

test('failed draft flush or session save leaves the previous prompt and focus untouched', () => {
  for (const failure of [{ flushDraft: () => false }, { workspace: { save() { throw Error('write'); } } }]) {
    const h = mount({ openKeyboardOnFocus: false, ...failure });
    h.byId('new-session').onFocus(); h.byId('new-session').onClick(); h.render();
    h.byId('prompt').onAreaChange(); h.frame();
    assert.equal(h.view.journal.current, 'active');
    assert.equal(h.view.question, 'draft');
    assert.deepEqual(h.actions, []);
  }
});

test('running requests keep the stop button and lock model and connection changes', () => {
  const { icon, byId, actions } = mount({ runningChat: 'active', locale: 'en' });
  assert.equal(byId('connection').enabled, false);
  assert.equal(icon('model-picker', 'Choose model', 0xe098, 17).enabled, false);
  assert.equal(byId('send'), undefined);
  icon('stop', 'Stop', 0xe606, 15).onClick();
  assert.deepEqual(actions, ['stop']);
});

test('linked chips track renames and deletion while the original consent snapshot stays intact', () => {
  const snapshot = Object.freeze({ id: 'one', title: 'Saved title', source: 'private revision data' });
  const chat = { id: 'active', links: [snapshot], turns: [{ references: [snapshot] }] };
  const other = { id: 'elsewhere', links: [{ id: 'other' }], turns: [] };
  const titles = new Map([['one', 'Live name']]);
  const opened = [], lookedUp = [];
  const { view, nodes, byId, keys, render } = mount({
    journal: { current: chat.id, chats: [chat, other] },
    currentCardTitle(id) { lookedUp.push(id); return titles.get(id); },
    onOpenCard: id => opened.push(id),
    changeChat(id, update) { assert.equal(id, chat.id); Object.assign(chat, update); return true; }
  });
  const button = () => byId('open-reference:one');
  const title = () => nodes.find(node => node.type === 'Text' && node.parent === button()).value;
  assert.deepEqual(lookedUp, ['one']);
  assert.equal(title(), 'Live name');
  assert.equal(button().bindTips, '打开引用卡片 · 本轮可按需读取');
  assert.equal(button().enabled, true);
  const firstKey = keys.get('one');
  assert.ok(firstKey && !firstKey.includes(snapshot.source));
  button().onClick();
  assert.deepEqual(opened, ['one']);

  titles.set('one', 'Renamed');
  view.cardListRevision++;
  render();
  const renamedKey = keys.get('one');
  assert.notEqual(renamedKey, firstKey);
  assert.equal(title(), 'Renamed');
  assert.equal(byId('unlink:one').accessibilityText, '移除引用卡片 Renamed');
  assert.equal(byId('unlink:one').bindTips, '移除引用卡片 Renamed');
  titles.delete('one');
  button().onClick(); // Deletion can precede the next rendered frame.
  assert.deepEqual(opened, ['one']);
  view.cardListRevision++;
  render();
  assert.notEqual(keys.get('one'), renamedKey);
  assert.equal(title(), snapshot.title);
  assert.equal(button().bindTips, snapshot.title);
  assert.equal(button().enabled, false);
  assert.equal(byId('unlink:one').enabled, true);
  assert.equal(chat.links[0], snapshot);
  byId('unlink:one').onClick();
  render();
  assert.equal(button(), undefined);
  assert.equal(chat.links.length, 0);
  assert.equal(chat.turns[0].references[0], snapshot);
});

test('two chats retain distinct saved titles for the same unavailable card', () => {
  const chats = ['Original title', 'Later title'].map((title, index) => ({
    id: 'session-' + index, turns: [], links: [{ id: 'same', title, source: 'private source' }]
  }));
  const { view, byId, nodes, keys, render } = mount({
    journal: { current: chats[0].id, chats }, currentCardTitle: () => undefined
  });
  const check = expected => {
    const open = byId('open-reference:same');
    assert.equal(open.enabled, false);
    assert.equal(nodes.find(node => node.type === 'Text' && node.parent === open).value, expected);
    assert.equal(byId('unlink:same').accessibilityText, '移除引用卡片 ' + expected);
    assert.ok(!keys.get('same').includes('private source'));
    return keys.get('same');
  };
  const first = check('Original title');
  view.journal.current = chats[1].id;
  render();
  assert.notEqual(check('Later title'), first);
});
