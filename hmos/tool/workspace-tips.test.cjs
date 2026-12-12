'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const { TipTexts, snapshot, plain, defaultDailyTipIds, tipCompletion, workspaceTipItems, replaceWorkspaceTips, moveTipItem,
  maxTipTextLength, tipTextOverflow, moveTipRelative,
  decodeAppearancePreferences: decode, encodeAppearancePreferences: encode } = require('./appearance-preferences-test-harness.cjs');

test('defaults use Flutter order and locale while custom tips remain literal', () => {
  const defaults = new TipTexts();
  assert.equal(workspaceTipItems(defaults, 'corner-tips', 'zh').length, 8);
  assert.equal(workspaceTipItems(defaults, 'corner-tips', 'en')[0].text, 'Not every idea has to be useful.\nSome simply make today more interesting.');
  assert.equal(workspaceTipItems(defaults, 'footer', 'zh').length, 10);
  assert.equal(workspaceTipItems(defaults, 'footer', 'en')[1].text, 'Jot down a thought. You can organize it later.');
  for (const locale of ['en', 'ja', 'ko', 'de', 'fr', 'es', 'pt', 'ru']) {
    const daily = workspaceTipItems(defaults, 'daily', locale);
    assert.deepEqual(Array.from(daily, row => row.id), Array.from(defaultDailyTipIds));
    assert.notEqual(daily[0].text, defaultDailyTipIds[0]);
  }
  const texts = replaceWorkspaceTips(defaults, 'footer', [{ id: 'one', text: '  没有紧迫的事。给好奇心一点时间。  ' }, { id: 'blank', text: ' ' }], '');
  assert.equal(workspaceTipItems(texts, 'footer', 'en')[0].text, '没有紧迫的事。给好奇心一点时间。');
  assert.equal(workspaceTipItems(texts, 'footer', 'en').length, 1);
  assert.equal(workspaceTipItems(replaceWorkspaceTips(texts, 'footer', [], ''), 'footer', 'ja').length, 10);
});

test('tip length preflight matches saved UTF-16 limits including separators, whitespace and embedded newlines', () => {
  const defaults = new TipTexts();
  const corner = workspaceTipItems(defaults, 'corner-tips', 'en')[0];
  assert.match(corner.text, /\n/);
  const atLimit = '😀'.repeat(maxTipTextLength / 2);
  for (const scope of ['daily', 'footer', 'corner-tips']) {
    const daily = scope === 'daily';
    const first = daily ? '水' : corner.text;
    const rest = 'x'.repeat(maxTipTextLength - first.length - 1);
    for (const [lines, caption, overflow] of [
      [[], atLimit, false],
      [[atLimit], atLimit, false],
      [[atLimit, ''], '', true],
      [[first, rest], '', false],
      [[first, rest + ' '], '', true],
      [[' ', rest, first], '', true],
      [['ok'], atLimit + '!', daily],
    ]) {
      const rows = Object.freeze(lines.map((text, i) => Object.freeze({ id: defaultDailyTipIds[i], text })));
      assert.equal(tipTextOverflow(rows, daily, caption), overflow);
      const save = () => replaceWorkspaceTips(defaults, scope, rows, caption);
      if (overflow) assert.throws(save, /Invalid tip/);
      else assert.doesNotThrow(save);
      assert.deepEqual(rows.map(row => row.text), lines);
    }
  }
});

test('relative drops resolve stable IDs on both sides and preserve each row even with identical labels', () => {
  const rows = Object.freeze(['a', 'b', 'c', 'd'].map(id => Object.freeze({ id, text: 'same' })));
  for (const source of rows) for (const target of rows) for (const after of [false, true]) {
    const expected = rows.slice();
    if (source !== target) {
      expected.splice(expected.indexOf(source), 1);
      expected.splice(expected.indexOf(target) + Number(after), 0, source);
    }
    const result = moveTipRelative(rows, source.id, target.id, after);
    assert.equal(result === rows, expected.every((row, i) => row === rows[i]));
    assert.equal(result.length, rows.length);
    expected.forEach((row, i) => assert.equal(result[i], row));
  }
  assert.equal(moveTipRelative(rows, 'old', 'a', true), rows);
  assert.equal(moveTipRelative(rows, 'a', 'missing', false), rows);
  assert.equal(moveTipRelative(rows, 'a', 'd', undefined), rows);
  for (const id of ['a', 'b', 'd', '', ' ']) {
    const invalid = [...rows, { id, text: 'stale row' }];
    assert.equal(moveTipRelative(invalid, 'a', 'd', true), invalid);
  }
});

