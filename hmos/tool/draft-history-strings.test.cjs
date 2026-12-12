'use strict';
const test = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const { actualStrings, locales, uiPath } = require('./task-decision-i18n.cjs');
const { messages, uiText } = actualStrings();

// These outcomes are specific to HMOS. Check the inline translations without
// reading Flutter catalogs or writing the generated file to the checkout.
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
const outcomes = {
  '已核对，原记录尚未归档。': 'Checked. The original record hasn’t been archived yet.',
  '原记录已由其他操作归档。': 'Another operation archived the original record.',
  '核对归档结果': 'Check archive status',
};

for (const locale of locales) {
  test('draft archive verification distinguishes outcomes and the check action in ' + locale, () => {
    const labels = ['草稿已归档。', '归档结果尚未确认，请刷新核对原记录。'].map(key => uiText(key, locale));
    for (const [key, english] of Object.entries(outcomes)) {
      const label = uiText(key, locale);
      if (locale === 'zh') assert.equal(label, key);
      else {
        assert.ok(messages[locale][key]?.trim(), locale + '/' + key);
        assert.equal(generated[locale][key], label);
        assert.notEqual(label, key);
        if (locale === 'en') assert.equal(label, english);
        if (locale !== 'ja') assert.doesNotMatch(label, /[\u4e00-\u9fff]/u);
      }
      labels.push(label);
    }
    assert.equal(new Set(labels).size, labels.length);
  });
}
