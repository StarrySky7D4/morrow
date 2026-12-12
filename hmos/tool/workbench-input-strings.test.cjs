'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { uiText } = require('./task-decision-i18n.cjs').actualStrings();

// Flutter test.58 mainNavigation, mainClearSearch, mainCaptureIdea and HMOS keyboard actions.
const labels = {
  zh: ['导航', '清空搜索', '记录灵感', '启用软键盘', '停用软键盘'],
  en: ['Navigation', 'Clear search', 'Capture idea', 'Enable soft keyboard', 'Disable soft keyboard'],
  ja: ['ナビゲーション', '検索をクリア', 'アイデアを記録', 'ソフトウェアキーボードを有効にする', 'ソフトウェアキーボードを無効にする'],
  ko: ['탐색', '검색 지우기', '아이디어 기록', '화상 키보드 켜기', '화상 키보드 끄기'],
  de: ['Navigation', 'Suche löschen', 'Idee festhalten', 'Bildschirmtastatur aktivieren', 'Bildschirmtastatur deaktivieren'],
  fr: ['Navigation', 'Effacer la recherche', 'Noter l’idée', 'Activer le clavier virtuel', 'Désactiver le clavier virtuel'],
  es: ['Navegación', 'Borrar búsqueda', 'Guardar idea', 'Activar el teclado en pantalla', 'Desactivar el teclado en pantalla'],
  pt: ['Navegação', 'Limpar pesquisa', 'Registrar ideia', 'Ativar o teclado virtual', 'Desativar o teclado virtual'],
  ru: ['Навигация', 'Очистить поиск', 'Записать идею', 'Включить экранную клавиатуру', 'Отключить экранную клавиатуру'],
};
const draft = '这条快捷记录已保留在草稿中，请从草稿继续。';
const unsaved = '快捷记录尚未保存，输入仍在编辑器中。';
const chat = '翻到 Codex 对话';
for (const [locale, expected] of Object.entries(labels)) {
  test('workbench input actions and recovery prompts in ' + locale, () => {
    assert.deepEqual(labels.zh.map(label => uiText(label, locale)), expected);
    for (const message of [draft, unsaved, chat]) {
      const text = uiText(message, locale);
      assert.ok(text.trim());
      if (locale === 'zh') assert.equal(text, message);
      else assert.notEqual(text, message);
    }
    assert.notEqual(uiText(draft, locale), uiText(unsaved, locale));
    assert.match(uiText(chat, locale), /Codex/);
  });
}
