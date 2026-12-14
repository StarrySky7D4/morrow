import 'dart:convert';
import 'package:material_ui/material_ui.dart';

const layoutDescriptionHandler = 'layout.describe';
const layoutRequestType = 'morrow.ui.layout.request.v1';
const layoutOutputType = 'morrow.ui.layout.v1';
const maxLayoutSpecBytes = 16384;

enum WorkbenchRailPosition { left, right }

enum WorkbenchInspectorSide { right, left }

enum WorkbenchHeaderStyle { full, compact, minimal }

enum WorkbenchCardDensity { comfortable, balanced, compact }

const allowedInspectorModules = <String>[
  'quick-capture',
  'timer',
  'schedule',
  'countdown',
  'automation',
  'scratchpad',
];

/// Declarative, zero-privilege layout specification (`morrow.ui.layout.v1`).
/// Unknown optional fields are ignored so forward-compatible presets degrade cleanly.
@immutable
class UiLayoutSpec {
  const UiLayoutSpec({
    required this.id,
    required this.names,
    required this.descriptions,
    this.railPosition = WorkbenchRailPosition.left,
    this.railExpandedWidth = 236,
    this.railCompactWidth = 68,
    this.inspectorSide = WorkbenchInspectorSide.right,
    this.inspectorWidth = 320,
    this.headerStyle = WorkbenchHeaderStyle.full,
    this.showHero = true,
    this.showCornerTips = true,
    this.showFooterOverlay = true,
    this.showWorkspacePulse = true,
    this.cardDensity = WorkbenchCardDensity.balanced,
    this.maxGridColumns = 3,
    this.contentMaxWidth = 0,
    this.cardGap = 14,
    this.pagePadding = 20,
    this.inspectorModules = allowedInspectorModules,
  });

  final String id;
  final Map<String, String> names, descriptions;
  final WorkbenchRailPosition railPosition;
  final double railExpandedWidth;
  final double railCompactWidth;
  final WorkbenchInspectorSide inspectorSide;
  final double inspectorWidth;
  final WorkbenchHeaderStyle headerStyle;
  final bool showHero;
  final bool showCornerTips;
  final bool showFooterOverlay;
  final bool showWorkspacePulse;
  final WorkbenchCardDensity cardDensity;
  final int maxGridColumns;
  final double contentMaxWidth;
  final double cardGap;
  final double pagePadding;
  final List<String> inspectorModules;

  String name(Locale locale) => names[locale.languageCode] ?? names['en']!;

  String description(Locale locale) =>
      descriptions[locale.languageCode] ?? descriptions['en']!;

  static UiLayoutSpec get defaultPreset => builtinPresets.first;

  static const List<UiLayoutSpec> builtinPresets = [
    UiLayoutSpec(
      id: 'builtin.modern',
      names: {'zh': '现代工作台', 'en': 'Modern Studio'},
      descriptions: {
        'zh': '默认三栏工作台：左侧导航栏、右侧检查器与三列瀑布流。',
        'en': 'Default 3-pane studio with left rail, right inspector and 3-column grid.',
      },
    ),
    UiLayoutSpec(
      id: 'builtin.classic',
      names: {'zh': '经典疏朗', 'en': 'Spacious Classic'},
      descriptions: {
        'zh': '更宽裕的卡片间距与双列阅读视口，保留完整头部与提示。',
        'en': 'Relaxed card spacing and 2-column reading flow with full hero.',
      },
      railExpandedWidth: 248,
      cardDensity: WorkbenchCardDensity.comfortable,
      maxGridColumns: 2,
      cardGap: 18,
    ),
    UiLayoutSpec(
      id: 'builtin.compact-pro',
      names: {'zh': '高密效率', 'en': 'Compact Pro'},
      descriptions: {
        'zh': '紧凑标题栏、四列信息密度与精简侧栏，适合大屏多任务。',
        'en': 'Compact header, 4-column density and slim panels for wide screens.',
      },
      railExpandedWidth: 212,
      railCompactWidth: 60,
      inspectorWidth: 300,
      headerStyle: WorkbenchHeaderStyle.compact,
      showCornerTips: false,
      cardDensity: WorkbenchCardDensity.compact,
      maxGridColumns: 4,
      cardGap: 10,
      pagePadding: 14,
    ),
    UiLayoutSpec(
      id: 'builtin.zen-writer',
      names: {'zh': '沉浸写作', 'en': 'Zen Focus'},
      descriptions: {
        'zh': '隐藏横幅与底部提示条，居中限宽排版以减少视觉干扰。',
        'en': 'Centered reading column without hero, tips or footer clutter.',
      },
      headerStyle: WorkbenchHeaderStyle.minimal,
      showHero: false,
      showCornerTips: false,
      showFooterOverlay: false,
      maxGridColumns: 2,
      contentMaxWidth: 1080,
      cardGap: 16,
    ),
  ];

