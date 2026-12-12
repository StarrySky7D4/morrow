'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { uiText, messages } = require('./task-decision-i18n.cjs').actualStrings();

// Flutter test.58 (fb901c5b), mainPluginSettings, mainPluginSettingsSummary,
// mainIoSettings and mainIoSettingsSummary from packages/morrow_i18n/lib/l10n.
const navigation = {
  zh: [
    '插件与服务', '内置工具、扩展插件、网络与文件访问、内容保护',
    '网络与文件访问', '权限、凭据、端点与 API 服务',
  ],
  en: [
    'Plugins and services', 'Built-in tools, extensions, network and file access, and content protection',
    'Network & file access', 'Permissions, credentials, endpoints and API services',
  ],
  ja: [
    'プラグインとサービス', '内蔵ツール、拡張機能、ネットワーク、ファイル、コンテンツ保護',
    'ネットワークとファイル', '権限、認証情報、エンドポイント、API サービス',
  ],
  ko: [
    '플러그인 및 서비스', '기본 도구, 확장 기능, 네트워크, 파일 및 콘텐츠 보호',
    '네트워크 및 파일', '권한, 자격 증명, 엔드포인트 및 API 서비스',
  ],
  de: [
    'Plugins und Dienste', 'Integrierte Werkzeuge, Erweiterungen, Netzwerk, Dateien und Inhaltsschutz',
    'Netzwerk und Dateien', 'Berechtigungen, Zugangsdaten, Endpunkte und API-Dienste',
  ],
  fr: [
    'Extensions et services', 'Outils intégrés, extensions, réseau, fichiers et protection du contenu',
    'Réseau et fichiers', 'Autorisations, identifiants, points de terminaison et services API',
  ],
  es: [
    'Complementos y servicios', 'Herramientas integradas, extensiones, red, archivos y protección del contenido',
    'Red y archivos', 'Permisos, credenciales, puntos de conexión y servicios API',
  ],
  pt: [
    'Plugins e serviços', 'Ferramentas integradas, extensões, rede, arquivos e proteção do conteúdo',
    'Rede e arquivos', 'Permissões, credenciais, endpoints e serviços de API',
  ],
  ru: [
    'Плагины и службы', 'Встроенные инструменты, расширения, сеть, файлы и защита данных',
    'Сеть и файлы', 'Разрешения, учётные данные, конечные точки и API',
  ],
};
const otherLabels = [
  '内容保护', '返回工作台', '字体', '组件与卡片 · 独立设置', '空间外观', '设置', '展开完整设置',
  '导入后由你选择是否启用。停用或卸载不会删除已有内容。', '网络与文件权限', '第三方插件',
  'API 服务', '服务运行', 'HTTP 任务', '凭据', '出站端点', '刷新列表', '扩展插件',
  '文件读取与校验', '目录读取', '目录变化观察',
  'Codex 交互卡片',
];
// Flutter's CodexAssistCard labels, plus explicit accessibility text for removing chips.
const conversation = [
  'Codex 对话', '翻回外观设置', '模型连接', '新会话', '新建会话', '会话管理', '启用会话助手',
  '添加卡片引用', '移除引用卡片', '输入问题…', '展开输入框', '选择模型', '发送', '停止',
  '清除所选操作', '拖入卡片作为引用',
];
const englishConversation = [
  'Codex conversations', 'Show appearance', 'Model connection', 'New conversation',
  'New conversation', 'Manage conversation', 'Enable conversation assistant', 'Add card reference',
  'Remove card reference', 'Ask a question…', 'Expand message editor', 'Choose model', 'Send', 'Stop',
  'Clear selected action', 'Drop a card to reference it',
];
for (const [locale, expected] of Object.entries(navigation)) {
  test('settings and plugin navigation in ' + locale, () => {
    assert.deepEqual(navigation.zh.map(label => uiText(label, locale)), expected);
    for (const label of [...otherLabels, ...conversation]) {
      const text = uiText(label, locale);
      if (locale === 'zh') {
        assert.equal(text, label);
      } else {
        assert.equal(text, messages[locale][label], label);
        assert.ok(text.trim(), label);
        // The Japanese stop button uses the same two characters as Chinese.
        if (locale === 'ja' && label === '停止') assert.equal(text, '停止');
        else assert.notEqual(text, label);
      }
    }
    const card = uiText('Codex 交互卡片', locale);
    assert.match(card, /Codex/);
    assert.notEqual(card, uiText('翻到 Codex 对话', locale));
    assert.notEqual(uiText('发送', locale), uiText('停止', locale));
    assert.notEqual(uiText('添加卡片引用', locale), uiText('移除引用卡片', locale));
    if (locale === 'en') {
      assert.equal(card, 'Codex interaction card');
      assert.deepEqual(conversation.map(label => uiText(label, locale)), englishConversation);
    }
  });
}
