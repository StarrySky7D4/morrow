'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { uiText, messages } = require('./task-decision-i18n.cjs').actualStrings();

// Flutter fb901c5b app_*.arb card, project, component and navigation labels.
// The final two rows cover Material copyButtonLabel, the two inline move
// actions in component_menus.dart and HMOS menu extensions.
const expected = {
  zh: [
    '查看', '编辑', '转为项目', '删除', '标记已整理',
    '打开项目，编辑下一步', '另有 {count} 步，打开查看',
    '新建灵感', '清空搜索', '确认已完成', '确认未完成',
    '底部显示歌词', '组件与卡片 · 独立设置',
    '概览', '灵感收件箱', '小项目', '实验室', '已收藏',
    '复制', '前移卡片', '后移卡片', '引用到 Codex', '回收站',
    '复制卡片 ID', '已复制卡片 ID', '卡片 ID 未能复制，请重试。',
  ],
  en: [
    'View', 'Edit', 'Move to projects', 'Delete', 'Mark as organized',
    'Open project to edit next steps', '{count} more steps; open to view',
    'New idea', 'Clear search', 'Confirm complete', 'Confirm incomplete',
    'Show lyrics in footer', 'Components and cards · Settings',
    'Overview', 'Inbox', 'Projects', 'Lab', 'Favorites',
    'Copy', 'Move card earlier', 'Move card later', 'Link to Codex', 'Trash',
    'Copy card ID', 'Card ID copied', 'Could not copy the card ID. Try again.',
  ],
  ja: [
    '表示', '編集', 'プロジェクトに移動', '削除', '整理済みにする',
    'プロジェクトを開いて次のステップを編集', 'ほか {count} ステップ。開いて表示',
    '新しいアイデア', '検索をクリア', '完了として確定', '未完了として確定',
    'フッターに歌詞を表示', 'コンポーネントとカード · 設定',
    '概要', '受信箱', 'プロジェクト', '実験室', 'お気に入り',
    'コピー', 'カードを前に移動', 'カードを後ろに移動', 'Codex に参照を追加', 'ゴミ箱',
    'カード ID をコピー', 'カード ID をコピーしました', 'カード ID をコピーできませんでした。もう一度お試しください。',
  ],
  ko: [
    '보기', '편집', '프로젝트로 이동', '삭제', '정리됨으로 표시',
    '프로젝트를 열어 다음 단계 편집', '{count}개 단계 더 있음. 열어서 보기',
    '새 아이디어', '검색 지우기', '완료로 확인', '미완료로 확인',
    '하단에 가사 표시', '구성 요소 및 카드 · 설정',
    '개요', '수집함', '프로젝트', '실험실', '즐겨찾기',
    '복사', '카드를 앞으로 이동', '카드를 뒤로 이동', 'Codex에 참조 추가', '휴지통',
    '카드 ID 복사', '카드 ID를 복사했습니다', '카드 ID를 복사하지 못했습니다. 다시 시도하세요.',
  ],
  de: [
    'Ansehen', 'Bearbeiten', 'Zu Projekten verschieben', 'Löschen', 'Als geordnet markieren',
    'Projekt öffnen, um nächste Schritte zu bearbeiten', '{count} weitere Schritte; zum Ansehen öffnen',
    'Neue Idee', 'Suche löschen', 'Als erledigt bestätigen', 'Als offen bestätigen',
    'Liedtext unten anzeigen', 'Komponenten und Karten · Einstellungen',
    'Übersicht', 'Eingang', 'Projekte', 'Labor', 'Favoriten',
    'Kopieren', 'Karte nach vorne verschieben', 'Karte nach hinten verschieben', 'In Codex verknüpfen', 'Papierkorb',
    'Karten-ID kopieren', 'Karten-ID kopiert', 'Karten-ID konnte nicht kopiert werden. Versuche es erneut.',
  ],
  fr: [
    'Voir', 'Modifier', 'Déplacer vers les projets', 'Supprimer', 'Marquer comme organisé',
    'Ouvrez le projet pour modifier les prochaines étapes', 'Encore {count} étapes ; ouvrir pour voir',
    'Nouvelle idée', 'Effacer la recherche', 'Confirmer : terminée', 'Confirmer : non terminée',
    'Afficher les paroles en bas', 'Composants et cartes · Réglages',
    'Aperçu', 'Boîte de réception', 'Projets', 'Labo', 'Favoris',
    'Copier', 'Avancer la carte', 'Reculer la carte', 'Ajouter une référence dans Codex', 'Corbeille',
    'Copier l’ID de la carte', 'ID de la carte copié', 'Impossible de copier l’ID de la carte. Réessayez.',
  ],
  es: [
    'Ver', 'Editar', 'Mover a proyectos', 'Eliminar', 'Marcar como organizado',
    'Abre el proyecto para editar los próximos pasos', '{count} pasos más; abre para verlos',
    'Nueva idea', 'Borrar búsqueda', 'Confirmar completada', 'Confirmar pendiente',
    'Mostrar letras al pie', 'Componentes y tarjetas · Ajustes',
    'Resumen', 'Bandeja de entrada', 'Proyectos', 'Laboratorio', 'Favoritos',
    'Copiar', 'Adelantar tarjeta', 'Retrasar tarjeta', 'Añadir referencia en Codex', 'Papelera',
    'Copiar ID de la tarjeta', 'ID de la tarjeta copiado', 'No se pudo copiar el ID de la tarjeta. Inténtalo otra vez.',
  ],
  pt: [
    'Ver', 'Editar', 'Mover para projetos', 'Excluir', 'Marcar como organizado',
    'Abra o projeto para editar os próximos passos', 'Mais {count} etapas; abra para ver',
    'Nova ideia', 'Limpar pesquisa', 'Confirmar concluída', 'Confirmar pendente',
    'Mostrar letras no rodapé', 'Componentes e cartões · Configurações',
    'Visão geral', 'Caixa de entrada', 'Projetos', 'Laboratório', 'Favoritos',
    'Copiar', 'Mover cartão para frente', 'Mover cartão para trás', 'Adicionar referência no Codex', 'Lixeira',
    'Copiar ID do cartão', 'ID do cartão copiado', 'Não foi possível copiar o ID do cartão. Tente novamente.',
  ],
  ru: [
    'Просмотр', 'Изменить', 'Перенести в проекты', 'Удалить', 'Отметить как разобранное',
    'Откройте проект, чтобы изменить следующие шаги', 'Ещё шагов: {count}; откройте для просмотра',
    'Новая идея', 'Очистить поиск', 'Подтвердить выполнение', 'Подтвердить невыполнение',
    'Показывать текст песни внизу', 'Компоненты и карточки · Настройки',
    'Обзор', 'Входящие', 'Проекты', 'Лаборатория', 'Избранное',
    'Копировать', 'Переместить карточку выше', 'Переместить карточку ниже', 'Добавить ссылку в Codex', 'Корзина',
    'Копировать ID карточки', 'ID карточки скопирован', 'Не удалось скопировать ID карточки. Повторите попытку.',
  ],
};

for (const [locale, labels] of Object.entries(expected)) {
  test('workspace card and component menus in ' + locale, () => {
    assert.deepEqual(expected.zh.map(label => uiText(label, locale)), labels);
    if (locale !== 'zh') {
      for (const label of expected.zh) {
        assert.ok(Object.hasOwn(messages[locale], label), 'missing translation for ' + label);
      }
    }
    const more = uiText('另有 {count} 步，打开查看', locale);
    assert.deepEqual(more.match(/\{[^}]*\}/g), ['{count}']);
    for (const key of ['收藏 {title}', '取消收藏 {title}']) {
      assert.deepEqual(uiText(key, locale).match(/\{[^}]*\}/g), ['{title}']);
    }
  });
}
