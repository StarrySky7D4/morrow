import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:morrow_studio/appearance.dart';
import 'package:morrow_studio/collapsible_panel.dart';
import 'package:morrow_studio/liquid_glass.dart';
import 'package:morrow_studio/neumorphic_controls.dart';
import 'package:morrow_studio/plugins/plugin_library.dart';
import 'package:morrow_studio/surface_motion.dart';
import 'package:morrow_studio/theme_plugins/theme_plugin_controller.dart';
import 'package:morrow_studio/ui/ui_plugin_studio_section.dart';
import 'package:morrow_studio/ui/workbench_motion.dart';
import 'package:morrow_studio/ui_plugins/effect_plugin_controller.dart';
import 'package:morrow_studio/ui_plugins/layout_plugin_controller.dart';
import 'package:morrow_studio/ui_plugins/ui_effect_spec.dart';
import 'package:morrow_studio/ui_plugins/ui_layout_spec.dart';
import 'theme_plugin_fixture.dart' as theme_fixture;

const _layoutId = 'org.morrow.layout.zen';
const _otherLayoutId = 'org.example.layout.compact';
const _effectId = 'org.morrow.effect.eco-glass';
const _otherEffectId = 'org.example.effect.vivid';

const _layoutHandlers = [
  PluginTransformHandler(
    name: layoutDescriptionHandler,
    inputType: layoutRequestType,
    outputType: layoutOutputType,
    maxInputBytes: 1,
    maxOutputBytes: 16384,
  ),
];

const _effectHandlers = [
  PluginTransformHandler(
    name: effectDescriptionHandler,
    inputType: effectRequestType,
    outputType: effectOutputType,
    maxInputBytes: 1,
    maxOutputBytes: 16384,
  ),
];

PluginLibraryEntry _layoutEntry(String id, {bool enabled = false}) =>
    PluginLibraryEntry(
      id: id,
      name: id == _layoutId ? '禅意双栏布局' : '另一布局',
      version: '1.0.0',
      digest: Uint8List.fromList(List.filled(32, id == _layoutId ? 11 : 12)),
      enabled: enabled,
      builtin: false,
      available: true,
      declared: const [],
      approved: const [],
      dependencies: const [],
      handlers: _layoutHandlers,
      issue: '',
    );

PluginLibraryEntry _effectEntry(String id, {bool enabled = false}) =>
    PluginLibraryEntry(
      id: id,
      name: id == _effectId ? '低耗柔玻效果' : '另一效果',
      version: '1.0.0',
      digest: Uint8List.fromList(List.filled(32, id == _effectId ? 21 : 22)),
      enabled: enabled,
      builtin: false,
      available: true,
      declared: const [],
      approved: const [],
      dependencies: const [],
      handlers: _effectHandlers,
      issue: '',
    );

/// Simulates the Rust registry's orthogonal 3-slot mutual exclusion:
/// Theme, Layout, and Effect plugins can be active together while peers in
/// the same category remain mutually exclusive.
class _UiPluginsBackend extends theme_fixture.ThemeBackend {
  _UiPluginsBackend() : super() {
    entries = [
      ...entries,
      _layoutEntry(_layoutId),
      _layoutEntry(_otherLayoutId),
      _effectEntry(_effectId),
      _effectEntry(_otherEffectId),
    ];
    final layoutJson =
        jsonDecode(File('plugins/layout_zen/layout.json').readAsStringSync())
            as Map<String, dynamic>;
    layoutDescriptions[_layoutId] = jsonEncode(layoutJson);
    layoutDescriptions[_otherLayoutId] = jsonEncode({
      ...layoutJson,
      'id': _otherLayoutId,
      'maxGridColumns': 4,
      'railPosition': 'right',
    });

    final effectJson =
        jsonDecode(
              File('plugins/effect_eco_glass/effect.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    effectDescriptions[_effectId] = jsonEncode(effectJson);
    effectDescriptions[_otherEffectId] = jsonEncode({
      ...effectJson,
      'id': _otherEffectId,
      'performanceTier': 'high',
      'blurScale': 1.2,
      'maxBlurSigma': 14,
      'enableBackdropBlur': true,
      'enableLiquidRefraction': true,
    });
  }

  final layoutDescriptions = <String, String>{};
  final effectDescriptions = <String, String>{};

  @override
  Future<void> configureExternal(
    PluginLibraryEntry value,
    BigInt revision,
    List<String> approved,
    bool enable,
  ) async {
    if (value.isTheme) {
      return super.configureExternal(value, revision, approved, enable);
    }
    if (!value.isLayout && !value.isEffect) {
      return super.configureExternal(value, revision, approved, enable);
    }
    if (revision != this.revision) throw StateError('stale decision');
    configurations++;
    this.revision += BigInt.one;
    entries = [
      for (final item in entries)
        if (value.isLayout && item.isLayout)
          _layoutEntry(
            item.id,
            enabled: item.id == value.id
                ? enable
                : (enable ? false : item.enabled),
          )
        else if (value.isEffect && item.isEffect)
          _effectEntry(
            item.id,
            enabled: item.id == value.id
                ? enable
                : (enable ? false : item.enabled),
          )
        else
          item,
    ];
  }

  @override
  Future<Uint8List> transformExternal(
    PluginLibraryEntry value,
    BigInt revision,
    PluginTransformHandler handler,
    Uint8List input,
  ) async {
    if (value.isTheme) {
      return super.transformExternal(value, revision, handler, input);
    }
    if (!value.isLayout && !value.isEffect) {
      return super.transformExternal(value, revision, handler, input);
    }
    if (revision != this.revision ||
        !entries.singleWhere((e) => e.id == value.id).enabled) {
      throw StateError('not authorized');
    }
    if (handler.name == layoutDescriptionHandler) {
      return Uint8List.fromList(utf8.encode(layoutDescriptions[value.id]!));
    }
    if (handler.name == effectDescriptionHandler) {
      return Uint8List.fromList(utf8.encode(effectDescriptions[value.id]!));
    }
    return Uint8List(0);
  }
}

class _FailingLayoutStore implements LayoutPluginStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async => throw StateError('disk full');
}

class _FailingEffectStore implements EffectPluginStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async => throw StateError('disk full');
}

