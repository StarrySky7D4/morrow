'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { uiText } = require('./task-decision-i18n.cjs').actualStrings();

// Flutter fb901c5, l10n/parts/main.<locale>.arb
// mainDraftWriteInspect, mainDraftWriteRetry, mainPreviewEmpty, mainBodyHint.
const expected = {
  zh: [
    '检查草稿保存', '重试草稿保存', '预览会显示在这里',
    '写下思路，或粘贴一段内容…\n\n支持 # 标题、列表、表格和代码块',
  ],
  en: [
    'Check draft save', 'Retry draft save', 'Your preview will appear here',
    'Write your thoughts or paste some content…\n\nSupports # headings, lists, tables and code blocks',
  ],
  ja: [
    '下書きの保存を確認', '下書きの保存を再試行', 'ここにプレビューが表示されます',
    '思いつきを書いたり、内容を貼り付けたり…\n\n# 見出し、リスト、表、コードブロックに対応',
  ],
  ko: [
    '초안 저장 확인', '초안 저장 다시 시도', '여기에 미리보기가 표시됩니다',
    '생각을 적거나 내용을 붙여넣으세요…\n\n# 제목, 목록, 표, 코드 블록 지원',
  ],
  de: [
    'Entwurfsspeicherung prüfen', 'Entwurf erneut speichern', 'Hier erscheint die Vorschau',
    'Schreibe deine Gedanken auf oder füge Inhalte ein…\n\nUnterstützt # Überschriften, Listen, Tabellen und Codeblöcke',
  ],
  fr: [
    'Vérifier le brouillon', 'Réessayer de sauvegarder le brouillon', 'L’aperçu apparaîtra ici',
    'Écrivez vos idées ou collez du contenu…\n\nTitres #, listes, tableaux et blocs de code pris en charge',
  ],
  es: [
    'Comprobar el borrador', 'Reintentar guardar el borrador', 'La vista previa aparecerá aquí',
    'Escribe tus ideas o pega contenido…\n\nAdmite # títulos, listas, tablas y bloques de código',
  ],
  pt: [
    'Verificar o rascunho', 'Tentar salvar o rascunho novamente', 'A prévia aparecerá aqui',
    'Escreva suas ideias ou cole conteúdo…\n\nSuporta # títulos, listas, tabelas e blocos de código',
  ],
  ru: [
    'Проверить сохранение черновика', 'Повторить сохранение черновика', 'Здесь появится предпросмотр',
    'Запишите мысли или вставьте содержимое…\n\nПоддерживаются # заголовки, списки, таблицы и блоки кода',
  ],
};
const skipped = '尚未确认原草稿，未重试写入。';
const pending = '草稿保存仍未确认，原请求已保留。';
const draftList = [
  '查看草稿不会继续上次保存。', '原保存请求', '已结束，可查看原记录', '请求已保留，点击读取不会提交',
  '未完成的想法', '读取原请求', '读取更多原请求', 'Windows 恢复副本',
];
for (const [locale, labels] of Object.entries(expected)) {
  test('draft list distinguishes viewing from submitting and identifies Windows copies in ' + locale, () => {
    const translated = draftList.map(key => uiText(key, locale));
    assert.equal(new Set(translated).size, draftList.length);
    assert.match(translated.at(-1), /Windows/);
    for (const [i, text] of translated.entries()) {
      assert.ok(text.trim());
      if (locale === 'zh') assert.equal(text, draftList[i]);
      else assert.notEqual(text, draftList[i]);
      if (locale !== 'en') assert.notEqual(text, uiText(draftList[i], 'en'));
    }
  });
  test('draft save controls, editor hints and recovery notices in ' + locale, () => {
    assert.deepEqual(expected.zh.map(key => uiText(key, locale)), labels);
    const messages = [skipped, pending].map(key => uiText(key, locale));
    assert.notEqual(messages[0], messages[1]);
    for (const key of [skipped, pending]) {
      const text = uiText(key, locale);
      assert.ok(text.trim());
      if (locale === 'zh') assert.equal(text, key);
      else assert.notEqual(text, key);
      if (locale !== 'en') assert.notEqual(text, uiText(key, 'en'));
    }
  });
}
