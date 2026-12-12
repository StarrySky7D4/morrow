// Full regeneration reads the historical Flutter worktree without editing it.
// Check a bounded pinned-reference slice without regenerating the historical
// whole catalog or introducing unrelated translation changes.
if (process.argv.includes('--check-task-decisions-live')) {
  console.log(JSON.stringify(require('./task-decision-i18n.cjs').check('live')));
  process.exit(0);
}
if (process.argv.includes('--check-task-decisions')) {
  console.log(JSON.stringify(require('./task-decision-i18n.cjs').check()));
  process.exit(0);
}
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const arb = process.env.HMOS_FLUTTER_ARB || path.resolve(root, '../build/io-safety-refactor/packages/morrow_i18n/lib/l10n');
const zh = JSON.parse(fs.readFileSync(path.join(arb, 'app_zh.arb'), 'utf8'));
const messages = {};
const formatted = new Set(['mainTaskRemoveConfirm', 'mainTaskCompleteAllConfirm', 'mainFavoriteTooltip', 'mainUnfavoriteTooltip']);
// The Flutter tooltips require a title. HMOS also uses compact actions in the editor.
const favoriteActions = {
  en: ['Favorite', 'Unfavorite'],
  ja: ['お気に入りに追加', 'お気に入りから削除'],
  ko: ['즐겨찾기 추가', '즐겨찾기 해제'],
  de: ['Als Favorit markieren', 'Aus Favoriten entfernen'],
  fr: ['Ajouter aux favoris', 'Retirer des favoris'],
  es: ['Añadir a favoritos', 'Quitar de favoritos'],
  pt: ['Adicionar aos favoritos', 'Remover dos favoritos'],
  ru: ['В избранное', 'Убрать из избранного'],
};
// HMOS-only workspace controls and draft recovery prompts have no Flutter ARB keys.
const workbenchInput = {
  '启用软键盘': {
    en: 'Enable soft keyboard',
    ja: 'ソフトウェアキーボードを有効にする',
    ko: '화상 키보드 켜기',
    de: 'Bildschirmtastatur aktivieren',
    fr: 'Activer le clavier virtuel',
    es: 'Activar el teclado en pantalla',
    pt: 'Ativar o teclado virtual',
    ru: 'Включить экранную клавиатуру',
  },
  '停用软键盘': {
    en: 'Disable soft keyboard',
    ja: 'ソフトウェアキーボードを無効にする',
    ko: '화상 키보드 끄기',
    de: 'Bildschirmtastatur deaktivieren',
    fr: 'Désactiver le clavier virtuel',
    es: 'Desactivar el teclado en pantalla',
    pt: 'Desativar o teclado virtual',
    ru: 'Отключить экранную клавиатуру',
  },
  '这条快捷记录已保留在草稿中，请从草稿继续。': {
    en: 'This quick note is saved as a draft. Open it in Saved drafts to continue.',
    ja: 'このクイックメモは下書きに保存されています。「保存済みの下書き」から続きを書けます。',
    ko: '이 빠른 기록은 초안으로 저장되었습니다. 저장된 초안에서 계속 작성하세요.',
    de: 'Diese Notiz ist als Entwurf gespeichert. Öffne sie unter „Gespeicherte Entwürfe“, um fortzufahren.',
    fr: 'Cette note rapide est enregistrée comme brouillon. Ouvrez-la dans « Brouillons enregistrés » pour continuer.',
    es: 'Esta nota rápida se guardó como borrador. Ábrela en «Borradores guardados» para continuar.',
    pt: 'Esta nota rápida foi salva como rascunho. Abra-a em “Rascunhos salvos” para continuar.',
    ru: 'Эта быстрая запись сохранена как черновик. Чтобы продолжить, откройте её в разделе «Сохранённые черновики».',
  },
  '快捷记录尚未保存，输入仍在编辑器中。': {
    en: 'This quick note hasn’t been saved yet. Your text is still in the editor.',
    ja: 'クイックメモはまだ保存されていません。入力した内容はエディターに残っています。',
    ko: '빠른 기록이 아직 저장되지 않았습니다. 입력한 내용은 편집기에 남아 있습니다.',
    de: 'Die Notiz wurde noch nicht gespeichert. Dein Text steht noch im Editor.',
    fr: 'La note rapide n’est pas encore enregistrée. Votre texte est toujours dans l’éditeur.',
    es: 'La nota rápida aún no se ha guardado. Tu texto sigue en el editor.',
    pt: 'A nota rápida ainda não foi salva. Seu texto continua no editor.',
    ru: 'Быстрая запись ещё не сохранена. Введённый текст остался в редакторе.',
  },
  '翻到 Codex 对话': {
    en: 'Switch to Codex chat',
    ja: 'Codex のチャットに切り替える',
    ko: 'Codex 채팅으로 전환',
    de: 'Zum Codex-Chat wechseln',
    fr: 'Passer à la discussion avec Codex',
    es: 'Cambiar al chat de Codex',
    pt: 'Alternar para o chat do Codex',
    ru: 'Перейти к чату с Codex',
  },
};
for (const locale of ['en', 'ja', 'ko', 'de', 'fr', 'es', 'pt', 'ru']) {
  const translated = JSON.parse(fs.readFileSync(path.join(arb, `app_${locale}.arb`), 'utf8'));
  messages[locale] = {};
  for (const [key, value] of Object.entries(zh)) {
    if (!key.startsWith('@') && typeof value === 'string' && typeof translated[key] === 'string' &&
        (formatted.has(key) || (!value.includes('{') && !translated[key].includes('{')))) {
      messages[locale][value] = translated[key];
      if (key === 'mainPageFavorites') {
        [messages[locale]['收藏'], messages[locale]['取消收藏']] = favoriteActions[locale];
      }
    }
  }
  for (const [value, translations] of Object.entries(workbenchInput)) {
    messages[locale][value] = translations[locale];
  }
}
fs.writeFileSync(path.join(root, 'entry/src/main/ets/model/UiStrings.ets'),
  '// Generated from the active Flutter ARB catalogs; protocol values remain Chinese.\n' +
  'const messages: Record<string, Record<string, string>> = ' + JSON.stringify(messages, null, 2) + ';\n' +
  'export function uiText(value: string, locale: string): string { return messages[locale]?.[value] ?? value; }\n');
