'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { resolve } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

const source = file => readFileSync(resolve(__dirname, '../entry/src/main/ets', file + '.ets'), 'utf8');
const containers = ['Row', 'Column', 'Scroll', 'List', 'ListItem', 'Button', 'Flex'];
// Exercise the actual ArkUI conditions and callbacks. Record child hierarchy and
// sizing properties, not device layout or typography measurements.
function component(name) {
  const text = source('pages/' + name);
  const file = ts.createSourceFile(name + '.ets', text, ts.ScriptTarget.Latest, true,
    ts.ScriptKind.ETS, { ets: { components: containers } });
  assert.deepEqual(file.parseDiagnostics, []);
  const declaration = file.statements.find(n => n.name?.text === name);
  const methods = declaration.members.filter(ts.isMethodDeclaration).map(member => {
    const start = member.name.getStart(file);
    let body = text.slice(start, member.end);
    const edits = [];
    function visit(n) {
      if (ts.isEtsComponentExpression(n) && n.body) {
        edits.push([n.body.getStart(file) - start, '.children(() => '], [n.body.end - start, ')']);
      }
      ts.forEachChild(n, visit);
    }
    visit(member);
    for (const [at, value] of edits.sort((a,b) => b[0] - a[0])) body = body.slice(0, at) + value + body.slice(at);
    return body;
  });
  return 'export class ' + name + '{\n' + methods.join('\n') + '\n}';
}
const assist = source('model/CodexAssist');
const gate = ts.createSourceFile('assist.ts', assist, ts.ScriptTarget.Latest, true)
  .statements.find(n => n.name?.text === 'canReviewCodexOriginal');
const code = ts.transpileModule([source('model/CodexText'), source('model/UiStrings'), gate.getText(),
  component('CodexTranscript'), component('CodexMessageDialog')].join('\n'), {
  reportDiagnostics: true, compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
});
assert.deepEqual(code.diagnostics, []);

