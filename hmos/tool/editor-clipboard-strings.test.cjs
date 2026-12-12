'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { actualStrings, locales, uiPath } = require('./task-decision-i18n.cjs');
const { messages, uiText } = actualStrings();

// The platform-specific limits and outcomes must survive regeneration even
// without a Flutter equivalent. Capture the generator's output in memory.
function generateClipboardStrings() {
  const generator = path.join(__dirname, 'generate-ui-strings.cjs');
  let output;
  const files = {
    readFileSync: () => '{}',
    writeFileSync(filename, source) {
      assert.equal(filename, uiPath);
      output = source;
    },
  };
  const context = { __dirname, process: { argv: [], env: {} },
    require: id => id === 'node:fs' ? files : require(id) };
  vm.runInNewContext(fs.readFileSync(generator, 'utf8') + '\nthis.keys = Object.keys(editorClipboard);', context);
  const generated = JSON.parse(output.slice(output.indexOf('= {') + 2, output.lastIndexOf('};') + 1));
  return { generated, keys: context.keys };
}
const { generated, keys } = generateClipboardStrings();
const support = '支持 Markdown、Office 富文本与表格、截图和文件。最多 20 个附件，导入暂存区共用 64 MiB，含恢复记录。';
const full = '附件导入缓存已达到 64 MiB，请先处理已有附件。';
const tooLarge = '附件超过暂存区剩余额度，请选取较小文件或先处理已有附件。';
const targets = ['标题', '正文', '待办输入', '假设', '结论'];
const controls = [
  ...targets, '粘贴至{target}', '正在处理附件…', '正在读取粘贴内容…', '正在导入附件…', '停止后续导入',
  '剪贴板读取未获授权，请再次点击粘贴按钮。', '有一项剪贴板内容无法读取，其余可读内容已保留。',
];
const outcomes = [
  support, full, tooLarge, '内容已保留', '内容已保留 · {target}', '内容已保留 · 附件 {count}',
  '内容已保留 · {target} · 附件 {count}', '粘贴已停止 · 已确认附件 {count}',
  '剪贴板中没有可读取的内容。', '表格已转换，原始 TSV 已保留。',
  '正文剩余空间不足，未能内嵌的图片已保留为附件。', '请先完成输入法候选，再粘贴内容。',
  '文字选区无法确认，请重新选择插入位置。', '附件剩余位置不足，文字和附件均未开始加入。',
  '已保留 {name} 原件，转换未完成：{reason}', '剪贴板格式 {type} 未读取：{reason}',
  '剪贴板文件引用无法读取：{reason}', '文字规则未确认，图片已保留为附件：{reason}',
  '系统剪贴板文件无法打开或读取：{reason}', '附件导入尚未确认：{reason}',
  '草稿发生变化，后续附件未开始导入。', '附件已保留，后续附件未开始导入。', '附件准备失败，后续附件未开始导入。',
  '一次粘贴最多读取 20 条记录，未截断内容。', '剪贴板原件超过剩余附件预算。',
];
// Changes to the static failure reasons of either workflow must be reflected
// in each locale. Ignore protocol fields and Markdown image labels.
for (const model of ['ClipboardPaste.ets', 'AttachmentImportSelection.ets']) {
  const source = fs.readFileSync(path.join(path.dirname(uiPath), model), 'utf8');
  for (const match of source.matchAll(/'([^'\n]+。)'/g)) outcomes.push(match[1]);
}
const placeholders = text => (text.match(/\{\w+\}/g) || []).sort();
for (const locale of locales) {
  test('editor clipboard support, limits and paste outcomes in ' + locale, () => {
    const t = key => uiText(key, locale);
    for (const key of new Set([...controls, ...outcomes, ...keys])) {
      const text = t(key);
      if (locale === 'zh') { assert.equal(text, key); continue; }
      assert.ok(messages[locale][key]?.trim(), key);
      assert.deepEqual(placeholders(text), placeholders(key), key);
      if (locale !== 'ja') assert.doesNotMatch(text, /[\u4e00-\u9fff]/, key);
      if (!controls.includes(key)) assert.equal(generated[locale][key], text, key);
    }
    assert.match(t(support), /Markdown.*Office/);
    assert.deepEqual(t(support).match(/\d+(?: MiB)?/g), ['20', '64 MiB']);
    assert.match(t(full), /64 MiB/);
    // Space used by other imports and recovery data varies with each selection.
    assert.doesNotMatch(t(tooLarge), /\d+\s*(?:MiB|MB)/);
    assert.notEqual(t(tooLarge), t(full));
    assert.notEqual(t(tooLarge), t('附件准备失败，后续附件未开始导入。'));
    assert.notEqual(t('正在处理附件…'), t('正在读取粘贴内容…'));
    assert.notEqual(t('内容已保留 · 附件 {count}'), t('粘贴已停止 · 已确认附件 {count}'));
    assert.equal(new Set(targets.map(t)).size, targets.length);
    for (const field of targets) {
      const result = t('内容已保留 · {target} · 附件 {count}').replace('{target}', t(field)).replace('{count}', '1/2');
      assert.ok(result.includes(t(field)) && result.includes('1/2'));
    }
  });
}
