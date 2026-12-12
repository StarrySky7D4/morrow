'use strict';
// Actual Index clicks, task admission and Workbench queue with controlled Rust replies.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT_PATH || process.env.HMOS_TYPESCRIPT ||
  'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { actualMethod, deferred, harness, plain, settle, source } = require('./index-business-test-harness.cjs');

const buttons = source.slice(source.indexOf('  private WorkspaceReconcile('), source.indexOf('  private StudioPrimaryScene('));
const click = buttons.match(/\.onClick\((\(\): void => \{[^\n]+\})\)/)?.[1];
assert.ok(click);
const methods = ['closeDetail', 'assistantReceiptVisible', 'workspaceNoticeText', 'detailReceiptText',
  'canReconcileWorkspace'].map(name => actualMethod(name)).join('\n');
const controller = vm.runInNewContext(ts.transpileModule(
  'class Controller { ' + methods + '\n button(original, assistant) { return ' + click + '; } }\nController;',
  { compilerOptions: { target: ts.ScriptTarget.ES2020 } }).outputText);

const unknown = { ok: false, error: 'timeout', effect: 'unknown', receipt_revision: '' };
const refused = { ok: false, error: 'conflict', effect: 'not_committed', receipt_revision: '' };
function fixture(t, answer) {
  const h = harness({ mode: 'edit' }), p = h.page, wires = [];
  t.after(() => h.dispose());
  const card = { ...plain(p.cards[0]), content_kind: 'v2', format_version: 2,
    tasks: [{ id: 'task-a', text: 'check', completion: 2 }] };
  for (const name of Object.getOwnPropertyNames(controller.prototype)) {
    if (name !== 'constructor') p[name] = controller.prototype[name];
  }
  Object.assign(p, { settingsPaneVisible: true, codexFace: true, settingsOpen: true, settingsPage: '设置',
    cards: [card], editorOpen: false, detailId: card.id, updateMarkdown() {} });
  h.setIntercept((wire, cmd, route) => {
    if (cmd.action !== 'task_toggle') return route();
    wires.push(wire);
    return answer(wires.length, card);
  });
  return { p, wires, submit: () => p.taskAction(card, card.tasks[0], true, '', p.editorInputEpoch) };
}

test('compact assistant reserves space before the conversation and reuses the workspace control', () => {
  const settings = source.slice(source.indexOf('  Settings(page: string)'), source.indexOf(".id('codex-settings-panel')"));
  assert.ok(/this\.assistantReceiptVisible\(\)[\s\S]+this\.WorkspaceNoticeContent\(true\)[\s\S]+codex-workspace-receipt[\s\S]+this\.CodexBody\(this\.codexWorkspace\)[\s\S]+layoutWeight\(1\)/.test(settings));
  const notice = source.slice(source.indexOf('  private WorkspaceNoticeContent('), source.indexOf('  private StudioTaskScene('));
  assert.ok(/Scroll\(\)[\s\S]+constraintSize\(\{ maxHeight:[\s\S]+this\.WorkspaceReconcile\(this\.pending, assistant\)/.test(notice));
  assert.ok(/!\(this\.settingsPaneVisible && this\.codexFace\)[\s\S]+this\.WorkspaceNoticeContent\(false\)/.test(notice));
  assert.match(buttons, /accessibilityDescription\(this\.workspaceNoticeText\(\)\).*enabled\(this\.canReconcileWorkspace\(original, assistant\)\)/);
});

test('after detail closes only an explicit click in the active surface can reconcile the original once', async t => {
  const gate = deferred();
  const { p, wires, submit } = fixture(t, n => n === 1 ? unknown : gate.promise);
  await submit();
  const original = wires[0];
  assert.ok(original);
  assert.equal(p.assistantReceiptVisible(), false);
  p.message = '已复制卡片文字';
  p.closeDetail();
  assert.equal(p.assistantReceiptVisible(), true);
  assert.match(p.workspaceNoticeText(), /尚未确认.*已复制卡片文字/);
  const retry = p.button(original, true);
  p.button(original, false)();
  for (const [key, value] of Object.entries({ foreground: false, ready: false, pageAlive: false, busy: true,
    codexFace: false, settingsPage: '插件管理', settingsOpen: false, settingsPaneVisible: false, settingsTransitionBusy: true,
    keyboardMenuAnchor: 'card-context:one', selectFieldMenu: 'stage', editorOpen: true, draftsOpen: true, detailId: 'other',
    attachmentPreviewOpen: true, studioClosing: 'detail', attachmentPreviewClosing: true, pending: original + ' ' })) {
    const previous = p[key];
    p[key] = value;
    assert.equal(p.canReconcileWorkspace(original, true), false, key);
    retry();
    p[key] = previous;
  }
  await settle();
  assert.deepEqual(wires, [original]);
  retry();
  retry();
  await settle();
  assert.deepEqual(wires, [original, original]);
  gate.resolve(refused);
  await settle();
  assert.equal(p.pending, '');
  assert.equal(p.assistantReceiptVisible(), true);
  assert.match(p.workspaceNoticeText(), /未提交.*conflict/);
  assert.equal(p.cards[0].tasks[0].completion, 2);
  retry();
  p.message = '';
  assert.equal(p.assistantReceiptVisible(), false);
  await settle();
  assert.equal(wires.length, 2);
});

test('a lost foreground reply keeps the same request accessible when switching back to the wide rail', async t => {
  const gate = deferred();
  const { p, wires, submit } = fixture(t, (n, card) => {
    if (n === 1) return gate.promise;
    const revision = String(Number(card.revision) + 1);
    return { ok: true, error: '', effect: 'committed', receipt_revision: revision, cards: [
      { ...card, revision, source: card.source + 'ab', tasks: [{ ...card.tasks[0], completion: 1 }] }] };
  });
  const running = submit();
  await settle();
  p.foreground = false;
  gate.resolve(refused);
  await running;
  p.foreground = true;
  p.locale = 'en';
  p.closeDetail();
  assert.match(p.workspaceNoticeText(), /not confirmed/);
  assert.equal(p.assistantReceiptVisible(), true);
  const original = wires[0], stale = p.button(original, true);
  p.settingsOpen = p.settingsPaneVisible = false;
  assert.equal(p.assistantReceiptVisible(), false);
  stale();
  await settle();
  assert.deepEqual(wires, [original]);
  p.button(original, false)();
  await settle();
  assert.deepEqual(wires, [original, original]);
  assert.equal(p.pending, '');
  assert.equal(p.message, '');
  assert.equal(p.cards[0].tasks[0].completion, 1);
});