function mount(name, properties) {
  const nodes = [], timers = [];
  let parent;
  const env = {
    exports: {}, alpha: c => c, setTimeout: f => timers.push(f),
    LazyForEach: (data, draw) => data.items.forEach(draw)
  };
  for (const kind of ['Color', 'FontWeight', 'ButtonType', 'TextAlign', 'CopyOptions', 'WordBreak', 'ItemAlign',
    'TextOverflow', 'HorizontalAlign', 'FlexWrap', 'BarState', 'EdgeEffect', 'ScrollAlign', 'Alignment']) {
    env[kind] = new Proxy({}, { get: (_, value) => value });
  }
  for (const type of [...containers, 'Text', 'TextArea', 'StyledInputFrame', 'CodexCompletedReply']) env[type] = value => {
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
  vm.runInNewContext(code.outputText, env);
  const view = Object.assign(new env.exports[name](), { locale: 'zh', family: 'custom', openKeyboardOnFocus: true,
    preview: '', live: true, following: true, followTimer: -1, busy: false, composing: false }, properties);
  if (name === 'CodexMessageDialog') view.aboutToAppear();
  function render() { nodes.length = 0; view.build(); }
  render();
  const byId = id => nodes.find(n => n.id === 'codex-' + id);
  function glyph(id, label, point, size, target) {
    const button = byId(id);
    const icon = nodes.find(n => n.parent === button && n.fontFamily === 'MorrowIcons');
    assert.deepEqual([button.accessibilityText, button.bindTips, button.width, button.height], [label, label, target, target]);
    assert.deepEqual([icon.value.codePointAt(0), icon.fontSize, icon.accessibilityLevel], [point, size, 'no']);
    return button;
  }
  return { view, nodes, byId, glyph, timers, render };
}

const question = '🧪'.repeat(419) + '界' + 'x'.repeat(1000);
function turn(props = {}) {
  return { number: 1, question, references: [], state: 'complete', answer: '**reply**', error: '', ...props };
}
function transcript(item, props = {}) {
  const actions = [];
  const page = mount('CodexTranscript', {
    data: { items: [item], totalCount: () => 1 }, onReadQuestion: t => actions.push(t.question),
    onCopyAnswer: text => actions.push(text), onReview: (t, create) => actions.push([t.number, create]),
    errorMessage: error => 'notice ' + error, ...props
  });
  return { ...page, actions };
}

test('long question preview opens the full original and reply actions preserve review eligibility', () => {
  const item = turn({ action: 'codex.assist.rewrite', references: [{ title: 'Source', source: 'revision' }], readSource: 'revision' });
  const { nodes, actions, byId, render, view, glyph } = transcript(item, { locale: 'en' });
  assert.equal(byId('question:1').value, '🧪'.repeat(419) + '界…');
  assert.equal(byId('question:1').copyOption, 'LocalDevice');
  assert.equal(byId('question:1').parent.margin.bottom, 0);
  assert.equal(byId('turn-references:1').margin.bottom, 9);
  assert.equal(byId('turn-references:1').maxLines, 2);
  assert.equal(byId('transcript').value.space, undefined);
  assert.equal(byId('full-question:1').value, 'Read full question');
  byId('full-question:1').onClick();
  assert.equal(nodes.find(n => n.type === 'CodexCompletedReply').value.text, item.answer);
  glyph('copy-answer:1', 'Copy answer', 0xef7f, 15, 40).onClick();
  assert.equal(byId('draft:1').value, 'Review in new draft');
  byId('draft:1').onClick();
  byId('review-original:1').onClick();
  assert.deepEqual(actions, [question, item.answer, [1, true], [1, false]]);
  view.busy = true;
  render();
  assert.equal(byId('draft:1').enabled, false);
  assert.equal(byId('review-original:1').enabled, false);
  delete item.readSource;
  render();
  assert.equal(byId('review-original:1'), undefined);
  assert.equal(byId('draft:1').value, 'Review in new draft');
  item.question = 'x'.repeat(1800);
  item.references = [];
  render();
  assert.equal(byId('question:1').parent.margin.bottom, 9);
  assert.equal(byId('full-question:1'), undefined);
  assert.equal(byId('review-original:1'), undefined);
});

test('partial replies stay copyable without draft actions and interruptions retain the confirmation warning', () => {
  const item = turn({ state: 'sending', answer: '' });
  const { actions, byId, view, render } = transcript(item);
  assert.equal(byId('turn-status:1').value, '等待回答…');
  assert.equal(byId('copy-answer:1'), undefined);
  view.preview = 'partial';
  render();
  assert.equal(byId('turn-status:1').value, '正在回答');
  assert.equal(byId('answer:1').copyOption, 'LocalDevice');
  byId('copy-answer:1').onClick();
  assert.deepEqual(actions, ['partial']);
  item.answer = 'last saved';
  for (const [state, error, label] of [['stopped', 'CodexStopped', '已停止'], ['failed', '', '请求失败'],
    ['failed', 'Example', 'notice Example'], ['interrupted', 'CodexUnconfirmedRequest', '上次生成已中断 · notice CodexUnconfirmedRequest']]) {
    Object.assign(item, { state, error });
    render();
    assert.equal(byId('turn-status:1').value, label);
    assert.equal(byId('answer:1').value, 'last saved');
    assert.equal(byId('draft:1'), undefined);
    assert.equal(byId('review-original:1'), undefined);
  }
});

test('viewport changes follow the newest reply only when visible and still reading the bottom', () => {
  const calls = [];
  const { byId, timers, view } = transcript(turn(), { scroller: { scrollToIndex: (...args) => calls.push(args) } });
  const resize = height => byId('transcript').onAreaChange({}, { height });
  resize(400);
  resize(210);
  assert.equal(timers.length, 1);
  timers.shift()();
  assert.deepEqual(calls, [[0, false, 'END']]);
  resize(210);
  assert.equal(timers.length, 0);
  resize(400);
  resize(0);
  timers.shift()();
  assert.equal(calls.length, 1);
  view.following = false;
  resize(310);
  assert.equal(timers.length, 0);
});

test('full question reader preserves the entire selectable question in its own scroll', () => {
  let closed = false;
  const { byId, glyph } = mount('CodexMessageDialog', { text: question, locale: 'en', onDone: () => closed = true });
  assert.equal(byId('long-title').value, 'Full question');
  assert.equal(byId('long-question').parent, byId('long-scroll'));
  assert.equal(byId('long-question').value, question);
  assert.equal(byId('long-question').copyOption, 'LocalDevice');
  assert.equal(byId('long-field'), undefined);
  glyph('long-close', 'Done', 0xe156, 24, 48).onClick();
  assert.equal(closed, true);
});

test('expanded editor defers IME composition and lets users retry saving without losing their changes', () => {
  let saves = 0;
  const edits = [];
  const { byId, glyph, render } = mount('CodexMessageDialog', { text: 'old', edit: true,
    onDone: () => ++saves === 2, onEdit: value => edits.push(value) });
  const done = glyph('long-close', '完成', 0xe156, 24, 48);
  assert.equal(byId('long-field').defaultFocus, true);
  byId('long-field').onChange('oldni', { value: 'ni' });
  render();
  assert.equal(byId('long-close').enabled, false);
  done.onClick();
  assert.deepEqual(edits, []);
  assert.equal(saves, 0);
  byId('long-field').onChange('old你');
  render();
  assert.deepEqual(edits, ['old你']);
  byId('long-close').onClick();
  render();
  assert.equal(byId('long-save-failed').value, '草稿未能保存，请重试。');
  assert.equal(byId('long-field').value.text, 'old你');
  byId('long-close').onClick();
  render();
  assert.equal(byId('long-save-failed'), undefined);
  assert.equal(saves, 2);
});