  static UiLayoutSpec? byId(String id) {
    for (final preset in builtinPresets) {
      if (preset.id == id) return preset;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'id': id,
    'name': names,
    'description': descriptions,
    'railPosition': railPosition.name,
    'railExpandedWidth': railExpandedWidth,
    'railCompactWidth': railCompactWidth,
    'inspectorSide': inspectorSide.name,
    'inspectorWidth': inspectorWidth,
    'headerStyle': headerStyle.name,
    'showHero': showHero,
    'showCornerTips': showCornerTips,
    'showFooterOverlay': showFooterOverlay,
    'showWorkspacePulse': showWorkspacePulse,
    'cardDensity': cardDensity.name,
    'maxGridColumns': maxGridColumns,
    'contentMaxWidth': contentMaxWidth,
    'cardGap': cardGap,
    'pagePadding': pagePadding,
    'inspectorModules': inspectorModules,
  };

  factory UiLayoutSpec.parse(String source, {String? expectedId}) {
    if (utf8.encode(source).length > maxLayoutSpecBytes) {
      throw const FormatException('Layout description budget');
    }
    final data = jsonDecode(source);
    if (data is! Map<String, dynamic> || data['schemaVersion'] != 1) {
      throw const FormatException('Unsupported UI layout plugin');
    }
    final rawId = data['id'];
    if (rawId is! String || rawId.isEmpty || rawId.length > 256) {
      throw const FormatException('Invalid layout id');
    }
    if (expectedId != null && rawId != expectedId) {
      throw const FormatException('Layout id mismatch');
    }

    Map<String, String> labels(String key) {
      final raw = data[key];
      if (raw is! Map) throw FormatException('Invalid layout $key');
      final value = Map<String, String>.from(raw);
      if (value['en']?.isNotEmpty != true ||
          value['zh']?.isNotEmpty != true ||
          value.values.any((s) => s.length > 256)) {
        throw FormatException('Invalid layout $key');
      }
      return Map.unmodifiable(value);
    }

    T enumField<T extends Enum>(String key, List<T> values, T fallback) {
      final raw = data[key];
      if (raw == null) return fallback;
      if (raw is! String) throw FormatException('Invalid layout $key');
      for (final item in values) {
        if (item.name == raw) return item;
      }
      throw FormatException('Invalid layout $key');
    }

    double doubleField(String key, double fallback, double min, double max) {
      final raw = data[key];
      if (raw == null) return fallback;
      if (raw is! num || !raw.isFinite) {
        throw FormatException('Invalid layout $key');
      }
      final v = raw.toDouble();
      if (v < min || v > max) {
        throw FormatException('Layout $key out of range');
      }
      return v;
    }

    bool boolField(String key, bool fallback) {
      final raw = data[key];
      if (raw == null) return fallback;
      if (raw is! bool) throw FormatException('Invalid layout $key');
      return raw;
    }

    final rawCols = data['maxGridColumns'];
    final int maxCols;
    if (rawCols == null) {
      maxCols = 3;
    } else if (rawCols is int && rawCols >= 1 && rawCols <= 4) {
      maxCols = rawCols;
    } else {
      throw const FormatException('Invalid maxGridColumns');
    }

    final rawMaxWidth = data['contentMaxWidth'];
    final double contentMaxWidth;
    if (rawMaxWidth == null) {
      contentMaxWidth = 0;
    } else if (rawMaxWidth is num && rawMaxWidth.isFinite) {
      final v = rawMaxWidth.toDouble();
      if (v != 0 && (v < 800 || v > 2400)) {
        throw const FormatException('Invalid contentMaxWidth');
      }
      contentMaxWidth = v;
    } else {
      throw const FormatException('Invalid contentMaxWidth');
    }

    final List<String> modules;
    final rawModules = data['inspectorModules'];
    if (rawModules == null) {
      modules = allowedInspectorModules;
    } else if (rawModules is List && rawModules.isNotEmpty) {
      final seen = <String>{};
      final parsed = <String>[];
      for (final item in rawModules) {
        if (item is! String || !allowedInspectorModules.contains(item)) {
          throw const FormatException('Invalid inspectorModules entry');
        }
        if (seen.add(item)) parsed.add(item);
      }
      modules = List.unmodifiable(parsed);
    } else {
      throw const FormatException('Invalid inspectorModules');
    }

    return UiLayoutSpec(
      id: rawId,
      names: labels('name'),
      descriptions: labels('description'),
      railPosition: enumField(
        'railPosition',
        WorkbenchRailPosition.values,
        WorkbenchRailPosition.left,
      ),
      railExpandedWidth: doubleField('railExpandedWidth', 236, 180, 300),
      railCompactWidth: doubleField('railCompactWidth', 68, 56, 84),
      inspectorSide: enumField(
        'inspectorSide',
        WorkbenchInspectorSide.values,
        WorkbenchInspectorSide.right,
      ),
      inspectorWidth: doubleField('inspectorWidth', 320, 260, 420),
      headerStyle: enumField(
        'headerStyle',
        WorkbenchHeaderStyle.values,
        WorkbenchHeaderStyle.full,
      ),
      showHero: boolField('showHero', true),
      showCornerTips: boolField('showCornerTips', true),
      showFooterOverlay: boolField('showFooterOverlay', true),
      showWorkspacePulse: boolField('showWorkspacePulse', true),
      cardDensity: enumField(
        'cardDensity',
        WorkbenchCardDensity.values,
        WorkbenchCardDensity.balanced,
      ),
      maxGridColumns: maxCols,
      contentMaxWidth: contentMaxWidth,
      cardGap: doubleField('cardGap', 14, 8, 24),
      pagePadding: doubleField('pagePadding', 20, 8, 32),
      inspectorModules: modules,
    );
  }
}