void main() {
  group('UiLayoutSpec & UiEffectSpec validation', () {
    test('UiLayoutSpec roundtrips toJson and rejects invalid payloads', () {
      final preset = UiLayoutSpec.byId('builtin.compact-pro')!;
      final parsed = UiLayoutSpec.parse(
        jsonEncode(preset.toJson()),
        expectedId: 'builtin.compact-pro',
      );
      expect(parsed.maxGridColumns, 4);
      expect(parsed.headerStyle, WorkbenchHeaderStyle.compact);
      expect(parsed.cardDensity, WorkbenchCardDensity.compact);

      expect(
        () => UiLayoutSpec.parse(
          jsonEncode({...preset.toJson(), 'schemaVersion': 2}),
        ),
        throwsFormatException,
      );
      expect(
        () => UiLayoutSpec.parse(
          jsonEncode({...preset.toJson(), 'railPosition': 'top'}),
        ),
        throwsFormatException,
      );
      expect(
        () => UiLayoutSpec.parse(
          jsonEncode({...preset.toJson(), 'maxGridColumns': 9}),
        ),
        throwsFormatException,
      );
      expect(
        () => UiLayoutSpec.parse(
          jsonEncode({
            ...preset.toJson(),
            'inspectorModules': ['unknown-widget'],
          }),
        ),
        throwsFormatException,
      );
      expect(
        () => UiLayoutSpec.parse('x' * (maxLayoutSpecBytes + 1)),
        throwsFormatException,
      );
    });

    test(
      'UiEffectSpec roundtrips, applies Eco caps, and rejects bad values',
      () {
        final crystal = UiEffectSpec.byId('builtin.crystalline')!;
        final parsed = UiEffectSpec.parse(
          jsonEncode(crystal.toJson()),
          expectedId: 'builtin.crystalline',
        );
        expect(parsed.performanceTier, UiPerformanceTier.high);
        expect(parsed.blurScale, 1.15);

        final capped = parsed.withEcoCaps();
        expect(capped.performanceTier, UiPerformanceTier.eco);
        expect(capped.blurScale, 0);
        expect(capped.maxBlurSigma, 0);
        expect(capped.enableBackdropBlur, isFalse);
        expect(capped.enableLiquidRefraction, isFalse);
        expect(capped.enableAmbientGrain, isFalse);
        expect(capped.enableAmbientGlow, isFalse);
        expect(capped.enableHeroOrb, isFalse);
        expect(capped.enableHoverLift, isFalse);

        expect(
          () => UiEffectSpec.parse(
            jsonEncode({...crystal.toJson(), 'blurScale': 5.0}),
          ),
          throwsFormatException,
        );
        expect(
          () => UiEffectSpec.parse('y' * (maxEffectSpecBytes + 1)),
          throwsFormatException,
        );
      },
    );
  });

  group('UI plugin controllers & 3-slot orthogonality', () {
    test('LayoutPluginController switches presets and rolls back failures', () async {
      final store = MemoryLayoutPluginStore();
      final controller = LayoutPluginController(store: store);
      await controller.restore();
      expect(controller.preset.id, 'builtin.modern');

      expect(await controller.selectPreset('builtin.zen-writer'), isTrue);
      expect(controller.effectiveLayout.showHero, isFalse);
      expect(controller.effectiveLayout.contentMaxWidth, 1080);

      final restored = LayoutPluginController(store: store);
      await restored.restore();
      expect(restored.preset.id, 'builtin.zen-writer');

      final failing = LayoutPluginController(store: _FailingLayoutStore());
      expect(await failing.selectPreset('builtin.compact-pro'), isFalse);
      expect(failing.preset.id, 'builtin.modern');
      expect(failing.error, isNotNull);
    });

    test('EffectPluginController enforces Eco caps over preset or plugin', () async {
      final controller = EffectPluginController(store: MemoryEffectPluginStore());
      await controller.restore();
      expect(controller.ecoEffective, isFalse);

      expect(await controller.selectPreset('builtin.crystalline'), isTrue);
      expect(controller.effectiveEffect.enableBackdropBlur, isTrue);

      expect(await controller.setEcoMode(true), isTrue);
      expect(controller.ecoEffective, isTrue);
      expect(controller.effectiveEffect.enableBackdropBlur, isFalse);
      expect(controller.effectiveEffect.blurScale, 0);

      final failing = EffectPluginController(store: _FailingEffectStore());
      expect(await failing.selectPreset('builtin.tactile'), isFalse);
      expect(failing.preset.id, 'builtin.balanced');
      expect(failing.error, isNotNull);
    });

    test(
      'Theme, Layout and Effect external plugins activate orthogonally',
      () async {
        final backend = _UiPluginsBackend();
        final themes = ThemePluginController(
          backend: backend,
          store: MemoryThemePluginStore(),
        );
        final layouts = LayoutPluginController(
          backend: backend,
          store: MemoryLayoutPluginStore(),
        );
        final effects = EffectPluginController(
          backend: backend,
          store: MemoryEffectPluginStore(),
        );

        await Future.wait([
          themes.restore(),
          layouts.restore(),
          effects.restore(),
        ]);

        expect(themes.entries.map((e) => e.id), [
          theme_fixture.themeId,
          theme_fixture.otherThemeId,
        ]);
        expect(layouts.entries.map((e) => e.id), [_layoutId, _otherLayoutId]);
        expect(effects.entries.map((e) => e.id), [_effectId, _otherEffectId]);

        expect(await themes.activate(theme_fixture.themeId), isTrue);
        expect(await layouts.activate(_layoutId), isTrue);
        expect(await effects.activate(_effectId), isTrue);

        await Future.wait([themes.refresh(), layouts.refresh(), effects.refresh()]);
        expect(themes.active, isTrue);
        expect(themes.plugin?.id, theme_fixture.themeId);
        expect(layouts.externalActive, isTrue);
        expect(layouts.plugin?.id, _layoutId);
        expect(layouts.effectiveLayout.inspectorModules, [
          'quick-capture',
          'timer',
          'scratchpad',
        ]);
        expect(effects.externalActive, isTrue);
        expect(effects.plugin?.id, _effectId);
        expect(effects.effectiveEffect.enableBackdropBlur, isFalse);

        // Switching layout only replaces layout; theme & effect remain active.
        expect(await layouts.activate(_otherLayoutId), isTrue);
        await Future.wait([themes.refresh(), layouts.refresh(), effects.refresh()]);
        expect(layouts.plugin?.id, _otherLayoutId);
        expect(layouts.effectiveLayout.railPosition, WorkbenchRailPosition.right);
        expect(themes.plugin?.id, theme_fixture.themeId);
        expect(effects.plugin?.id, _effectId);
      },
    );
  });

  group('UiPluginStudioSection & performance fast-paths', () {
    testWidgets(
      'UiPluginStudioSection renders cleanly at 300px + 2x textScale and copies JSON spec',
      (tester) async {
        tester.view.physicalSize = const Size(300, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        String? copiedText;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final backend = _UiPluginsBackend();
        final themes = ThemePluginController(
          backend: backend,
          store: MemoryThemePluginStore(),
        );
        final layouts = LayoutPluginController(
          backend: backend,
          store: MemoryLayoutPluginStore(),
        );
        final effects = EffectPluginController(
          backend: backend,
          store: MemoryEffectPluginStore(),
        );
        await Future.wait([
          themes.restore(),
          layouts.restore(),
          effects.restore(),
        ]);

        const palette = Palette(StudioTheme.white, GlassMode.frosted);
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: const [
              L10n.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: L10n.supportedLocales,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(300, 1000),
                textScaler: TextScaler.linear(2),
              ),
              child: LayoutPluginScope(
                controller: layouts,
                child: EffectPluginScope(
                  controller: effects,
                  child: ThemePluginScope(
                    controller: themes,
                    child: const Scaffold(
                      body: SingleChildScrollView(
                        child: SizedBox(
                          width: 300,
                          child: UiPluginStudioSection(palette: palette),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('layout-preset-builtin.compact-pro')),
        );
        await tester.pumpAndSettle();
        expect(layouts.preset.id, 'builtin.compact-pro');

        final ecoToggle = find.byKey(const ValueKey('ui-effect-eco-toggle'));
        await tester.ensureVisible(ecoToggle);
        await tester.tap(ecoToggle);
        await tester.pumpAndSettle();
        expect(effects.ecoEffective, isTrue);

        final copySpec = find.byKey(const ValueKey('ui-plugin-copy-spec'));
        await tester.ensureVisible(copySpec);
        await tester.tap(copySpec);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('ui-plugin-copied-notice')),
          findsOneWidget,
        );
        final decoded = jsonDecode(copiedText!) as Map<String, dynamic>;
        expect(decoded['schema'], 'morrow.ui.bundle.v1');
        expect((decoded['layout'] as Map)['id'], 'builtin.compact-pro');
        expect((decoded['effect'] as Map)['performanceTier'], 'eco');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Eco & reduced-overhead fast-paths omit unnecessary animation/shader layers',
      (tester) async {
        final ecoEffect = UiEffectSpec.byId('builtin.eco')!;
        final ecoPalette = Palette(
          StudioTheme.white,
          GlassMode.frosted,
          BackgroundMode.ambient,
          0,
          .76,
          null,
          null,
          true,
          20,
          0,
          null,
          20,
          false,
          null,
          const SurfaceSettings(),
          null,
          false,
          ecoEffect,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: AppearanceScope(
              palette: ecoPalette,
              child: MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Column(
                  children: [
                    const KeyedSubtree(
                      key: ValueKey('reveal-scope'),
                      child: StaggeredReveal(
                        index: 2,
                        child: SizedBox(key: ValueKey('reveal-leaf'), width: 10),
                      ),
                    ),
                    const CollapsiblePanel(
                      key: ValueKey('collapsible-panel'),
                      expanded: false,
                      child: SizedBox(
                        key: ValueKey('collapsed-leaf'),
                        width: 10,
                      ),
                    ),
                    NeumorphicSurface(
                      palette: ecoPalette,
                      child: const SizedBox(
                        key: ValueKey('flat-leaf'),
                        width: 10,
                      ),
                    ),
                    const SurfaceInteraction(
                      key: ValueKey('eco-hover-surface'),
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                      child: SizedBox(key: ValueKey('hover-leaf'), width: 10),
                    ),
                    LiquidGlassSurface(
                      key: const ValueKey('glass-surface'),
                      tint: ecoPalette.surface,
                      dark: false,
                      borderRadius: BorderRadius.circular(12),
                      backdropEnabled: false,
                      blurScale: ecoPalette.blurScale,
                      maxBlurSigma: ecoPalette.maxBlurSigma,
                      material: const GlassMaterial(
                        blur: 0,
                        liquid: 0,
                        decoration: BoxDecoration(),
                      ),
                      child: const SizedBox(
                        key: ValueKey('glass-leaf'),
                        width: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('reveal-leaf')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('reveal-scope')),
            matching: find.byType(SlideTransition),
          ),
          findsNothing,
        );

        final panelFinder = find.byKey(const ValueKey('collapsible-panel'));
        final ticker = tester.widget<TickerMode>(
          find.descendant(
            of: panelFinder,
            matching: find.byType(TickerMode),
          ),
        );
        expect(ticker.enabled, isFalse);

        expect(find.byKey(const ValueKey('hover-leaf')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('eco-hover-surface')),
            matching: find.byType(AnimatedScale),
          ),
          findsNothing,
        );

        expect(find.byKey(const ValueKey('flat-leaf')), findsOneWidget);
        expect(find.byKey(const ValueKey('glass-leaf')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('glass-surface')),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('glass-surface')),
            matching: find.byType(MouseRegion),
          ),
          findsNothing,
        );
      },
    );
  });
}
