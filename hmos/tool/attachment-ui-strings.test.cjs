'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { actualStrings, locales, uiPath } = require('./task-decision-i18n.cjs');
const { messages, uiText } = actualStrings();

// Windows test.58, fb901c5b, packages/morrow_i18n/lib/l10n/app_*.arb.
// Keep the four parameterized strings in the fixture as the generator only
// includes explicitly allowed templates.
const keys = [
  'mainAttachmentCount', 'mainAttachmentHint', 'mainCardAttachments', 'visualAttachmentDetails',
  'visualClickPreview', 'visualDefaultOpen', 'visualSaveAttachment', 'visualRemoveAttachment',
  'visualAttachmentPreview', 'mainRetry', 'mainPlay', 'mainPause', 'visualClose',
];
const flutter = {
  zh: [
    '附件 · {count}', '{count} 个附件 · {name}', '附件 {count} · {name}', '{extension} · {size} · {action}',
    '点击预览', '使用默认应用打开', '另存附件', '移除附件',
    '本地附件预览', '重试', '播放', '暂停', '关闭',
  ],
  en: [
    'Attachments · {count}', '{count} attachments · {name}', 'Files {count} · {name}', '{extension} · {size} · {action}',
    'Select to preview', 'Open with default app', 'Save attachment as', 'Remove attachment',
    'Local attachment preview', 'Retry', 'Play', 'Pause', 'Close',
  ],
  ja: [
    '添付 · {count}', '添付 {count} 件 · {name}', 'ファイル {count} 件 · {name}', '{extension} · {size} · {action}',
    '選択してプレビュー', '既定のアプリで開く', '添付ファイルを別名で保存', '添付ファイルを削除',
    'ローカル添付のプレビュー', '再試行', '再生', '一時停止', '閉じる',
  ],
  ko: [
    '첨부 파일 · {count}', '첨부 {count}개 · {name}', '파일 {count}개 · {name}', '{extension} · {size} · {action}',
    '선택하여 미리보기', '기본 앱으로 열기', '다른 이름으로 첨부 저장', '첨부 파일 제거',
    '로컬 첨부 미리보기', '다시 시도', '재생', '일시 정지', '닫기',
  ],
  de: [
    'Anhänge · {count}', '{count} Anhänge · {name}', 'Dateien {count} · {name}', '{extension} · {size} · {action}',
    'Für Vorschau auswählen', 'Mit Standard-App öffnen', 'Anhang speichern unter', 'Anhang entfernen',
    'Vorschau des lokalen Anhangs', 'Erneut versuchen', 'Abspielen', 'Pause', 'Schließen',
  ],
  fr: [
    'Pièces jointes · {count}', '{count} pièces jointes · {name}', 'Fichiers {count} · {name}', '{extension} · {size} · {action}',
    'Sélectionner pour prévisualiser', 'Ouvrir avec l’application par défaut', 'Enregistrer la pièce jointe sous', 'Retirer la pièce jointe',
    'Aperçu de la pièce jointe locale', 'Réessayer', 'Lire', 'Pause', 'Fermer',
  ],
  es: [
    'Adjuntos · {count}', '{count} adjuntos · {name}', 'Archivos {count} · {name}', '{extension} · {size} · {action}',
    'Selecciona para previsualizar', 'Abrir con aplicación predeterminada', 'Guardar adjunto como', 'Quitar adjunto',
    'Vista previa del adjunto local', 'Reintentar', 'Reproducir', 'Pausa', 'Cerrar',
  ],
  pt: [
    'Anexos · {count}', '{count} anexos · {name}', 'Arquivos {count} · {name}', '{extension} · {size} · {action}',
    'Selecione para pré-visualizar', 'Abrir com aplicativo padrão', 'Salvar anexo como', 'Remover anexo',
    'Prévia do anexo local', 'Tentar novamente', 'Reproduzir', 'Pausar', 'Fechar',
  ],
  ru: [
    'Вложения · {count}', 'Вложений: {count} · {name}', 'Файлов: {count} · {name}', '{extension} · {size} · {action}',
    'Нажмите для просмотра', 'Открыть приложением по умолчанию', 'Сохранить вложение как', 'Удалить вложение',
    'Предпросмотр локального вложения', 'Повторить', 'Воспроизвести', 'Пауза', 'Закрыть',
  ],
};

// Exercise the generator with only this slice of the ARB files in memory.
// This also checks the local extensions without touching the working tree.
function generate() {
  const file = path.join(__dirname, 'generate-ui-strings.cjs');
  let output;
  const files = {
    readFileSync(filename) {
      const locale = path.basename(filename).match(/^app_([a-z]+)\.arb$/)[1];
      return JSON.stringify(Object.fromEntries(keys.map((key, i) => [key, flutter[locale][i]])));
    },
    writeFileSync(filename, source) {
      assert.equal(filename, uiPath);
      output = source;
    },
  };
  const ctx = { __dirname, process: { argv: [], env: {} }, require: name => ({ 'node:fs': files, 'node:path': path })[name] };
  vm.runInNewContext(fs.readFileSync(file, 'utf8') + '\nthis.extras = attachmentActions;', ctx);
  return { generated: JSON.parse(output.slice(output.indexOf('= {') + 2, output.lastIndexOf('};') + 1)),
    extensions: Object.keys(ctx.extras) };
}
const { generated, extensions } = generate();
const controls = [
  '附件', '附件信息待核对', '重试关闭', '正在关闭…', '全屏', '退出全屏', '音频预览', '秒',
  '缩小', '重置缩放', '放大', '系统预览', '关闭系统预览', '核对', '已结束查看，清理临时文件', '重试清理',
  '正在导出附件…', '附件已导出。', '已取消导出。', '附件保存结果待核对，请检查目标文件。', '附件导出未完成。',
  '附件来源已变化，请重新打开卡片。', '附件信息尚未确认，请先保留草稿后重试。', '附件已从当前草稿移除。',
  '媒体尚未完成关闭，文件已保留。请重试关闭。', '播放器已关闭，窗口还未恢复。请重试关闭。',
  '正在导入附件…', '附件已保留在草稿中。', '停止后续导入', '已导入，尚未加入草稿', '字节已保留，导入结果待核对',
  '导入待完成', '加入草稿', '放弃导入', '核对导入', '取消准备', '核对附件清理', '原导入待核对', '尚未开始导入',
];

for (const locale of locales) {
  test('attachment actions, recovery and Flutter templates in ' + locale, () => {
    for (const [i, key] of flutter.zh.entries()) {
      assert.equal(uiText(key, locale), flutter[locale][i], keys[i]);
      if (locale !== 'zh') {
        assert.equal(messages[locale][key], flutter[locale][i], keys[i]);
        assert.equal(generated[locale][key], flutter[locale][i], keys[i]);
      }
    }
    for (const key of new Set([...extensions, ...controls])) {
      const label = uiText(key, locale);
      if (locale === 'zh') { assert.equal(label, key); continue; }
      assert.ok(messages[locale][key]?.trim(), key);
      assert.equal(label, generated[locale][key], key);
      if (locale !== 'ja') assert.doesNotMatch(label, /[\u4e00-\u9fff]/, key);
    }
    for (const key of ['附件导出未完成：', '附件预览失败：', '文件打开未完成：']) {
      if (!['zh', 'ja'].includes(locale)) assert.match(uiText(key, locale), / $/);
    }
  });
}
