'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { uiText } = require('./task-decision-i18n.cjs').actualStrings();

// Flutter test.58 mainPageFavorites, compact actions, mainFavoriteTooltip, mainUnfavoriteTooltip.
const expected = {
  zh: ['已收藏', '收藏', '取消收藏', '收藏 {title}', '取消收藏 {title}'],
  en: ['Favorites', 'Favorite', 'Unfavorite', 'Favorite {title}', 'Unfavorite {title}'],
  ja: ['お気に入り', 'お気に入りに追加', 'お気に入りから削除', '「{title}」をお気に入りに追加', '「{title}」をお気に入りから削除'],
  ko: ['즐겨찾기', '즐겨찾기 추가', '즐겨찾기 해제', '{title} 즐겨찾기 추가', '{title} 즐겨찾기 해제'],
  de: ['Favoriten', 'Als Favorit markieren', 'Aus Favoriten entfernen', '{title} als Favorit markieren', '{title} aus Favoriten entfernen'],
  fr: ['Favoris', 'Ajouter aux favoris', 'Retirer des favoris', 'Ajouter {title} aux favoris', 'Retirer {title} des favoris'],
  es: ['Favoritos', 'Añadir a favoritos', 'Quitar de favoritos', 'Añadir {title} a favoritos', 'Quitar {title} de favoritos'],
  pt: ['Favoritos', 'Adicionar aos favoritos', 'Remover dos favoritos', 'Adicionar {title} aos favoritos', 'Remover {title} dos favoritos'],
  ru: ['Избранное', 'В избранное', 'Убрать из избранного', 'В избранное: {title}', 'Убрать из избранного: {title}'],
};
const title = '草稿 $& $$ {title} 🧪';
for (const [locale, [page, add, remove, addTitle, removeTitle]] of Object.entries(expected)) {
  test('card favorite actions and navigation in ' + locale, () => {
    assert.equal(uiText('已收藏', locale), page);
    assert.equal(uiText('收藏', locale), add);
    assert.equal(uiText('取消收藏', locale), remove);
    for (const [key, template] of [['收藏 {title}', addTitle], ['取消收藏 {title}', removeTitle]]) {
      const actual = uiText(key, locale);
      assert.equal(actual, template);
      assert.equal(actual.split('{title}').join(title), template.replace('{title}', () => title));
    }
  });
}
