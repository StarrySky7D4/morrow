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
const formatted = new Set(['mainProgress', 'mainMoreSteps', 'mainTaskRemoveConfirm', 'mainTaskCompleteAllConfirm', 'mainFavoriteTooltip', 'mainUnfavoriteTooltip']);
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
// Workspace actions and draft recovery prompts with no Flutter ARB keys.
const workbenchInput = {
  // MaterialLocalizations.copyButtonLabel, used by extraCardActions.
  '复制': {
    en: 'Copy',
    ja: 'コピー',
    ko: '복사',
    de: 'Kopieren',
    fr: 'Copier',
    es: 'Copiar',
    pt: 'Copiar',
    ru: 'Копировать',
  },
  // component_menus.dart provides inline Chinese and English move actions.
  '前移卡片': {
    en: 'Move card earlier',
    ja: 'カードを前に移動',
    ko: '카드를 앞으로 이동',
    de: 'Karte nach vorne verschieben',
    fr: 'Avancer la carte',
    es: 'Adelantar tarjeta',
    pt: 'Mover cartão para frente',
    ru: 'Переместить карточку выше',
  },
  '后移卡片': {
    en: 'Move card later',
    ja: 'カードを後ろに移動',
    ko: '카드를 뒤로 이동',
    de: 'Karte nach hinten verschieben',
    fr: 'Reculer la carte',
    es: 'Retrasar tarjeta',
    pt: 'Mover cartão para trás',
    ru: 'Переместить карточку ниже',
  },
  // HMOS commands and feedback without app ARB keys.
  '引用到 Codex': {
    en: 'Link to Codex',
    ja: 'Codex に参照を追加',
    ko: 'Codex에 참조 추가',
    de: 'In Codex verknüpfen',
    fr: 'Ajouter une référence dans Codex',
    es: 'Añadir referencia en Codex',
    pt: 'Adicionar referência no Codex',
    ru: 'Добавить ссылку в Codex',
  },
  '回收站': {
    en: 'Trash',
    ja: 'ゴミ箱',
    ko: '휴지통',
    de: 'Papierkorb',
    fr: 'Corbeille',
    es: 'Papelera',
    pt: 'Lixeira',
    ru: 'Корзина',
  },
  '复制卡片 ID': {
    en: 'Copy card ID',
    ja: 'カード ID をコピー',
    ko: '카드 ID 복사',
    de: 'Karten-ID kopieren',
    fr: 'Copier l’ID de la carte',
    es: 'Copiar ID de la tarjeta',
    pt: 'Copiar ID do cartão',
    ru: 'Копировать ID карточки',
  },
  '已复制卡片 ID': {
    en: 'Card ID copied',
    ja: 'カード ID をコピーしました',
    ko: '카드 ID를 복사했습니다',
    de: 'Karten-ID kopiert',
    fr: 'ID de la carte copié',
    es: 'ID de la tarjeta copiado',
    pt: 'ID do cartão copiado',
    ru: 'ID карточки скопирован',
  },
  '卡片 ID 未能复制，请重试。': {
    en: 'Could not copy the card ID. Try again.',
    ja: 'カード ID をコピーできませんでした。もう一度お試しください。',
    ko: '카드 ID를 복사하지 못했습니다. 다시 시도하세요.',
    de: 'Karten-ID konnte nicht kopiert werden. Versuche es erneut.',
    fr: 'Impossible de copier l’ID de la carte. Réessayez.',
    es: 'No se pudo copiar el ID de la tarjeta. Inténtalo otra vez.',
    pt: 'Não foi possível copiar o ID do cartão. Tente novamente.',
    ru: 'Не удалось скопировать ID карточки. Повторите попытку.',
  },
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
  // Flutter's PluginSettingsPage supplies this label inline in Chinese and English.
  'Codex 交互卡片': {
    en: 'Codex interaction card',
    ja: 'Codex 対話カード',
    ko: 'Codex 대화 카드',
    de: 'Codex-Interaktionskarte',
    fr: 'Carte d’interaction avec Codex',
    es: 'Tarjeta de interacción con Codex',
    pt: 'Cartão de interação com o Codex',
    ru: 'Карточка взаимодействия с Codex',
  },
  // CodexAssistCard uses inline labels and implicit remove actions on its chips.
  'Codex 对话': {
    en: 'Codex conversations',
    ja: 'Codex の会話',
    ko: 'Codex 대화',
    de: 'Codex-Unterhaltungen',
    fr: 'Conversations Codex',
    es: 'Conversaciones de Codex',
    pt: 'Conversas do Codex',
    ru: 'Диалоги Codex',
  },
  '翻回外观设置': {
    en: 'Show appearance',
    ja: '外観設定に戻る',
    ko: '화면 설정으로 돌아가기',
    de: 'Zurück zum Erscheinungsbild',
    fr: 'Revenir à l’apparence',
    es: 'Volver a la apariencia',
    pt: 'Voltar à aparência',
    ru: 'Вернуться к настройкам оформления',
  },
  '模型连接': {
    en: 'Model connection',
    ja: 'モデル接続',
    ko: '모델 연결',
    de: 'Modellverbindung',
    fr: 'Connexion au modèle',
    es: 'Conexión del modelo',
    pt: 'Conexão do modelo',
    ru: 'Подключение модели',
  },
  '新会话': {
    en: 'New conversation',
    ja: '新しい会話',
    ko: '새 대화',
    de: 'Neue Unterhaltung',
    fr: 'Nouvelle conversation',
    es: 'Nueva conversación',
    pt: 'Nova conversa',
    ru: 'Новый диалог',
  },
  '新建会话': {
    en: 'New conversation',
    ja: '会話を新規作成',
    ko: '새 대화 시작',
    de: 'Neue Unterhaltung',
    fr: 'Nouvelle conversation',
    es: 'Nueva conversación',
    pt: 'Nova conversa',
    ru: 'Создать диалог',
  },
  '会话管理': {
    en: 'Manage conversation',
    ja: '会話を管理',
    ko: '대화 관리',
    de: 'Unterhaltung verwalten',
    fr: 'Gérer la conversation',
    es: 'Gestionar la conversación',
    pt: 'Gerenciar conversa',
    ru: 'Управление диалогом',
  },
  '启用会话助手': {
    en: 'Enable conversation assistant',
    ja: '会話アシスタントを有効にする',
    ko: '대화 도우미 켜기',
    de: 'Unterhaltungsassistent aktivieren',
    fr: 'Activer l’assistant de conversation',
    es: 'Activar el asistente de conversación',
    pt: 'Ativar assistente de conversa',
    ru: 'Включить помощника в диалоге',
  },
  '添加卡片引用': {
    en: 'Add card reference',
    ja: 'カードの参照を追加',
    ko: '카드 참조 추가',
    de: 'Kartenverweis hinzufügen',
    fr: 'Ajouter une référence à une carte',
    es: 'Añadir referencia a una tarjeta',
    pt: 'Adicionar referência a um cartão',
    ru: 'Добавить ссылку на карточку',
  },
  '移除引用卡片': {
    en: 'Remove card reference',
    ja: 'カードの参照を削除',
    ko: '카드 참조 삭제',
    de: 'Kartenverweis entfernen',
    fr: 'Retirer la référence à la carte',
    es: 'Quitar referencia a la tarjeta',
    pt: 'Remover referência ao cartão',
    ru: 'Убрать ссылку на карточку',
  },
  '输入问题…': {
    en: 'Ask a question…',
    ja: '質問を入力…',
    ko: '질문을 입력하세요…',
    de: 'Frage stellen…',
    fr: 'Poser une question…',
    es: 'Haz una pregunta…',
    pt: 'Faça uma pergunta…',
    ru: 'Задайте вопрос…',
  },
  '展开输入框': {
    en: 'Expand message editor',
    ja: '入力欄を広げる',
    ko: '입력창 확장',
    de: 'Eingabefeld vergrößern',
    fr: 'Agrandir la zone de saisie',
    es: 'Ampliar el editor de mensajes',
    pt: 'Expandir editor de mensagens',
    ru: 'Развернуть поле ввода',
  },
  '选择模型': {
    en: 'Choose model',
    ja: 'モデルを選択',
    ko: '모델 선택',
    de: 'Modell wählen',
    fr: 'Choisir un modèle',
    es: 'Elegir modelo',
    pt: 'Escolher modelo',
    ru: 'Выбрать модель',
  },
  '发送': {
    en: 'Send',
    ja: '送信',
    ko: '보내기',
    de: 'Senden',
    fr: 'Envoyer',
    es: 'Enviar',
    pt: 'Enviar',
    ru: 'Отправить',
  },
  '停止': {
    en: 'Stop',
    ja: '停止',
    ko: '중지',
    de: 'Stopp',
    fr: 'Arrêter',
    es: 'Detener',
    pt: 'Parar',
    ru: 'Остановить',
  },
  '清除所选操作': {
    en: 'Clear selected action',
    ja: '選択した操作を解除',
    ko: '선택한 작업 해제',
    de: 'Aktionsauswahl aufheben',
    fr: 'Effacer l’action sélectionnée',
    es: 'Quitar la acción seleccionada',
    pt: 'Limpar ação selecionada',
    ru: 'Отменить выбор действия',
  },
  '拖入卡片作为引用': {
    en: 'Drop a card to reference it',
    ja: 'カードをドロップして参照に追加',
    ko: '카드를 여기에 놓아 참조 추가',
    de: 'Karte hier ablegen, um sie zu verknüpfen',
    fr: 'Déposez une carte ici pour y faire référence',
    es: 'Suelta una tarjeta para hacer referencia a ella',
    pt: 'Solte um cartão aqui para referenciá-lo',
    ru: 'Перетащите карточку сюда, чтобы добавить ссылку на неё',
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
