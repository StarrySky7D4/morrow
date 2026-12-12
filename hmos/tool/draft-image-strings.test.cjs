'use strict';
const test = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const { actualStrings, locales, uiPath } = require('./task-decision-i18n.cjs');
const { messages, uiText } = actualStrings();

// Verify the HMOS image insertion label and both save errors without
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
  '无法核对正文中的图片引用，请检查后再保存。': 'Couldn’t verify the image references in the body. Check them before saving.',
  '多张图片使用了相同的旧引用，请重新插入对应图片。': 'Several images share the same old reference. Reinsert the affected images.',
  '插入正文': 'Insert into body',
};

for (const locale of locales) {
  test('draft image insertion and reference errors have distinct translations in ' + locale, () => {
    const labels = ['另存附件', '移除附件', '系统预览'].map(key => uiText(key, locale));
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
