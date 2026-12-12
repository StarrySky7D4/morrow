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
}
fs.writeFileSync(path.join(root, 'entry/src/main/ets/model/UiStrings.ets'),
  '// Generated from the active Flutter ARB catalogs; protocol values remain Chinese.\n' +
  'const messages: Record<string, Record<string, string>> = ' + JSON.stringify(messages, null, 2) + ';\n' +
  'export function uiText(value: string, locale: string): string { return messages[locale]?.[value] ?? value; }\n');
