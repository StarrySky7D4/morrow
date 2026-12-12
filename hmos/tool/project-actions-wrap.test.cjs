'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const { uiText } = require('./task-decision-i18n.cjs').actualStrings();

// Run the production action branches, retaining their real labels, handlers,
// and ArkUI sizing attributes. Actual text metrics require a device.
const page = fs.readFileSync(path.join(__dirname, '../entry/src/main/ets/pages/Index.ets'), 'utf8');
const section = page.slice(page.indexOf('  SpecializedCard(c: CardView,'));
const inbox = section.slice(section.indexOf("if (this.section === '灵感')"), section.indexOf("if (this.section === '进行中')"));
const project = section.slice(section.indexOf("if (this.section === '进行中')"), section.indexOf('ForEach(c.tasks.slice(0, 3)'));
const next = project.slice(0, project.indexOf('{') + 1) + project.slice(project.indexOf('if (c.tasks.length === 0)')) + '}';
const render = new Function('c', 'view', 'tokens', [
  'const {FlexWrap, LengthMetrics, ButtonType, LayoutPolicy, Color, WordBreak, TextAlign, HitTestMode} = tokens;',
  (inbox + '\n' + next)
    .replace(/^(\s*)(Flex|Button|Row)\((.*)\) \{$/gm, '$1view("$2", $3, () => {')
    .replace(/^(\s*)}\./gm, '$1}).')
    .replace(/\bText\(/g, 'view("Text", '),
].join('\n'));

function fixture({ stage = '待整理', locale = 'de', editable = true, tasks = [] } = {}) {
  const nodes = [], calls = [], card = { id: 'abc', stage, tasks };
  const view = (kind, value, children) => {
    const node = { kind, value };
    nodes.push(node);
    children?.();
    const chain = new Proxy({}, { get: (_, key) => arg => { node[key] = arg; return chain; } });
    return chain;
  };
  const tokens = new Proxy({}, { get: () => new Proxy({}, { get: (_, key) => key === 'vp' ? n => n : key }) });
  const controller = {
    section: '灵感', fontFamily: 'Sample', t: label => uiText(label, locale),
    canChangeCard: item => editable && item === card, accent() {}, line() {}, round() {}, styleEdgeWidth() {},
    CardAttachmentHint() {}, Glyph() {},
    cardAction: (...args) => calls.push(args), openDetail: item => calls.push(['detail', item]),
  };
  render.call(controller, card, view, tokens);
  controller.section = '进行中';
  render.call(controller, card, view, tokens);
  const buttons = nodes.filter(node => node.kind === 'Button');
  return { card, calls, nodes, buttons, texts: nodes.filter(node => node.kind === 'Text') };
}

test('inbox and empty-project labels have no fixed line or height cap in long locales', () => {
  for (const locale of ['zh', 'fr', 'de', 'ru']) {
    const { nodes, buttons, texts } = fixture({ locale });
    assert.equal(nodes[0].value.wrap, 'Wrap');
    assert.equal(nodes[0].value.space.main, 8);
    assert.deepEqual(buttons.map(b => b.id), ['inbox-organize:abc', 'inbox-promote:abc', 'project-next-step:abc']);
    const expected = ['标记已整理', '转为项目', '打开项目，编辑下一步'].map(label => uiText(label, locale));
    assert.deepEqual(texts.map(t => t.value), expected);
    assert.deepEqual(buttons.map(b => b.accessibilityText), expected);
    for (const button of buttons) {
      assert.equal(button.height, 'wrapContent');
      assert.deepEqual(button.constraintSize, { minHeight: 36, maxWidth: '100%' });
    }
    for (const text of texts) {
      assert.equal(text.fontFamily, 'Sample');
      assert.equal(text.wordBreak, 'BREAK_WORD');
      assert.equal(text.maxLines, undefined);
      assert.equal(text.textOverflow, undefined);
    }
    assert.deepEqual(texts.slice(0, 2).map(t => t.flexShrink), [1, 1]);
  }
});

test('organize toggles the original card, promote changes category and only an empty project offers next steps', () => {
  for (const stage of ['待整理', '已整理']) {
    const { card, calls, buttons } = fixture({ stage });
    assert.equal(buttons[0].accessibilitySelected, stage === '已整理');
    for (const button of buttons) button.onClick();
    assert.deepEqual(calls, [[card, 'stage', stage === '已整理' ? '待整理' : '已整理'], [card, 'category'], ['detail', card]]);
    for (const call of calls) assert.ok(call.includes(card));
  }
  const readOnly = fixture({ editable: false, tasks: ['existing'] });
  assert.deepEqual(readOnly.buttons.map(b => b.enabled), [false, false]);
});
