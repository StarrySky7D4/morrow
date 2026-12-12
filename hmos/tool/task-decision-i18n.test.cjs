'use strict';
const test = require('node:test'), assert = require('node:assert/strict');
const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process');
const contract = require('./task-decision-i18n.cjs');
const entries = contract.catalog(), actual = contract.actualStrings();
// Flutter test.58, fb901c5beeb2024ca0d0773667f943fe42e7c386
// l10n/parts/main.<locale>.arb: mainProgress and mainTaskLegacyReadOnly.
const legacyTaskLabels = {
  zh: [
    '小小的进展 · {done}/{total}',
    '旧版待办仍按文字匹配，升级后可分别管理同名条目。',
  ],
  en: [
    'Small steps · {done}/{total}',
    'Legacy tasks are matched by text. After upgrading, tasks with matching names can be managed separately.',
  ],
  ja: [
    '小さな一歩 · {done}/{total}',
    '旧形式ではタスクを文字列で照合します。更新後は同名タスクを個別に管理できます。',
  ],
  ko: [
    '작은 걸음 · {done}/{total}',
    '이전 형식은 텍스트로 작업을 구분합니다. 업그레이드 후 같은 이름의 작업을 개별적으로 관리할 수 있습니다.',
  ],
  de: [
    'Kleine Schritte · {done}/{total}',
    'Alte Aufgaben werden nach Text zugeordnet. Nach dem Upgrade lassen sich gleichnamige Aufgaben einzeln verwalten.',
  ],
  fr: [
    'Petits pas · {done}/{total}',
    'Les anciennes tâches sont associées par leur texte. Après la mise à niveau, les tâches de même nom peuvent être gérées séparément.',
  ],
  es: [
    'Pequeños pasos · {done}/{total}',
    'Las tareas antiguas se identifican por su texto. Tras actualizar, las tareas con el mismo nombre se pueden gestionar por separado.',
  ],
  pt: [
    'Pequenos passos · {done}/{total}',
    'As tarefas antigas são identificadas pelo texto. Após a atualização, tarefas com o mesmo nome podem ser geridas separadamente.',
  ],
  ru: [
    'Маленькие шаги · {done}/{total}',
    'Старые задачи сопоставляются по тексту. После обновления одноимёнными задачами можно управлять отдельно.',
  ],
};
for (const locale of contract.locales) {
  test(`legacy progress and read-only hint match Flutter in ${locale}`, () => {
    const [progress, readOnly] = legacyTaskLabels.zh;
    const [expectedProgress, expectedReadOnly] = legacyTaskLabels[locale];
    assert.equal(actual.uiText(progress, locale), expectedProgress);
    assert.equal(actual.uiText(readOnly, locale), expectedReadOnly);
  });
  test(`task decisions use the pinned exact Flutter design in ${locale}`, () => {
    for (const key of contract.keys) {
      const phrase = entries.zh[key], expected = entries[locale][key];
      if (locale !== 'zh') {
        assert.equal(actual.messages[locale]?.[phrase], expected, 'explicit translated entry exists');
        assert.notEqual(expected, phrase, 'does not silently use Chinese fallback');
      }
      assert.equal(actual.uiText(phrase, locale), expected, 'actual production uiText');
    }
  });
}
test('task menu and pending row call the existing exact catalog phrases', () => {
  const filename = path.resolve(__dirname, '../entry/src/main/ets/pages/Index.ets');
  contract.usedInputs.add(filename);
  const source = fs.readFileSync(filename, 'utf8');
  for (const key of contract.keys) assert.ok(source.includes(`this.t('${entries.zh[key]}')`),
    `real task UI uses ${key}`);
  for (const invented of ['标记完成', '标记未完成', '待确认，请明确选择完成或未完成']) {
    assert.ok(!source.includes(`this.t('${invented}')`), 'no missing translated task phrase: ' + invented);
  }
});
test('task user text and stable protocol identities remain literal', () => {
  for (const locale of contract.locales) for (const value of [
    'task-stable-id-43', '原始 task 🧪 é 内容', '{"operation":"original-task-set","complete":false}'
  ]) assert.equal(actual.uiText(value, locale), value);
});
test('bounded generator check verifies all nine locales without changing UiStrings', () => {
  const before = fs.readFileSync(contract.uiPath);
  const generator = path.resolve(__dirname, 'generate-ui-strings.cjs');
  contract.usedInputs.add(generator);
  const result = cp.spawnSync(process.execPath, [generator, '--check-task-decisions'], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stdout + result.stderr);
  const report = JSON.parse(result.stdout.trim());
  assert.equal(report.status, 'PASS'); assert.equal(report.lookups, 27);
  assert.equal(report.referenceMode, 'pinned'); assert.equal(report.liveSourceFileCount, 0);
  assert.deepEqual(report.locales, contract.locales);
  assert.deepEqual(fs.readFileSync(contract.uiPath), before, 'read-only check preserves every unrelated translation byte');
});
