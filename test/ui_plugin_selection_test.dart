import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'package:morrow_studio/appearance.dart';
import 'package:morrow_studio/plugins/plugin_library.dart';
import 'package:morrow_studio/theme_plugins/theme_plugin_controller.dart';
import 'package:morrow_studio/theme_plugins/theme_plugin_tile.dart';
import 'package:morrow_studio/ui/ui_plugin_studio_section.dart';
import 'package:morrow_studio/ui_plugins/effect_plugin_controller.dart';
import 'package:morrow_studio/ui_plugins/layout_plugin_controller.dart';
import 'package:morrow_studio/ui_plugins/ui_effect_spec.dart';
import 'package:morrow_studio/ui_plugins/ui_layout_spec.dart';
import 'package:morrow_studio/ui_plugins/ui_plugin_controller.dart';

import 'plugin_library_test.dart' show click;
import 'theme_plugin_fixture.dart';

const _layout = PluginTransformHandler(
  name: layoutDescriptionHandler,
  inputType: layoutRequestType,
  outputType: layoutOutputType,
  maxInputBytes: 1,
  maxOutputBytes: 16384,
);
const _effect = PluginTransformHandler(
  name: effectDescriptionHandler,
  inputType: effectRequestType,
  outputType: effectOutputType,
  maxInputBytes: 1,
  maxOutputBytes: 16384,
);

const _handlers = {
  'layout': [_layout],
  'effect': [_effect],
  'theme': themeHandlers,
  'mixed': [_layout, _effect, ...themeHandlers],
};

PluginLibraryEntry _package(
  String name, {
  bool enabled = false,
  int version = 1,
}) => PluginLibraryEntry(
  id: 'org.example.$name',
  name: name,
  version: '$version.0.0',
  digest: Uint8List(32)..[31] = version,
  enabled: enabled,
  builtin: false,
  available: true,
  declared: const [],
  approved: const [],
  dependencies: const [],
  handlers: _handlers[name]!,
  issue: '',
);

class _Registry extends ThemeBackend {
  _Registry() {
    entries = [for (final name in _handlers.keys) _package(name)];
  }

  String? broken;
  bool denyDisable = false;
  bool replaceOnDisable = false;
  bool failReadback = false;
  bool _nextPageFails = false;

  @override
  Future<PluginLibraryPage> pluginPage({
    String cursor = '',
    BigInt? revision,
  }) async {
    if (_nextPageFails) {
      _nextPageFails = false;
      throw StateError('readback unavailable');
    }
    return super.pluginPage(cursor: cursor, revision: revision);
  }

  final rejection = StateError('disable denied');
  int requests = 0;
  int badDescriptions = 0;

  void upgrade(String name) {
    revision += BigInt.one;
    entries = [
      for (final e in entries) e.name == name ? _package(name, version: 2) : e,
    ];
  }

  @override
  Future<void> configureExternal(
    PluginLibraryEntry value,
    BigInt revision,
    List<String> approved,
    bool enable,
  ) async {
    requests++;
    expect(revision, this.revision);
    expect(approved, isEmpty);
    expect(entries.singleWhere((e) => e.id == value.id).digest, value.digest);
    if (!enable && denyDisable) {
      _nextPageFails = failReadback;
      throw rejection;
    }
    this.revision += BigInt.one;
    if (!enable && replaceOnDisable) {
      entries = [
        for (final e in entries)
          e.id == value.id ? _package(e.name, enabled: true, version: 2) : e,
      ];
      return;
    }
    // The registry disables a whole package on any overlapping slot.
    entries = [
      for (final e in entries)
        if (e.id == value.id)
          _package(value.name, enabled: enable, version: value.digest.last)
        else if (enable &&
            e.enabled &&
            ((e.isLayout && value.isLayout) ||
                (e.isTheme && value.isTheme) ||
                (e.isEffect && value.isEffect)))
          _package(e.name, version: e.digest.last)
        else
          e,
    ];
  }

  @override
  Future<Uint8List> transformExternal(
    PluginLibraryEntry value,
    BigInt revision,
    PluginTransformHandler handler,
    Uint8List input,
  ) async {
    expect(this.revision, revision);
    expect(value.enabled, isTrue);
    if (value.name == broken) {
      badDescriptions++;
      return utf8.encode('{');
    }
    final source = switch (handler.name) {
      layoutDescriptionHandler => File(
        'plugins/layout_zen/layout.json',
      ).readAsStringSync(),
      effectDescriptionHandler => File(
        'plugins/effect_eco_glass/effect.json',
      ).readAsStringSync(),
      themeDescriptionHandler => descriptions[themeId]!,
      _ => throw StateError('unexpected call'),
    };
    final data = jsonDecode(source) as Map<String, dynamic>;
    return utf8.encode(jsonEncode(data..['id'] = value.id));
  }
}

const _palette = Palette(StudioTheme.white, GlassMode.frosted);