test('daily row rename and reordering preserve completion identities and opaque metadata', () => {
  const first = { id: defaultDailyTipIds[0], text: '水' };
  const second = { id: 'daily:' + 'b'.repeat(32), text: '另一个小步骤' };
  const original = snapshot({ daily: [first.id, second.id, 'future-key'], tipTexts: Object.assign(new TipTexts(), { daily: [first, second], footer: ['keep'] }) });
  const raw = JSON.stringify(original).replace('"caption":""', '"caption":"","opaque":{"large":900719925474099312345}')
    .replace('"text":"水"', '"text":"水","metadata":900719925474099312345');
  const loaded = decode(raw);
  const renamed = moveTipItem([{ ...first, text: '  喝一杯温水  ' }, second], second.id, 0);
  loaded.tipTexts = replaceWorkspaceTips(loaded.tipTexts, 'daily', renamed, '  收尾  ');
  const encoded = encode(loaded, raw);
  assert.match(encoded, /"opaque":\{"large":900719925474099312345\}/);
  assert.match(encoded, /"text":"喝一杯温水","metadata":900719925474099312345/);
  const reopened = decode(encoded);
  assert.deepEqual(plain(reopened.tipTexts.daily), [second, { ...first, text: '喝一杯温水' }]);
  assert.deepEqual(plain(reopened.tipTexts.footer), ['keep']);
  assert.equal(reopened.tipTexts.caption, '收尾');
  assert.deepEqual(plain(tipCompletion(reopened.daily, [first.id])), [first.id, 'future-key']);
});

test('invalid rows, duplicate JSON properties and oversized text cannot replace saved tips', () => {
  const empty = new TipTexts();
  const id = defaultDailyTipIds[0];
  for (const rows of [[{ id, text: 'a' }, { id, text: 'b' }], [{ id: 'stale index', text: 'a' }], [{ id, text: 'first\nsecond' }]]) {
    assert.throws(() => replaceWorkspaceTips(empty, 'daily', rows, ''), /Invalid daily/);
  }
  assert.throws(() => replaceWorkspaceTips(empty, 'daily', [], 'line 1\nline 2'), /Invalid tip/);
  assert.doesNotThrow(() => replaceWorkspaceTips(empty, 'footer', [{ id, text: '😀'.repeat(8000) }], ''));
  assert.throws(() => replaceWorkspaceTips(empty, 'footer', [{ id, text: '😀'.repeat(8001) }], ''), /Invalid tip/);
  assert.throws(() => replaceWorkspaceTips(empty, 'footer', Array.from({ length: 101 }, () => ({ id, text: 'test' })), ''), /Invalid tip/);
  assert.throws(() => decode(JSON.stringify(snapshot()).replace('"caption":""', '"caption":"","caption":"again"')), /Duplicate/);
});

test('actual rotation waits 14 seconds, keeps lyrics authoritative and stops with reduced motion or removal', () => {
  const file = path.resolve(__dirname, '../entry/src/main/ets/pages/RotatingTip.ets');
  const source = fs.readFileSync(file, 'utf8');
  const logic = source.slice(0, source.indexOf('\n  build()')).replaceAll(/@Watch\('[^']+'\)|@Component|@Prop|@State/g, '')
    .replace('export struct RotatingTip', 'export class RotatingTip') + '\n}';
  const compiled = ts.transpileModule(logic, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } });
  const timers = new Map();
  let latestTimer = 0;
  const context = { exports: {},
    setInterval(callback, duration) { assert.equal(duration, 14000); timers.set(++latestTimer, callback); return latestTimer; },
    clearInterval(handle) { assert.ok(timers.delete(handle)); }
  };
  vm.runInNewContext(compiled.outputText, context);
  const component = Object.assign(new context.exports.RotatingTip(), { lines: ['first', 'second'], rotationEnabled: true });
  const tick = () => [...timers.values()].forEach(callback => callback());
  component.aboutToAppear();
  assert.equal(component.currentText(), 'first');
  tick();
  assert.equal(component.currentText(), 'second');
  component.overrideText = 'lyric';
  tick();
  assert.equal(component.currentText(), 'lyric');
  component.overrideText = undefined;
  assert.equal(component.currentText(), 'second');
  component.lines = ['first', 'second']; component.linesChanged();
  assert.equal(component.currentText(), 'second');
  component.rotationEnabled = false; component.syncTimer();
  assert.equal(timers.size, 0);
  component.lines = ['new first', 'new second']; component.linesChanged();
  assert.equal(component.currentText(), 'new first');
  component.rotationEnabled = true; component.syncTimer();
  assert.equal(timers.size, 1);
  component.aboutToDisappear();
  assert.equal(timers.size, 0);
});
