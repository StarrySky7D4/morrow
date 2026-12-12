'use strict';
// Exercise Index's actual detail controls and Workbench queue with controlled replies.
// Layout assertions check the ArkUI source, not device rendering.
const assert = require('node:assert/strict');
const { test } = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT_PATH || process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { actualMethod, deferred, harness, plain, settle, source } = require('./index-business-test-harness.cjs');

const receipt = source.slice(source.indexOf('  private DetailReceipt('), source.indexOf('  private DetailFooter('));
const click = receipt.match(/\.onClick\((\(\): void => \{[^\n]+\})\)/)?.[1];
assert.ok(click, 'the actual retry button has an explicit click handler');
const helpers = ['detailReceiptText', 'compactDetailReceipt', 'canRetryDetail', 'canSelectDetailText',
  'workbenchMenuOpen', 'studioDialogHeight', 'closeDetail'].map(name => actualMethod(name)).join('\n');
const controller = vm.runInNewContext(ts.transpileModule(
  'class Detail { ' + helpers + '\n button(c, original) { return ' + click + '; } }\nDetail;',
  { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText);

function fixture(t, reply) {
  const h = harness({ mode: 'edit' }), p = h.page, wires = [];
  t.after(() => h.dispose());
  const card = { ...plain(p.cards[0]), content_kind: 'v2', format_version: 2,
    tasks: [{ id: 'task-a', text: 'next step', completion: 2 }] };
  for (const name of Object.getOwnPropertyNames(controller.prototype)) {
    if (name !== 'constructor') p[name] = controller.prototype[name];
  }
  Object.assign(p, { cards: [card], editorOpen: false, detailId: card.id, viewportHeight: 700, updateMarkdown() {} });
  h.setIntercept(async (wire, cmd, route) => {
    if (cmd.action !== 'task_toggle') return route();
    wires.push(wire);
    return reply(wires.length);
  });
  return { p, card, wires, submit: () => p.taskAction(card, card.tasks[0], true, '', p.editorInputEpoch) };
}

const refused = { ok: false, error: 'CAS conflict', effect: 'not_committed', receipt_revision: '' };
const unknown = { ok: false, error: 'timeout', effect: 'unknown', receipt_revision: '' };

test('notice and retry sit outside the scrolling task list in a bounded footer with keyboard traversal', () => {
  const detail = source.slice(source.indexOf('  Detail(c: CardView)'), source.indexOf('  private DetailUtilityActions('));
  const footer = source.slice(source.indexOf('  private DetailFooter('), source.indexOf('  private MarkdownSource('));
  assert.match(detail, /this\.DetailTaskPanel[\s\S]+\.id\('detail-scroll'\)[\s\S]+this\.DetailFooter\(c\)/);
  assert.doesNotMatch(detail, /detail-message|detail-task-retry/);
  assert.match(footer, /this\.DetailReceipt\(c\)[\s\S]+detail-primary-actions[\s\S]+flexShrink\(0\)/);
  assert.match(receipt, /if \(this\.pending\) \{ this\.DetailRetry\(c, this\.pending\)/);
  assert.match(receipt, /Scroll\(\)[\s\S]+detail-message'[\s\S]+constraintSize\(\{ maxHeight:[\s\S]+detail-message-scroll/);
  assert.match(receipt, /detail-task-retry[\s\S]+\.accessibilityDescription\(this\.detailReceiptText\(\)\)/);
  assert.match(receipt, /backward: this\.lastSavedTaskControl[\s\S]+forward: 'detail-copy'/);
  assert.match(source, /backward: 'detail-task-retry', forward: 'detail-done'/);
});

test('known refusal keeps the task intact, gives readable feedback and offers no replay', async t => {
  const { p, card, wires, submit } = fixture(t, () => refused);
  await submit();
  assert.match(p.detailReceiptText(), /未提交.*CAS conflict/);
  assert.equal(p.cards[0].tasks[0].completion, 2);
  assert.equal(p.pending, '');
  assert.equal(p.canRetryDetail(card, wires[0]), false);
  assert.equal(p.compactDetailReceipt(), false);
  p.viewportHeight = 340;
  assert.equal(p.compactDetailReceipt(), true);
  p.viewportHeight = 700;
  p.workspaceKeyboardVisible = true;
  assert.equal(p.compactDetailReceipt(), true);
  p.detailTaskRename = {};
  assert.equal(p.detailReceiptText(), '');
  assert.equal(p.compactDetailReceipt(), false);
});

test('unknown result only allows the captured original on the active detail, even on double click', async t => {
  const gate = deferred();
  const { p, card, wires, submit } = fixture(t, n => n === 1 ? unknown : gate.promise);
  await submit();
  const original = p.pending, retry = p.button(card, original);
  assert.equal(original, wires[0]);
  assert.match(p.detailReceiptText(), /timeout/);
  assert.equal(p.nextSavedTaskControl(card, card.tasks[0], '', p.editorInputEpoch), 'detail-task-retry');
  for (const patch of [{ foreground: false }, { pageAlive: false }, { ready: false }, { busy: true },
    { studioClosing: 'detail' }, { attachmentPreviewClosing: true }, { attachmentPreviewOpen: true },
    { selectFieldMenu: 'category' }, { keyboardMenuAnchor: 'detail-task' }, { detailTaskRename: {} },
    { selected: 'different' }, { detailId: 'different' }, { pending: original + ' ' }]) {
    const key = Object.keys(patch)[0], old = p[key];
    Object.assign(p, patch);
    assert.equal(p.canRetryDetail(card, original), false, key);
    retry();
    p[key] = old;
  }
  p.pending = JSON.stringify({ ...JSON.parse(original), id: 'different' });
  p.button(card, p.pending)();
  p.pending = original;
  p.message = '已复制卡片文字';
  assert.match(p.detailReceiptText(), /尚未确认.*已复制卡片文字/);
  await settle();
  assert.deepEqual(wires, [original]);
  retry();
  retry();
  await settle();
  assert.deepEqual(wires, [original, original]);
  gate.resolve(refused);
  await settle();
  assert.equal(p.pending, '');
  assert.match(p.detailReceiptText(), /CAS conflict/);
  retry();
  await settle();
  assert.deepEqual(wires, [original, original]);
});

test('a reply lost on background leaves a localized warning and a workspace check after close', async t => {
  const gate = deferred();
  const { p, card, wires, submit } = fixture(t, () => gate.promise);
  const running = submit();
  await settle();
  p.foreground = false;
  p.editorInputEpoch++;
  gate.resolve(refused);
  await running;
  assert.equal(p.message, '');
  assert.equal(p.canRetryDetail(card, wires[0]), false);
  p.foreground = true;
  p.locale = 'en';
  assert.match(p.detailReceiptText(), /not confirmed/);
  assert.equal(p.canRetryDetail(card, wires[0]), true);
  p.closeDetail();
  assert.equal(p.detailId, '');
  assert.match(p.t(p.message), /not confirmed/);
  assert.equal(p.canRetryDetail(card, wires[0]), false);
  assert.equal(p.pending, wires[0]);
  assert.equal(wires.length, 1);
});