void main() {
  late _Registry api;
  late LayoutPluginController layouts;
  late EffectPluginController effects;
  late ThemePluginController themes;
  late MemoryLayoutPluginStore layoutStore;
  late MemoryEffectPluginStore effectStore;
  Future<void> prepare() async {
    api = _Registry();
    layoutStore = MemoryLayoutPluginStore();
    effectStore = MemoryEffectPluginStore();
    layouts = LayoutPluginController(store: layoutStore, backend: api);
    effects = EffectPluginController(store: effectStore, backend: api);
    themes = ThemePluginController(
      store: MemoryThemePluginStore(),
      backend: api,
    );
    addTearDown(layouts.dispose);
    addTearDown(effects.dispose);
    addTearDown(themes.dispose);
    await UiPluginController.restoreAll([layouts, effects, themes]);
  }

  Future<void> mount(WidgetTester t) async {
    await prepare();
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          L10n.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: L10n.supportedLocales,
        home: LayoutPluginScope(
          controller: layouts,
          child: EffectPluginScope(
            controller: effects,
            child: ThemePluginScope(
              controller: themes,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      Builder(
                        builder: (context) => ThemePluginTile(
                          controller: ThemePluginScope.of(context)!,
                          palette: _palette,
                          onSelected: () {},
                        ),
                      ),
                      const UiPluginStudioSection(palette: _palette),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  test('startup and refresh each read a single shared catalog', () async {
    await prepare();
    // Four records in two pages and the final revision check.
    expect(api.pages, hasLength(3));
    await UiPluginController.refreshAll([themes, layouts, effects]);
    expect(api.pages, hasLength(6));
  });

  test(
    'a replacement during deactivation prevents saving the preset',
    () async {
      await prepare();
      expect(await layouts.activate('org.example.mixed'), isTrue);
      api.replaceOnDisable = true;
      expect(await layouts.selectPreset('builtin.compact-pro'), isFalse);
      expect(layoutStore.value, isNull);
      expect(layouts.error, isA<UiPluginSelectionChanged>());
      expect(effects.entries.singleWhere((e) => e.enabled).version, '2.0.0');
      expect(api.requests, 2);
    },
  );

  testWidgets('a stale material switch cannot modify the new theme version', (
    t,
  ) async {
    await mount(t);
    const id = 'org.example.theme';
    await click(t, 'theme-plugin-$id');
    const key = ValueKey('theme-plugin-full-override');
    final oldToggle = t.widget<SwitchListTile>(find.byKey(key)).onChanged!;
    api.upgrade('theme');
    await themes.refresh();
    expect(await themes.activate(id), isTrue);
    await t.pumpAndSettle();
    oldToggle(true);
    await t.pumpAndSettle();
    expect(themes.error, isA<UiPluginSelectionChanged>());
    expect(await themes.store.read(), isNull);
    expect(themes.fullOverride, isFalse);
    await click(t, 'theme-plugin-full-override');
    expect(themes.fullOverride, isTrue);
  });

  test('a queued material change stays bound to the original theme', () async {
    await prepare();
    expect(await themes.activate('org.example.theme'), isTrue);
    final change = layouts.activate('org.example.mixed');
    final toggle = themes.setFullOverride(true);
    expect(await change, isTrue);
    expect(await toggle, isFalse);
    expect(themes.plugin?.id, 'org.example.mixed');
    expect(themes.error, isA<UiPluginSelectionChanged>());
    expect(await themes.store.read(), isNull);
    expect(themes.fullOverride, isFalse);
  });

  for (final slot in ['layout', 'effect', 'theme']) {
    UiPluginController controller() => switch (slot) {
      'layout' => layouts,
      'effect' => effects,
      _ => themes,
    };
    final id = 'org.example.$slot';
    final button = '$slot-plugin-$id';

    testWidgets('$slot button retains the version displayed before refresh', (
      t,
    ) async {
      await mount(t);
      final oldTap = t
          .widget<OutlinedButton>(find.byKey(ValueKey(button)))
          .onPressed!;
      api.upgrade(slot);
      await controller().refresh();
      await t.pumpAndSettle();
      oldTap();
      await t.pumpAndSettle();
      expect(api.requests, 0);
      expect(controller().error, isA<UiPluginSelectionChanged>());
      expect(controller().view.hasEnabled, isFalse);
      await click(t, button);
      expect(api.requests, 1);
      expect(
        controller().entries.singleWhere((e) => e.enabled).version,
        '2.0.0',
      );
    });

    test(
      '$slot queue pins the previous revision and every digest byte',
      () async {
        await prepare();
        final c = controller();
        final refresh = c.refresh();
        final queued = c.activate(id);
        api.revision += BigInt.one;
        await refresh;
        expect(await queued, isFalse);
        expect(api.requests, 0);
        api.entries.singleWhere((e) => e.id == id).digest[31]++;
        expect(await c.activate(id), isFalse);
        expect(api.requests, 0);
      },
    );

    testWidgets('$slot remains recoverable after a bad descriptor', (t) async {
      await mount(t);
      api.broken = slot;
      await click(t, button);
      expect(controller().view.hasEnabled, isTrue);
      expect(controller().plugin, isNull);
      expect(controller().error, isNotNull);
      await click(t, '$slot-plugin-deactivate');
      expect(controller().view.hasEnabled, isFalse);
      expect(controller().error, isNull);
      expect(api.badDescriptions, 1);
      await click(t, button);
      await click(t, '$slot-plugin-org.example.mixed');
      expect(controller().entries.singleWhere((e) => e.enabled).name, 'mixed');
      expect(controller().plugin, isNotNull);
      expect(api.badDescriptions, 2);
    });

    testWidgets('$slot old disable cannot affect a replacement', (t) async {
      await mount(t);
      await click(t, button);
      final key = ValueKey('$slot-plugin-deactivate');
      final oldTap = t.widget<TextButton>(find.byKey(key)).onPressed!;
      api.upgrade(slot);
      await controller().refresh();
      expect(await controller().activate(id), isTrue);
      await t.pumpAndSettle();
      oldTap();
      await t.pumpAndSettle();
      expect(api.requests, 2);
      expect(controller().view.hasEnabled, isTrue);
      expect(controller().error, isA<UiPluginSelectionChanged>());
    });

    if (slot == 'theme') continue;
    final preset = slot == 'layout' ? 'builtin.compact-pro' : 'builtin.tactile';
    testWidgets('$slot preset cannot hide a failed disable', (t) async {
      await mount(t);
      await click(t, button);
      api.denyDisable = true;
      await click(t, '$slot-preset-$preset');
      expect(controller().view.hasEnabled, isTrue);
      expect(controller().error, isStateError);
      expect(find.byKey(ValueKey('$slot-plugin-error')), findsOneWidget);
      expect(layoutStore.value, isNull);
      expect(effectStore.value, isNull);
      api.denyDisable = false;
      await click(t, '$slot-preset-$preset');
      expect(controller().view.hasEnabled, isFalse);
      expect(controller().error, isNull);
      expect(
        slot == 'layout' ? layoutStore.value : effectStore.value,
        contains(preset),
      );
    });
  }

  testWidgets(
    'replacing a mixed plugin updates every slot and the Eco budget',
    (t) async {
      await mount(t);
      await click(t, 'theme-plugin-org.example.mixed');
      expect(
        themes.active && layouts.externalActive && effects.externalActive,
        isTrue,
      );
      expect(effects.ecoEffective, isTrue);
      await click(t, 'layout-plugin-org.example.layout');
      expect(layouts.plugin?.id, 'org.example.layout');
      expect(effects.plugin, isNull);
      expect(effects.view.hasEnabled, isFalse);
      expect(effects.ecoEffective, isFalse);
      expect(themes.active, isFalse);
      expect(themes.view.hasEnabled, isFalse);
      expect(api.requests, 2);
    },
  );

  test(
    'configuration error survives a failed readback and later clears',
    () async {
      await prepare();
      expect(await layouts.activate('org.example.mixed'), isTrue);
      api.denyDisable = api.failReadback = true;
      expect(await layouts.selectPreset('builtin.compact-pro'), isFalse);
      expect(layouts.error, same(api.rejection));
      expect(layoutStore.value, isNull);
      expect(themes.active || effects.externalActive, isFalse);
      expect(effects.error, isStateError);
      api.denyDisable = api.failReadback = false;
      await effects.refresh();
      expect(layouts.error, isNull);
      expect(
        layouts.externalActive && themes.active && effects.externalActive,
        isTrue,
      );
    },
  );

  test('a peer refresh does not hide a refusal at the same revision', () async {
    await prepare();
    expect(await layouts.activate('org.example.mixed'), isTrue);
    api.denyDisable = true;
    expect(await layouts.deactivate(), isFalse);
    await effects.refresh();
    expect(layouts.error, same(api.rejection));
    expect(await effects.activate('org.example.effect'), isTrue);
    expect(layouts.error, isNull);
    expect(layouts.externalActive, isFalse);
  });

  testWidgets('Eco toggle reflects the override even on an Eco preset', (
    t,
  ) async {
    await mount(t);
    await click(t, 'effect-preset-builtin.eco');
    const key = 'ui-effect-eco-toggle';
    bool shown() =>
        t.widget<SwitchListTile>(find.byKey(const ValueKey(key))).value;
    expect(shown(), isFalse);
    expect(effects.ecoEffective, isTrue);
    await click(t, key);
    expect(shown(), isTrue);
    await click(t, key);
    expect(shown(), isFalse);
    expect(effects.ecoOverride, isFalse);
    expect(effects.ecoEffective, isTrue);
  });
}
