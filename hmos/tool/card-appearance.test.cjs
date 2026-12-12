'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');

function loadModel(name, dependencies = {}) {
  const file = path.resolve(__dirname, '../entry/src/main/ets/model', name + '.ets');
  const script = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 },
  }).outputText;
  const exports = {};
  vm.runInNewContext(script, { exports, require: id => dependencies[id] }, { filename: file });
  return exports;
}

const { cardGlyph, cardBadgePaint } = loadModel('CardAppearance', {
  './Appearance': loadModel('Appearance'), './CardDefaults': loadModel('CardDefaults')
});

test('card icons follow Flutter Idea.icons and unknown indices use its first glyph', () => {
  assert.deepEqual([0, 1, 2, 3].map(cardGlyph), [0xeea9, 0xf3bb, 0xf5c9, 0xf4c7]);
  for (const index of [undefined, -1, 0.5, 4, 65535]) assert.equal(cardGlyph(index), 0xeea9);
});

test('old HMOS cards and missing receipt fields use the Flutter create color', () => {
  for (const color of [undefined, 0, -1, 0x100000000]) {
    assert.equal(cardBadgePaint(color, false).icon, '#ff9d87d4');
  }
});

test('card badges preserve ARGB foreground opacity and match Flutter light and dark blends', () => {
  const light = cardBadgePaint(0xff4080c0, false);
  assert.equal(light.icon, '#ff4080c0');
  assert.equal(light.category, '#ff366ca1');
  const dark = cardBadgePaint(0x804080c0, true);
  assert.equal(dark.icon, '#a679a6d3');
  assert.equal(dark.category, '#b38cb3d9');
  assert.equal(dark.iconBackground, '#264080c0');
  assert.equal(dark.categoryBackground, '#1a4080c0');
});

test('plugin secondary takes precedence over custom accent and the original card tone', () => {
  const red = 0xffff0000;
  assert.equal(cardBadgePaint(red, false, undefined, undefined, 100).icon, '#ff363636');
  assert.equal(cardBadgePaint(red, false, undefined, '#102030', 100).icon, '#ff102030');
  assert.equal(cardBadgePaint(red, false, '#405060', '#102030', 100).icon, '#ff405060');
});
