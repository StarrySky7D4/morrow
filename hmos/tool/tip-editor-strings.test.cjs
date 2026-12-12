'use strict';
const test = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const { actualStrings, locales, uiPath } = require('./task-decision-i18n.cjs');
const { messages, uiText } = actualStrings();

// The Windows test.58 editor and footer use inline labels in tip_list_editor.dart
// and component_material_page.dart. Render the new messages without external ARBs.
function generatedMessages() {
  const file = path.join(__dirname, 'generate-ui-strings.cjs');
  let output;
  const memory = {
    readFileSync: () => '{}',
    writeFileSync(destination, text) { assert.equal(destination, uiPath); output = text; },
  };
  vm.runInNewContext(fs.readFileSync(file, 'utf8'), {
    __dirname, process: { argv: [], env: {} },
    require: name => name === 'node:fs' ? memory : require(name),
  }, { filename: file });
  return JSON.parse(output.slice(output.indexOf('= {') + 2, output.lastIndexOf('};') + 1));
}

const generated = generatedMessages();
const editor = {
  '把此刻想做的小事留在这里。修改或排序不会打乱已完成状态。': 'Make room for little things. Editing and reordering preserve completion.',
  '一句一张卡片，按顺序轮换。写下你想看见的话。': 'One thought per card, shown in order. Make these words your own.',
  '还没有文案。添加一条，或直接保存以恢复默认。': 'Add a tip, or save an empty list to restore defaults.',
  '添加一条': 'Add a tip',
  '正在保存': 'Saving',
  '保存设置': 'Save changes',
};
const limit = '已超出 16000 字符，请缩短内容后再应用。';
const shared = [
  '提示文案', '小事清单', '小事', '提示', '恢复默认', '上移', '下移', '删除此条', '拖拽排序',
  '写下一句话…', '底部短句', '空白条目会忽略 · 保存后生效', '取消',
  '保存未确认，编辑内容仍保留。每处最多 100 条、16000 字符。',
];

function checked(key, locale, inline = true) {
  const label = uiText(key, locale);
  if (locale === 'zh') assert.equal(label, key);
  else {
    assert.ok(messages[locale][key]?.trim(), locale + '/' + key);
    if (inline) assert.equal(generated[locale][key], label);
    if (locale !== 'ja') assert.doesNotMatch(label, /[\u4e00-\u9fff]/u);
  }
  return label;
}

for (const locale of locales) {
  test('tip editor descriptions, row controls, length limit and apply state in ' + locale, () => {
    for (const key of shared) checked(key, locale, false);
    for (const [key, reference] of Object.entries(editor)) {
      const label = checked(key, locale);
      if (locale === 'en') assert.equal(label, reference);
    }
    assert.equal(checked(limit, locale).replace(/\D/g, ''), '16000');
    assert.doesNotMatch(uiText('添加一条', locale), /[+＋]/u);
    for (const [left, right] of [['上移', '下移'], ['保存设置', '正在保存'], ['添加一条', '恢复默认'], ['提示', '小事']]) {
      assert.notEqual(uiText(left, locale), uiText(right, locale));
    }
  });
}

test('Codex linked card distinguishes opening on demand from removing the reference', () => {
  const hint = '打开引用卡片 · 本轮可按需读取';
  for (const locale of locales) {
    const label = checked(hint, locale);
    assert.match(label, /\S · \S/u);
    assert.notEqual(label, uiText('移除引用卡片', locale));
  }
  assert.equal(uiText(hint, 'en'), 'Open linked card · available on demand for this turn');
});
