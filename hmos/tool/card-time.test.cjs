'use strict';
const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs'), path = require('node:path'), vm = require('node:vm');
const ts = require(process.env.HMOS_TYPESCRIPT || 'C:/Program Files/Huawei/DevEco Studio/sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const root = path.resolve(__dirname, '../entry/src/main/ets');
function read(file) { return fs.readFileSync(path.join(root, file + '.ets'), 'utf8'); }
function compile(source, env = {}) {
  const mod = ts.transpileModule(source, { reportDiagnostics: true, compilerOptions: {
    target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS
  } });
  assert.deepEqual(mod.diagnostics.map(d => d.messageText), []);
  const exports = {};
  vm.runInNewContext(mod.outputText, { exports, Date, Intl, ...env });
  return exports;
}
const strings = compile(read('model/UiStrings'));
const times = compile(read('model/CardTime'), { require(name) { assert.equal(name, './UiStrings'); return strings; } });
const { cardCreationMillis } = compile(read('model/CardDefaults'));
const { cardTimeLabel } = times;
const locales = compile(read('model/UiLocale')).uiLanguages;
const base = new Date(2026, 9, 22, 8, 12, 35).getTime(), minute = 60_000;

test('only canonical supported creation instants can replace a card stage', () => {
  for (const raw of [undefined, null, 1, false, [], '', '0', '-1', '1e2', ' 32', '12\n', '0001', '10.1', '253402300800000']) {
    assert.equal(cardCreationMillis(raw), undefined);
  }
  for (const value of [1, base, 253402300799999]) assert.equal(cardCreationMillis(String(value)), value);
});

test('current time, elapsed minutes and hours use all nine interface languages and the next true boundary', () => {
  assert.equal(locales.length, 9);
  for (const locale of locales) {
    const relative = new Intl.RelativeTimeFormat(locale);
    for (const [minutes, text, next] of [
      [0, strings.uiText('刚刚', locale), 1],
      [1, relative.format(-1, 'minute'), 2],
      [10, relative.format(-10, 'minute'), 11],
      [59, relative.format(-59, 'minute'), 60],
      [60, relative.format(-1, 'hour'), 120],
      [180, relative.format(-3, 'hour'), 240]
    ]) {
      const now = base + minutes * minute + 500;
      const result = cardTimeLabel(base, now, locale, false);
      assert.equal(result.text, text);
      assert.equal(result.refreshAt, base + next * minute);
      const full = cardTimeLabel(base, now, locale, true);
      assert.equal(full.text, result.absolute);
      assert.equal(full.refreshAt, 0);
    }
  }
});

test('calendar labels change at local midnight and future instants use the date until reached', () => {
  const midnight = new Date(2026, 9, 23).getTime();
  const next = new Date(2026, 9, 24).getTime();
  const late = midnight - 3000;
  assert.equal(cardTimeLabel(late, midnight - 1, 'en', false).refreshAt, midnight);
  for (const locale of locales) {
    const yesterday = cardTimeLabel(late, midnight, locale, false);
    assert.equal(yesterday.text, strings.uiText('昨天', locale));
    assert.equal(yesterday.refreshAt, next);
    const past = cardTimeLabel(late, next, locale, false);
    assert.equal(past.refreshAt, 0);
    const future = cardTimeLabel(late, late - 10, locale, false);
    assert.equal(future.text, past.text);
    assert.equal(future.refreshAt, late);
    assert.notEqual(future.text, strings.uiText('刚刚', locale));
  }
});

test('calendar labels follow both daylight saving boundaries', () => {
  const oldTZ = process.env.TZ;
  try {
    process.env.TZ = 'America/New_York';
    for (const [month, date, hours] of [[2, 8, 23], [10, 1, 25]]) {
      const start = new Date(2026, month, date).getTime();
      const next = new Date(2026, month, date + 1).getTime();
      assert.equal((next - start) / 3_600_000, hours);
      const label = cardTimeLabel(start - 1, start, 'zh', false);
      assert.equal(label.text, '昨天');
      assert.equal(label.refreshAt, next);
    }
  } finally {
    if (oldTZ === undefined) delete process.env.TZ; else process.env.TZ = oldTZ;
  }
});

test('only visible active relative labels wake up, and late callbacks cannot restart a detached timer', () => {
  let now = base, next = 0, visible;
  const timers = new Map();
  const src = read('pages/CardCreationTime').replace(/import .+?;\r?\n/, '').replace('@Component', '')
    .replace('export struct', 'export class').replace(/@Prop |@State |@Watch\('refresh'\) /g, '');
  const view = { onVisibleAreaChange(_stops, callback) { visible = callback; } };
  for (const name of ['id','fontFamily','fontSize','fontColor','maxLines','textOverflow','bindTips','accessibilityText']) view[name] = () => view;
  const { CardCreationTime } = compile(src, { ...times, Text: () => view, TextOverflow: { Ellipsis: 0 },
    Date: { now: () => now },
    setTimeout(callback, delay) { timers.set(++next, { callback, delay }); return next; },
    clearTimeout(id) { timers.delete(id); }
  });
  const component = Object.assign(new CardCreationTime(), { created: base, active: true, locale: 'en' });
  component.aboutToAppear();
  component.build();
  assert.equal(component.label.text, 'Just now');
  assert.equal(timers.size, 0);
  visible(true);
  const timer = timers.get(next);
  assert.equal(timer.delay, minute);
  visible(false);
  assert.equal(timers.size, 0);
  now += 2 * minute;
  timer.callback();
  assert.equal(timers.size, 0);
  visible(true);
  assert.equal(component.label.text, '2 minutes ago');
  assert.equal(timers.size, 1);
  component.active = false;
  component.refresh();
  assert.equal(timers.size, 0);
  component.active = true;
  component.refresh();
  const current = timers.get(next);
  now += minute;
  timers.delete(next); // The host removes a one-shot timer before dispatch.
  current.callback();
  assert.equal(component.label.text, '3 minutes ago');
  const last = timers.get(next);
  component.aboutToDisappear();
  last.callback();
  assert.equal(timers.size, 0);
  component.full = true;
  component.aboutToAppear();
  visible(true);
  assert.equal(timers.size, 0);
});
