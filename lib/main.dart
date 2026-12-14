import 'plugins/codex_assist.dart';
import 'plugins/codex_assist_card.dart';
import 'plugins/codex_sessions.dart';
import 'plugins/codex_reference.dart';
import 'plugins/credential_manager.dart';
import 'plugins/endpoint_control.dart';
import 'plugins/io_task_control.dart';
import 'theme_plugins/theme_plugin_controller.dart';
import 'theme_plugins/theme_artwork.dart';
import 'editor_draft_handoff_recovery_dialog.dart';
import 'plugins/editor_draft.dart';
import 'plugins/editor_draft_owner.dart';
import 'plugins/editor_draft_session.dart';
import 'plugins/editor_draft_review.dart';
import 'plugins/editor_draft_resume.dart';
import 'windows_editor_shortcuts.dart';
import 'plugins/editor_draft_retirement.dart';
import 'editor_draft_recovery_dialog.dart';
import 'plugins/editor_draft_binding.dart';
import 'plugins/editor_draft_workspace.dart';
import 'plugins/editor_draft_handoff_coordinator.dart';
import 'editor_draft_import_recovery_dialog.dart';
import 'plugins/editor_draft_import.dart';
import 'plugins/editor_draft_import_decision_coordinator.dart';
import 'editor_recovery_dialog.dart';
import 'plugins/editor_recovery.dart';
import 'plugins/versioned_ui_validation.dart';
import 'plugins/versioned_content.dart';
import 'plugins/versioned_idea_view.dart';
import 'plugins/versioned_editor.dart';
import 'plugins/versioned_editor_adapter.dart';
import 'versioned_task_panel.dart';
import 'fonts/font_choice.dart';
import 'save_recovery.dart';
import 'save_recovery_dialog.dart';
import 'fonts/font_repository.dart';
import 'fonts/font_settings.dart';
import 'package:morrow_i18n/morrow_i18n.dart';
import 'plugins/workbench_ids.dart';
import 'plugins/host_notices.dart';
import 'plugins/workbench_labels.dart';
import 'plugins/query_coordinator.dart';
import 'plugins/editor_session.dart';
import 'plugins/plugin_tools.dart';
import 'plugins/plugin_library.dart';
import 'plugins/bootstrap_stub.dart'
    if (dart.library.io) 'plugins/bootstrap_native.dart'
    if (dart.library.js_interop) 'plugins/bootstrap_web.dart'
    as bootstrap;
import 'plugins/studio_backend.dart';
import 'plugins/workbench_backend.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:file_selector/file_selector.dart';
import 'package:super_clipboard/super_clipboard.dart';
import 'attachments/attachment.dart';
import 'attachments/attachment_view.dart';
import 'attachments/clipboard_import.dart';
import 'music/music_controller.dart';
import 'music/music_panel.dart';
import 'little_tips.dart';
import 'tip_preferences.dart';
import 'card_tips_editor.dart';
import 'pending_ui_writes.dart';
import 'card_order_preferences.dart';
import 'hold_reorder.dart';
import 'dart:math' as math;
import 'appearance.dart';
import 'animated_slider_style.dart';
import 'style_depth_slider.dart';
import 'visual_style_picker.dart';
import 'neumorphic_controls.dart';
import 'experimental_controls.dart';
import 'style_input_border.dart';
import 'surface_motion.dart';
import 'component_context_menu.dart';
import 'component_material_page.dart';
import 'collapsible_panel.dart';
import 'settings_page_transition.dart';
import 'workspace_viewport.dart';
import 'settings_surface.dart';
import 'plugins/plugin_settings_page.dart';
import 'liquid_glass.dart';
import 'content/idea_markdown.dart';
import 'content/editor_attachment_rebase.dart';
export 'appearance.dart';
import 'color_compass.dart';
import 'desktop_frame.dart';
import 'media/texture_source.dart';
import 'media/texture_repository.dart';
import 'media/texture_backdrop.dart';
import 'media/texture_link_dialog.dart';
import 'ui/workbench_motion.dart';
import 'ui/workbench_strings.dart';
import 'ui/workbench_rail.dart';
import 'ui/command_bar.dart';
import 'ui/command_palette.dart';
import 'ui/inspector_drawer.dart';
import 'ui/workspace_header.dart';
import 'ui/idea_card.dart';
import 'schedule/schedule_store.dart';
import 'ui/schedule_calendar_panel.dart';
import 'widgets_suite/automation_engine.dart';
import 'widgets_suite/countdown_store.dart';
import 'widgets_suite/detached_window_bridge.dart';
import 'widgets_suite/footer_reminder_controller.dart';
import 'widgets_suite/timer_controller.dart';
import 'ui/timer_widget_card.dart';
import 'ui/countdown_widget_card.dart';
import 'ui/automation_widget_card.dart';
import 'ui/floating_widget_overlay.dart';
import 'ui/ui_plugin_studio_section.dart';
import 'ui_plugins/effect_plugin_controller.dart';
import 'ui_plugins/layout_plugin_controller.dart';
import 'ui_plugins/ui_effect_spec.dart';
import 'ui_plugins/ui_layout_spec.dart';
import 'ui_plugins/ui_plugin_controller.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'storage.dart';
import 'storage_migration.dart';
import 'window_effects.dart';

part 'pages/workspace_pages.dart';
part 'pages/component_menus.dart';
part 'pages/card_order.dart';
part 'pages/codex_cards.dart';

Future<void> main(List<String> arguments) async {
  if (await bootstrap.startRustWorkbench(arguments)) return;
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDesktopFrame();
  StudioStorage storage;
  String? warning;
  try {
    await migrateLegacyStorage();
    storage = LocalStorage(await SharedPreferences.getInstance());
  } catch (_) {
    storage = MemoryStorage();
    warning = '本地存储暂不可用，当前改动仅保留在本次会话。';
  }
  runApp(
    MorrowApp(
      storage: storage,
      nativeBackground: DesktopBackground(),
      initialWarning: warning,
    ),
  );
}

class MorrowApp extends StatefulWidget {
  const MorrowApp({
    super.key,
    this.storage,
    this.nativeBackground,
    this.initialWarning,
    this.workbench,
    this.initialLocale,
    this.onFirstFrame,
    this.libraryDirectory,
    this.themePlugins,
    this.tipPreferences,
    this.cardOrderPreferences,
    this.pluginManagementAvailable = true,
    this.androidWorkbenchPreview = false,
    this.androidCodexDirectory,
    this.cardAttachmentImport,
    this.onImportLegacyCards,
    this.schedulePreferences,
    this.timerController,
    this.countdownPreferences,
    this.automationPreferences,
    this.footerReminders,
    this.detachedWindowBridge,
    this.layoutPlugins,
    this.effectPlugins,
  });
  final FooterReminderController? footerReminders;
  final DetachedWindowBridge? detachedWindowBridge;
  final AutomationPreferences? automationPreferences;
  final CountdownPreferences? countdownPreferences;
  final TimerController? timerController;
  final SchedulePreferences? schedulePreferences;
  final CardOrderPreferences? cardOrderPreferences;
  final TipPreferences? tipPreferences;
  final ThemePluginController? themePlugins;
  final LayoutPluginController? layoutPlugins;
  final EffectPluginController? effectPlugins;
  final Locale? initialLocale;
  final String? libraryDirectory;
  final bool pluginManagementAvailable;
  final bool androidWorkbenchPreview;
  final String? androidCodexDirectory;
  final Future<IdeaAttachment> Function(XFile)? cardAttachmentImport;
  final Future<int> Function()? onImportLegacyCards;

  /// Signals the first laid-out workbench, after restoration and localization.
  final VoidCallback? onFirstFrame;
  final StudioStorage? storage;
  final DesktopBackground? nativeBackground;
  final String? initialWarning;
  final WorkbenchBackend? workbench;
  @override
  State<MorrowApp> createState() => _MorrowAppState();
}

class _MorrowAppState extends State<MorrowApp> {
  late final ThemePluginController themePlugins;
  late final LayoutPluginController layoutPlugins;
  late final EffectPluginController effectPlugins;
  late final TipPreferences tipPreferences;
  late final CardOrderPreferences cardOrderPreferences;
  late final SchedulePreferences schedulePreferences;
  late final TimerController timerController;
  late final CountdownPreferences countdownPreferences;
  late final AutomationPreferences automationPreferences;

  void _uiPluginChanged() {
    _applyImageCacheBudget();
    if (mounted) setState(() {});
  }

  void _applyImageCacheBudget() {
    final eco = effectPlugins.ecoEffective;
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSizeBytes = eco ? (16 << 20) : (32 << 20);
    cache.maximumSize = eco ? 24 : 48;
  }

  @override
  void dispose() {
    themePlugins.removeListener(_uiPluginChanged);
    layoutPlugins.removeListener(_uiPluginChanged);
    effectPlugins.removeListener(_uiPluginChanged);
    if (widget.themePlugins == null) themePlugins.dispose();
    if (widget.layoutPlugins == null) layoutPlugins.dispose();
    if (widget.effectPlugins == null) effectPlugins.dispose();
    if (widget.tipPreferences == null) tipPreferences.dispose();
    if (widget.cardOrderPreferences == null) cardOrderPreferences.dispose();
    if (widget.schedulePreferences == null) schedulePreferences.dispose();
    if (widget.timerController == null) timerController.dispose();
    if (widget.countdownPreferences == null) countdownPreferences.dispose();
    if (widget.automationPreferences == null) automationPreferences.dispose();
    super.dispose();
  }

  bool _reportedFirstFrame = false;
  String uiLocale = 'system';
  FontChoice uiFont = const FontChoice();
  String? _fontFamily;
  int _fontLoad = 0;
  AppLocalizations get l => uiLocale != 'system'
      ? L10n.forLocale(Locale(uiLocale))
      : messages.currentContext == null
      ? L10n.forLocale(L10n.fallbackLocale)
      : L10n.of(messages.currentContext!);
  StudioTheme theme = StudioTheme.white;
  GlassMode mode = GlassMode.frosted;
  BackgroundMode background = BackgroundMode.ambient;
  int solidTint = 0;
  double frostedOpacity = .76;
  double cornerRadius = 20, windowRadius = 20, grayscale = 0;
  double? themeLightness;
  Color? customColor;
  Color? themeColor;
  Color? committedThemeColor;
  TextureSource? texture;
  bool mediaPlaying = true;
  bool liquidCanvas = false;
  SurfaceSettings surfaces = const SurfaceSettings();
  SurfaceSettings committedSurfaces = const SurfaceSettings();
  late final StudioStorage storage;
  Map<String, dynamic>? restored;
  String? warning;
  final messages = GlobalKey<ScaffoldMessengerState>();
  final navigation = GlobalKey<NavigatorState>();
  bool _recoveryChecked = false;

  Future<void> reviewSaveRecovery() async {
    final recovery = storage;
    final context = navigation.currentContext;
    if (recovery is! SaveRecoveryStorage || context == null) return;
    final resolved = await showDialog<SaveRecoveryResult>(
      context: context,
      builder: (_) =>
          SaveRecoveryDialog(storage: recovery as SaveRecoveryStorage),
    );
    if (!mounted || resolved == null) return;
    if (resolved == SaveRecoveryResult.retry) {
      await saveContent(restored ?? {'ideas': [], 'completed': <String>[]});
      return;
    }
    messages.currentState?.showSnackBar(
      SnackBar(
        content: Text(l.mainSaveRecoveryDone),
        action: SnackBarAction(
          label: l.mainRetry,
          onPressed: () =>
              saveContent(restored ?? {'ideas': [], 'completed': <String>[]}),
        ),
      ),
    );
  }

  Future<void> checkSaveRecovery() async {
    if (_recoveryChecked || storage is! SaveRecoveryStorage) return;
    _recoveryChecked = true;
    try {
      final pending = await (storage as SaveRecoveryStorage)
          .inspectSaveRecovery();
      if (mounted && pending != null) {
        messages.currentState?.showSnackBar(
          SnackBar(
            content: Text(l.mainSaveRecoveryTitle),
            action: SnackBarAction(
              label: l.mainSaveRecoveryReview,
              onPressed: reviewSaveRecovery,
            ),
          ),
        );
      }
    } catch (_) {
      /* A failed background inspection never submits anything. */
    }
  }

  @override
  void initState() {
    super.initState();
    final cache = PaintingBinding.instance.imageCache;
    if (cache.maximumSizeBytes > (32 << 20)) {
      cache.maximumSizeBytes = 32 << 20;
    }
    if (cache.maximumSize > 48) {
      cache.maximumSize = 48;
    }
    storage = widget.storage ?? MemoryStorage();
    cardOrderPreferences =
        widget.cardOrderPreferences ??
        CardOrderPreferences(
          storage is MemoryStorage
              ? MemoryTipStore()
              : LocalCardOrderStore(widget.libraryDirectory),
        );
    if (widget.cardOrderPreferences == null) {
      unawaited(cardOrderPreferences.restore());
    }
    tipPreferences =
        widget.tipPreferences ??
        TipPreferences(
          storage is MemoryStorage
              ? MemoryTipStore()
              : LocalTipStore(libraryDirectory: widget.libraryDirectory),
        );
    if (widget.tipPreferences == null) unawaited(tipPreferences.restore());
    schedulePreferences =
        widget.schedulePreferences ??
        SchedulePreferences(
          storage is MemoryStorage
              ? MemoryScheduleStore()
              : LocalScheduleStore(libraryDirectory: widget.libraryDirectory),
        );
    if (widget.schedulePreferences == null) {
      unawaited(schedulePreferences.restore());
    }
    timerController =
        widget.timerController ??
        TimerController(
          storage is MemoryStorage
              ? MemoryTimerStore()
              : LocalTimerStore(libraryDirectory: widget.libraryDirectory),
        );
    if (widget.timerController == null) unawaited(timerController.restore());
    countdownPreferences =
        widget.countdownPreferences ??
        CountdownPreferences(
          storage is MemoryStorage
              ? MemoryCountdownStore()
              : LocalCountdownStore(libraryDirectory: widget.libraryDirectory),
        );
    if (widget.countdownPreferences == null) {
      unawaited(countdownPreferences.restore());
    }
    automationPreferences =
        widget.automationPreferences ??
        AutomationPreferences(
          storage is MemoryStorage
              ? MemoryAutomationStore()
              : LocalAutomationStore(libraryDirectory: widget.libraryDirectory),
        );
    if (widget.automationPreferences == null) {
      unawaited(automationPreferences.restore());
    }
    final ExternalPluginControl? externalControl =
        widget.workbench is ExternalPluginControl
        ? widget.workbench as ExternalPluginControl
        : null;
    themePlugins =
        widget.themePlugins ??
        ThemePluginController(
          backend: externalControl,
          store: storage is MemoryStorage
              ? MemoryThemePluginStore()
              : LocalThemePluginStore(),
        );
    layoutPlugins =
        widget.layoutPlugins ??
        LayoutPluginController(
          backend: externalControl,
          store: storage is MemoryStorage
              ? MemoryLayoutPluginStore()
              : LocalLayoutPluginStore(),
        );
    effectPlugins =
        widget.effectPlugins ??
        EffectPluginController(
          backend: externalControl,
          store: storage is MemoryStorage
              ? MemoryEffectPluginStore()
              : LocalEffectPluginStore(),
        );

    themePlugins.addListener(_uiPluginChanged);
    layoutPlugins.addListener(_uiPluginChanged);
    effectPlugins.addListener(_uiPluginChanged);
    _applyImageCacheBudget();

    unawaited(
      UiPluginController.restoreAll([
        if (widget.themePlugins == null) themePlugins,
        if (widget.layoutPlugins == null) layoutPlugins,
        if (widget.effectPlugins == null) effectPlugins,
      ]),
    );
    warning = widget.initialWarning;
    try {
      restored = storage.read();
      final data = restored;
      try {
        uiFont = FontChoice.fromJson(data?['uiFont']);
      } catch (_) {
        uiFont = const FontChoice();
      }
      if (!uiFont.imported) _fontFamily = uiFont.resolvedFamily;
      final storedLocale = data?['uiLocale'];
      uiLocale = storedLocale is String && L10n.isSupportedCode(storedLocale)
          ? storedLocale
          : 'system';
      if (L10n.isSupportedCode(widget.initialLocale?.languageCode)) {
        uiLocale = widget.initialLocale!.languageCode;
      }
      if (data != null) {
        theme = StudioTheme.values.byName(
          data['theme'] == 'mist' ? 'custom' : data['theme'] as String,
        );
        mode = GlassMode.values.byName(data['glass'] as String);
        background = BackgroundMode.values.byName(data['background'] as String);
        solidTint = (data['solidTint'] as int? ?? 0).clamp(0, 3);
        frostedOpacity = ((data['frostedOpacity'] as num?)?.toDouble() ?? .76)
            .clamp(.2, 1);
        customColor = data['customColor'] == null
            ? null
            : Color(data['customColor'] as int);
        final savedThemeColor = data['themeColor'];
        themeColor =
            savedThemeColor is int &&
                savedThemeColor >= 0 &&
                savedThemeColor <= 0xffffffff
            ? Color(savedThemeColor).withValues(alpha: 1)
            : null;
        committedThemeColor = themeColor;
        texture = data['texture'] == null
            ? null
            : TextureSource.fromJson(data['texture'] as Map<String, dynamic>);
        mediaPlaying = data['mediaPlaying'] as bool? ?? true;
        liquidCanvas = data['liquidCanvas'] as bool? ?? false;
        surfaces = SurfaceSettings.fromJson(data);
        committedSurfaces = surfaces;
        themeLightness = (data['themeLightness'] as num?)?.toDouble().clamp(
          0,
          1,
        );
        cornerRadius = ((data['cornerRadius'] as num?)?.toDouble() ?? 20).clamp(
          0,
          32,
        );
        if (data['rounded'] == false) cornerRadius = 0;
        windowRadius = ((data['windowRadius'] as num?)?.toDouble() ?? 20).clamp(
          0,
          32,
        );
        grayscale = ((data['grayscale'] as num?)?.toDouble() ?? 0).clamp(0, 1);
        for (final track in (data['music']?['tracks'] as List? ?? [])) {
          MusicTrack.fromJson(track as Map<String, dynamic>);
        }
        // Validate content before restoring any of it; retain unreadable data.
        for (final raw in data['ideas'] as List) {
          Idea.fromJson(raw as Map<String, dynamic>);
        }
      }
    } catch (_) {
      restored = null;
      warning = '存储内容无法读取，原数据仍保留。当前会话不会覆盖它。';
      storageReadFailed = true;
    }
    if (uiFont.imported) _restoreFont();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => applyWindowBackground(),
    );
  }

  Future<void> _restoreFont() async {
    final generation = ++_fontLoad;
    final font = uiFont;
    try {
      await FontRepository.load(
        font,
        libraryDirectory: widget.libraryDirectory,
      );
      if (mounted && generation == _fontLoad) {
        setState(() => _fontFamily = font.resolvedFamily);
      }
    } catch (_) {
      if (mounted && generation == _fontLoad) {
        setState(() => _fontFamily = null);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && generation == _fontLoad) {
            messages.currentState?.showSnackBar(
              SnackBar(content: Text(l.mainFontUnavailable)),
            );
          }
        });
      }
    }
  }

  Future<void> changeFont(FontChoice font) async {
    font.validate();
    final generation = ++_fontLoad;
    await FontRepository.load(font, libraryDirectory: widget.libraryDirectory);
    if (!mounted || generation != _fontLoad) return;
    setState(() {
      uiFont = font;
      _fontFamily = font.resolvedFamily;
    });
    await saveContent(restored ?? {'ideas': [], 'completed': <String>[]});
  }

  bool _initialWarningShown = false;
  void scheduleInitialWarning(BuildContext localizedContext) {
    if (_initialWarningShown || warning == null) return;
    _initialWarningShown = true;
    final translated = L10n.of(localizedContext);
    final text = switch (warning!) {
      '本地存储暂不可用，当前改动仅保留在本次会话。' => translated.mainStorageUnavailable,
      '存储内容无法读取，原数据仍保留。当前会话不会覆盖它。' => translated.mainStorageUnreadable,
      '工作台插件不可用，已有内容仍可查看和导出。' => translated.recoveryPluginUnavailable,
      final message =>
        '${translated.recoveryMaintenance}\n${translated.mainDiagnosticDetails}: $message',
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      messages.currentState?.showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 8)),
      );
    });
  }

  bool storageReadFailed = false;
  Future<void> saveContent(Map<String, dynamic> content) async {
    restored = content;
    if (storageReadFailed) return;
    try {
      await pendingUiWrites.track(
        storage.write({
          ...content,
          'version': 1,
          'uiLocale': uiLocale,
          'uiFont': uiFont.toJson(),
          'theme': theme.name,
          'glass': mode.name,
          'background': background.name,
          'solidTint': solidTint,
          'frostedOpacity': frostedOpacity,
          'customColor': customColor?.toARGB32(),
          'themeColor': committedThemeColor?.toARGB32(),
          'texture': texture?.toJson(),
          'mediaPlaying': mediaPlaying,
          'liquidCanvas': liquidCanvas,
          ...committedSurfaces.toJson(),
          'themeLightness': themeLightness,
          'windowRadius': windowRadius,
          'cornerRadius': cornerRadius,
          'grayscale': grayscale,
        }),
      );
    } catch (error) {
      if (mounted) {
        messages.currentState?.hideCurrentSnackBar();
        messages.currentState?.showSnackBar(
          SnackBar(
            content: Text(storageFailureNotice(l, error) ?? l.mainSaveFailed),
            action: SnackBarAction(
              label: storage is SaveRecoveryStorage
                  ? l.mainSaveRecoveryReview
                  : l.mainRetry,
              onPressed: storage is SaveRecoveryStorage
                  ? reviewSaveRecovery
                  : () => saveContent(restored ?? content),
            ),
          ),
        );
      }
    }
  }

  bool backgroundWarningShown = false;
  Future<void> applyWindowBackground() async {
    try {
      await widget.nativeBackground?.apply(
        frost: background == BackgroundMode.transparent
            ? surfaces.canvasBlur
            : 0,
      );
      backgroundWarningShown = false;
    } catch (error) {
      if (mounted && !backgroundWarningShown) {
        backgroundWarningShown = true;
        messages.currentState?.showSnackBar(
          SnackBar(
            content: Text(
              error is PlatformException && error.code == 'backdrop_unavailable'
                  ? l.mainFrostUnavailable
                  : l.mainTransparencyUnavailable,
            ),
          ),
        );
      }
    }
  }

  void appearanceChanged(
    VoidCallback update, {
    bool native = false,
    bool save = true,
  }) {
    setState(update);
    if (save) saveContent(restored ?? {'ideas': [], 'completed': <String>[]});
    if (native) applyWindowBackground();
  }

  Object? _cachedThemeKey;
  ThemeData? _cachedThemeData;

  ThemeData _themeFor(Palette palette) {
    final fontFamily = _fontFamily ?? 'Segoe UI';
    final key = (
      palette.dark,
      palette.accent.toARGB32(),
      palette.onAccent.toARGB32(),
      palette.surface.toARGB32(),
      palette.ink.toARGB32(),
      palette.muted.toARGB32(),
      palette.line.toARGB32(),
      palette.visualStyle,
      palette.surfaces.styleDepth,
      palette.cornerRadius,
      fontFamily,
      palette.uiTheme,
    );
    if (_cachedThemeData != null && _cachedThemeKey == key) {
      return _cachedThemeData!;
    }
    final built = applyVisualStyleControls(
      ThemeData(
        useMaterial3: true,
        brightness: palette.dark ? Brightness.dark : Brightness.light,
        fontFamily: fontFamily,
        fontFamilyFallback: const ['Microsoft YaHei', 'Arial'],
        scaffoldBackgroundColor: Colors.transparent,
        snackBarTheme: const SnackBarThemeData(
          showCloseIcon: true,
          behavior: SnackBarBehavior.floating,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: palette.borderRadius(12),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: palette.borderRadius(12),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: palette.borderRadius(10),
            ),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: palette.borderRadius(12),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: palette.surface.withValues(alpha: .13),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 15,
          ),
          labelStyle: TextStyle(color: palette.muted, fontSize: 12),
          enabledBorder: StyledInputBorder(
            borderRadius: palette.borderRadius(13),
            borderSide: BorderSide(color: palette.line),
          ),
          focusedBorder: StyledInputBorder(
            borderRadius: palette.borderRadius(13),
            borderSide: BorderSide(color: palette.accent),
          ),
          border: StyledInputBorder(borderRadius: palette.borderRadius(13)),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: palette.surface.withValues(alpha: .95),
          shape: RoundedRectangleBorder(
            borderRadius: palette.borderRadius(16),
          ),
          textStyle: TextStyle(color: palette.ink, fontSize: 12),
        ),
        colorScheme: ColorScheme.fromSeed(
          seedColor: palette.accent,
          primary: palette.accent,
          onPrimary: palette.onAccent,
          secondary: palette.accent,
          onSecondary: palette.onAccent,
          tertiary: palette.accent,
          onTertiary: palette.onAccent,
          surface: palette.surface,
          onSurface: palette.ink,
          brightness: palette.dark ? Brightness.dark : Brightness.light,
        ),
        textTheme: TextTheme(
          bodyMedium: TextStyle(color: palette.ink, fontSize: 13),
          bodySmall: TextStyle(color: palette.muted, fontSize: 12),
        ),
        tooltipTheme: const TooltipThemeData(
          waitDuration: Duration(milliseconds: 400),
        ),
      ),
      palette,
    );
    _cachedThemeKey = key;
    _cachedThemeData = built;
    return built;
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette(
      theme,
      mode,
      background,
      solidTint,
      frostedOpacity,
      customColor,
      texture,
      mediaPlaying,
      cornerRadius,
      grayscale,
      themeLightness,
      windowRadius,
      liquidCanvas,
      themeColor,
      surfaces,
      themePlugins.tokens(
        theme == StudioTheme.dark ||
            (theme == StudioTheme.custom && (themeLightness ?? .885) < .46),
      ),
      themePlugins.fullOverride,
      effectPlugins.effectiveEffect,
    );
    final labelOverrides = WorkbenchLabelsScope.maybeOf(context);
    final app = MaterialApp(
      navigatorKey: navigation,
      scrollBehavior: const StudioScrollBehavior(),
      onGenerateTitle: (context) => L10n.of(context).mainAppTitle,
      locale: uiLocale == 'system' ? null : Locale(uiLocale),
      supportedLocales: L10n.supportedLocales,
      localizationsDelegates: const [
        L10n.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messages,
      builder: (context, child) {
        scheduleInitialWarning(context);
        return FontScope(
          value: uiFont,
          onChanged: changeFont,
          child: WorkbenchLabelsScope(
            labels:
                labelOverrides ??
                WorkbenchLabels(localization: L10n.of(context)),
            child: _UiLocaleScope(
              value: uiLocale,
              onChanged: (value) {
                setState(() => uiLocale = value);
                saveContent(restored ?? {'ideas': [], 'completed': <String>[]});
              },
              child: AppearanceScope(
                palette: palette,
                child: AnnotatedRegion<SystemUiOverlayStyle>(
                  value:
                      (palette.dark
                              ? SystemUiOverlayStyle.light
                              : SystemUiOverlayStyle.dark)
                          .copyWith(
                            statusBarColor: Colors.transparent,
                            systemNavigationBarColor: Colors.transparent,
                            systemNavigationBarContrastEnforced: false,
                          ),
                  child: widget.nativeBackground != null && isWindowsDesktop
                      ? DesktopFrame(palette: palette, child: child!)
                      : child!,
                ),
              ),
            ),
          ),
        );
      },
      themeAnimationDuration: const Duration(milliseconds: 280),
      themeAnimationCurve: Curves.easeOutCubic,
      theme: _themeFor(palette),
      home: Studio(
        libraryDirectory: widget.libraryDirectory,
        pluginManagementAvailable: widget.pluginManagementAvailable,
        androidWorkbenchPreview: widget.androidWorkbenchPreview,
        androidCodexDirectory: widget.androidCodexDirectory,
        cardAttachmentImport: widget.cardAttachmentImport,
        onImportLegacyCards: widget.onImportLegacyCards,
        desktopCaption: widget.nativeBackground != null && isWindowsDesktop,
        footerReminders: widget.footerReminders,
        detachedWindowBridge: widget.detachedWindowBridge,
        palette: palette,
        onTheme: (value) =>
            appearanceChanged(() => theme = value, native: true),
        onLightness: (value) {
          if (theme != StudioTheme.custom) return;
          appearanceChanged(() => themeLightness = value, save: false);
        },
        onWindowRadius: (value) =>
            appearanceChanged(() => windowRadius = value, save: false),
        onRadius: (value) =>
            appearanceChanged(() => cornerRadius = value, save: false),
        onGrayscale: (value) {
          if (theme != StudioTheme.custom) return;
          appearanceChanged(() => grayscale = value, save: false);
        },
        onMode: (value) => appearanceChanged(() => mode = value),
        onSurfaces: (value) => appearanceChanged(
          () => surfaces = value,
          save: false,
          native: true,
        ),
        onLiquidCanvas: (value) =>
            appearanceChanged(() => liquidCanvas = value),
        onBackground: (value) =>
            appearanceChanged(() => background = value, native: true),
        onTint: (value) => appearanceChanged(() {
          solidTint = value;
          customColor = null;
        }),
        onOpacity: (value) => appearanceChanged(
          () => frostedOpacity = value.clamp(.2, 1),
          save: false,
        ),
        onAppearanceCommit: () {
          committedThemeColor = themeColor;
          committedSurfaces = surfaces;
          saveContent(restored ?? {'ideas': [], 'completed': <String>[]});
          applyWindowBackground();
        },
        onColor: (value) => appearanceChanged(() => customColor = value),
        onThemeColor: (value) =>
            appearanceChanged(() => themeColor = value, save: false),
        onTexture: (value) => appearanceChanged(() => texture = value),
        onPlaying: (value) => appearanceChanged(() => mediaPlaying = value),
        workbench: widget.workbench,
        restored: restored,
        onSave: saveContent,
        onWorkspaceCardsChanged: widget.androidWorkbenchPreview
            ? (cards) => restored = {...?restored, 'workspaceIdeas': cards}
            : null,
        onReady: (data) {
          restored = data;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) checkSaveRecovery();
          });
          if (!_reportedFirstFrame && widget.onFirstFrame != null) {
            _reportedFirstFrame = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) widget.onFirstFrame?.call();
            });
          }
        },
      ),
    );
    return AutomationScope(
      controller: automationPreferences,
      child: CountdownScope(
        controller: countdownPreferences,
        child: TimerScope(
          controller: timerController,
          child: SchedulePreferencesScope(
            controller: schedulePreferences,
            child: CardOrderScope(
              controller: cardOrderPreferences,
              child: TipPreferencesScope(
                controller: tipPreferences,
                child: LayoutPluginScope(
                  controller: layoutPlugins,
                  child: EffectPluginScope(
                    controller: effectPlugins,
                    child: ThemePluginScope(
                      controller: themePlugins,
                      child: app,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// UI preference only. Updating this scope never replaces the Navigator, Studio
/// identity or an editor/controller. Saved business data keeps its original language.
class _UiLocaleScope extends InheritedWidget {
  const _UiLocaleScope({
    required this.value,
    required this.onChanged,
    required super.child,
  });
  final String value;
  final ValueChanged<String> onChanged;
  static _UiLocaleScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_UiLocaleScope>();
  @override
  bool updateShouldNotify(_UiLocaleScope oldWidget) => value != oldWidget.value;
}

class Idea {
  Idea(
    this.title,
    this.description,
    this.category,
    this.icon,
    this.color, {
    this.favorite = false,
    this.time = '刚刚',
    this.todos = const [],
    String? id,
    Set<String>? completed,
    this.attachments = const [],
    String? stage,
    this.hypothesis = '',
    this.conclusion = '',
    this.contentRevision,
    this.contentOwner,
    this.versioned,
    this.contentDeleted = false,
    this.historicalReceipt = false,
  }) : id = id ?? nextId(),
       completed = completed ?? {},
       stage =
           stage ??
           (category == '进行中'
               ? '推进中'
               : category == '实验'
               ? '待验证'
               : '待整理');
  static int _sequence = 0;
  static String nextId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
  final String id;
  // Host-only snapshot metadata. These values are deliberately not persisted as local ideas.
  final Object? contentOwner;
  final VersionedIdeaView? versioned;
  final BigInt? contentRevision;
  final bool contentDeleted;
  final bool historicalReceipt;
  String title, description, category, stage, hypothesis, conclusion;
  final List<IdeaAttachment> attachments;
  final String time;
  final IconData icon;
  final Color color;
  final List<String> todos;
  bool favorite;
  final Set<String> completed;
  // V1 completion is a text membership relation, not a count of distinct labels.
  int get legacyCompletedCount => todos.where(completed.contains).length;
  bool get legacyAllComplete =>
      todos.isNotEmpty && todos.every(completed.contains);
  static const icons = [
    Icons.auto_awesome_outlined,
    Icons.spa_outlined,
    Icons.blur_on_rounded,
    Icons.widgets_outlined,
  ];
  Map<String, dynamic> toJson() {
    if (versioned != null) {
      throw StateError(
        'Versioned content cannot be serialized as a legacy idea',
      );
    }
    return {
      'id': id,
      'title': title,
      'description': description,
      'category': category,
      'time': time,
      'icon': icons.indexOf(icon),
      'color': color.toARGB32(),
      'favorite': favorite,
      'todos': todos,
      'completed': completed.toList(),
      'stage': stage,
      'hypothesis': hypothesis,
      'conclusion': conclusion,
      'attachments': attachments.map((a) => a.toJson()).toList(),
    };
  }

  factory Idea.fromJson(Map<String, dynamic> data) => Idea(
    data['title'] as String,
    data['description'] as String,
    data['category'] as String,
    icons[(data['icon'] as int).clamp(0, icons.length - 1)],
    Color(data['color'] as int),
    id: data['id'] as String,
    time: data['time'] as String,
    favorite: data['favorite'] as bool,
    todos: List<String>.from(data['todos'] as List),
    completed: Set<String>.from(data['completed'] as List),
    stage:
        data['stage'] as String? ??
        (data['category'] == '进行中'
            ? '推进中'
            : data['category'] == '实验'
            ? '待验证'
            : '待整理'),
    hypothesis: data['hypothesis'] as String? ?? '',
    conclusion: data['conclusion'] as String? ?? '',
    attachments: (data['attachments'] as List? ?? [])
        .map((a) => IdeaAttachment.fromJson(a as Map<String, dynamic>))
        .toList(),
  );
}

class _VersionedUiIntent {
  _VersionedUiIntent(this.source, this.command, this.position)
    : operation = 'workspace-${newQueryOperationId()}';
  final Idea source;
  final Object command;
  final int position;
  final String operation;
  final Stopwatch elapsed = Stopwatch()..start();
}

class Studio extends StatefulWidget {
  const Studio({
    super.key,
    required this.palette,
    required this.onTheme,
    required this.onMode,
    required this.onLiquidCanvas,
    required this.onWindowRadius,
    required this.onRadius,
    required this.onGrayscale,
    required this.onLightness,
    required this.onBackground,
    required this.onTint,
    required this.onOpacity,
    required this.onAppearanceCommit,
    required this.onColor,
    required this.onThemeColor,
    required this.onTexture,
    required this.onPlaying,
    required this.onSave,
    required this.onReady,
    this.onWorkspaceCardsChanged,
    this.restored,
    this.workbench,
    this.libraryDirectory,
    this.desktopCaption = false,
    this.onSurfaces,
    this.pluginManagementAvailable = true,
    this.androidWorkbenchPreview = false,
    this.androidCodexDirectory,
    this.cardAttachmentImport,
    this.onImportLegacyCards,
    this.footerReminders,
    this.detachedWindowBridge,
  });
  final FooterReminderController? footerReminders;
  final DetachedWindowBridge? detachedWindowBridge;
  final ValueChanged<SurfaceSettings>? onSurfaces;
  final WorkbenchBackend? workbench;
  final String? libraryDirectory;
  final bool desktopCaption;
  final bool pluginManagementAvailable;
  final bool androidWorkbenchPreview;
  final String? androidCodexDirectory;
  final Future<IdeaAttachment> Function(XFile)? cardAttachmentImport;
  final Future<int> Function()? onImportLegacyCards;
  final ValueChanged<List<Idea>>? onWorkspaceCardsChanged;
  final Palette palette;
  final ValueChanged<StudioTheme> onTheme;
  final ValueChanged<GlassMode> onMode;
  final ValueChanged<bool> onLiquidCanvas;
  final ValueChanged<double> onRadius, onWindowRadius, onGrayscale, onLightness;
  final ValueChanged<BackgroundMode> onBackground;
  final ValueChanged<int> onTint;
  final ValueChanged<double> onOpacity;
  final VoidCallback onAppearanceCommit;
  final ValueChanged<Color> onColor;
  final ValueChanged<Color?> onThemeColor;
  final ValueChanged<TextureSource?> onTexture;
  final ValueChanged<bool> onPlaying;
  final ValueChanged<Map<String, dynamic>> onSave, onReady;
  final Map<String, dynamic>? restored;
  @override
  State<Studio> createState() => _StudioState();
}

class _StudioState extends State<Studio> with WidgetsBindingObserver {
  final BackdropKey _workbenchBackdropKey = BackdropKey();
  EditorDraftHandoffCoordinator? _draftHandoffRecovery;
  EditorDraftHandoffCoordinator? _draftHandoffDialogOwner;
  DialogRoute<void>? _draftHandoffRoute;
  Route<dynamic>? _draftJournalRoute;

  AppLocalizations get l => L10n.of(context);
  WorkbenchPage section = WorkbenchPage.overview;
  WorkbenchLabels get workbenchLabels => WorkbenchLabelsScope.of(context);
  final Map<String, int> _sampleIndexes = {};
  String categoryLabel(String value) => switch (value) {
    '灵感' => l.mainCategoryIdea,
    '进行中' => l.mainCategoryProject,
    '实验' => l.mainCategoryExperiment,
    _ => value,
  };
  String stageLabel(String value) {
    for (final stage in WorkbenchStage.values) {
      if (WorkbenchV1.stage(stage) == value) {
        return workbenchLabels.filter(StageFilter(stage));
      }
    }
    return value;
  }

  String timeLabel(String value) => switch (value) {
    '刚刚' => l.mainJustNow,
    '10 分钟前' => l.mainTenMinutesAgo,
    '1 小时前' => l.mainOneHourAgo,
    '3 小时前' => l.mainThreeHoursAgo,
    '昨天' => l.mainYesterday,
    _ => value,
  };
  String displayTitle(Idea idea) {
    final index = _sampleIndexes[idea.id];
    const originals = ['给灵感一个容器', '一个安静的数字花园', '周末，做点无用的东西', '我的桌面小助手'];
    if (index == null || idea.title != originals[index]) return idea.title;
    return [
      l.mainSampleTitle0,
      l.mainSampleTitle1,
      l.mainSampleTitle2,
      l.mainSampleTitle3,
    ][index];
  }

  String displayDescription(Idea idea) {
    final index = _sampleIndexes[idea.id];
    const originals = [
      '把突然冒出的念头放在这里。\n不急着完成，先让它发生。',
      '用小小的网页，收藏喜欢的文字、\n音乐和生活里的细枝末节。',
      '试试生成艺术，让代码长出\n意料之外的形状。',
      '一个低调常驻的伙伴，帮我记住\n那些容易忘记的小事。',
    ];
    if (index == null || idea.description != originals[index]) {
      return idea.description;
    }
    return [
      l.mainSampleBody0,
      l.mainSampleBody1,
      l.mainSampleBody2,
      l.mainSampleBody3,
    ][index];
  }

  String displayTodo(Idea idea, String todo) {
    if (!_sampleIndexes.containsKey(idea.id)) return todo;
    return switch (todo) {
      '整理第一批收藏' => l.mainSampleTodo0,
      '设计花园入口' => l.mainSampleTodo1,
      '种下一条新想法' => l.mainSampleTodo2,
      '画一个小小的原型' => l.mainSampleTodo3,
      '定义提醒交互' => l.mainSampleTodo4,
      _ => todo,
    };
  }

  WorkbenchFilter filter = GeneralFilter.all;
  String query = '';
  DateTime _selectedScheduleDate = ScheduleEntry.dateOnly(DateTime.now());
  late final FooterReminderController _footerReminders;
  late final DetachedWindowBridge _detachedBridge;
  final List<FloatingWindowState> _floatingWindows = [];
  final Map<String, bool> _detachedWidgetPinned = {};
  final Map<String, DetachedIdeaDraft> _detachedEditors = {};
  final Map<String, bool> _detachedEditorPinned = {};
  final Set<String> _firedScheduleReminders = {};
  final Set<String> _firedCountdownReminders = {};
  Timer? _scheduleWatchTimer;
  TimerController? _boundTimer;
  SchedulePreferences? _boundSchedule;
  CountdownPreferences? _boundCountdown;
  AutomationPreferences? _boundAutomation;
  String? _lastDetachedThemeSig;
  bool _suiteHooksAttached = false;
  final search = TextEditingController();
  final quickNote = TextEditingController();
  final searchFocus = FocusNode();
  bool showAppearance = true;
  bool codexFace = false;
  int _codexFaceRevision = 0;
  bool _hasDesktopRail = false;
  CodexSessions? _codexSessions;
  CodexSessions get codexBook =>
      _codexSessions ??=
          CodexSessions(widget.androidCodexDirectory ?? widget.libraryDirectory);
  bool compactSettingsOpen = false;
  final settingsNavigator = GlobalKey<NavigatorState>();
  bool sidebarExpanded = true;
  bool showCustomTone = false;
  InspectorTab inspectorTab = InspectorTab.studio;
  bool focusMode = false;
  bool compactCards = false;
  late final MusicController music;
  bool backgroundSound = false;
  bool backgroundAudible = false;
  int soundRevision = 0;
  bool get soundRequested =>
      !p.overridesMaterials &&
      backgroundSound &&
      p.backdrop == BackgroundMode.texture &&
      p.texture?.kind == TextureKind.video &&
      p.mediaPlaying &&
      mediaError == null;
  Future<void> setBackgroundSound(bool value) async {
    final revision = ++soundRevision;
    if (value) await music.setBlocked(true);
    if (!mounted || revision != soundRevision) return;
    setState(() => backgroundSound = value);
    if (!value) await music.setBlocked(false);
  }

  Widget musicPanel() => CollapsiblePanel(
    expanded: !backgroundAudible,
    child: MusicPanel(
      key: const ValueKey('music-panel'),
      controller: music,
      writable: menuWritable,
      extraActions: () => componentActions('music'),
    ),
  );
  final completed = <String>{};
  WorkbenchSort sort = WorkbenchSort.recent;
  bool importing = false;
  String? mediaError;
  final ideas = <Idea>[
    Idea(
      '给灵感一个容器',
      '把突然冒出的念头放在这里。\n不急着完成，先让它发生。',
      '灵感',
      Icons.auto_awesome_outlined,
      const Color(0xFF9D87D4),
      favorite: true,
      time: '10 分钟前',
    ),
    Idea(
      '一个安静的数字花园',
      '用小小的网页，收藏喜欢的文字、\n音乐和生活里的细枝末节。',
      '进行中',
      Icons.spa_outlined,
      const Color(0xFF83A997),
      favorite: true,
      time: '1 小时前',
      todos: ['整理第一批收藏', '设计花园入口', '种下一条新想法'],
    ),
    Idea(
      '周末，做点无用的东西',
      '试试生成艺术，让代码长出\n意料之外的形状。',
      '实验',
      Icons.blur_on_rounded,
      const Color(0xFFB79277),
      time: '3 小时前',
    ),
    Idea(
      '我的桌面小助手',
      '一个低调常驻的伙伴，帮我记住\n那些容易忘记的小事。',
      '进行中',
      Icons.widgets_outlined,
      const Color(0xFF839AC0),
      time: '昨天',
      todos: ['画一个小小的原型', '定义提醒交互'],
    ),
  ];
  Palette get p => widget.palette;

  Widget mediaCanvas() {
    final source = p.backdrop == BackgroundMode.texture ? p.texture : null;
    return AnimatedSwitcher(
      duration: motionDuration(context, 280),
      // Remove outgoing media immediately so a fading video cannot keep its
      // audio playing over a newly selected source. The new canvas fades in.
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [?current]),
      child: source == null
          ? const SizedBox.expand(key: ValueKey('no-media'))
          : TextureBackdrop(
              key: ValueKey(
                '${source.local}/${source.location}/${source.kind}',
              ),
              source: source,
              playing: p.mediaPlaying,
              muted: !soundRequested,
              onAudible: (value) {
                if (!mounted || p.texture?.location != source.location) return;
                if (backgroundAudible != value) {
                  setState(() => backgroundAudible = value);
                }
                music.setBlocked(value);
              },
              onError: (error) {
                if (mounted &&
                    p.texture?.location == source.location &&
                    mediaError != error) {
                  setState(() {
                    mediaError = error;
                    if (error != null) backgroundAudible = false;
                  });
                  if (error != null) music.setBlocked(false);
                }
              },
            ),
    );
  }

  Future<void> chooseTexture({bool online = false}) async {
    if (importing) return;
    setState(() => importing = !online);
    try {
      final source = online
          ? await showStudioDialog<TextureSource>(
              context: context,
              builder: (_) => const TextureLinkDialog(),
            )
          : await TextureRepository.pick();
      if (source != null && mounted) {
        setState(() => mediaError = null);
        widget.onTexture(source);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException ? error.message : l.mainImportFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Future<void> chooseThemeColor() async {
    if (p.uiTheme != null) return;
    final previous = p.themeColor;
    final color = await showStudioDialog<Color>(
      context: context,
      completeAfterTransition: true,
      builder: (_) => ColorCompassDialog(
        initial: previous ?? p.accent,
        title: l.mainThemeCompass,
        canEdit: (palette) => palette.uiTheme == null,
        onChanged: widget.onThemeColor,
      ),
    );
    if (!mounted) return;
    final selected = p.uiTheme == null ? color : null;
    widget.onThemeColor(selected ?? previous);
    if (selected != null) widget.onAppearanceCommit();
  }

  Future<void> chooseColor() async {
    if (p.overridesMaterials) return;
    final color = await showStudioDialog<Color>(
      context: context,
      completeAfterTransition: true,
      builder: (_) => ColorCompassDialog(
        initial: p.solidColor,
        canEdit: (palette) => !palette.overridesMaterials,
      ),
    );
    if (color != null && mounted && !p.overridesMaterials) {
      widget.onColor(color);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _footerReminders = widget.footerReminders ?? FooterReminderController();
    _detachedBridge = widget.detachedWindowBridge ?? DetachedWindowBridge();
    _detachedBridge.onNativeAction = _handleDetachedAction;
    _detachedBridge.onEditorAction = _handleDetachedEditorAction;
    search.addListener(() {
      final composing = search.value.composing;
      final active = composing.isValid && !composing.isCollapsed;
      if (query != search.text || _searchComposing != active) {
        setState(() {
          query = search.text;
          _searchComposing = active;
          pluginProjection();
        });
      }
    });
    sidebarExpanded = widget.restored?['sidebarExpanded'] as bool? ?? true;
    showAppearance = widget.restored?['appearanceExpanded'] as bool? ?? true;
    unawaited(restoreCodexFace());
    compactCards = widget.restored?['compactCards'] as bool? ?? false;
    final savedTab = widget.restored?['inspectorTab'] as String?;
    inspectorTab = InspectorTab.values.firstWhere(
      (t) => t.name == savedTab,
      orElse: () => InspectorTab.studio,
    );
    final savedMusic = widget.restored?['music'] as Map<String, dynamic>?;
    music = MusicController(
      plugin: widget.workbench?.studio,
      tracks: (savedMusic?['tracks'] as List? ?? [])
          .map((raw) => MusicTrack.fromJson(raw as Map<String, dynamic>))
          .toList(),
      index: savedMusic?['index'] as int? ?? 0,
      showLyrics: savedMusic?['showLyrics'] as bool? ?? false,
      onlineLyrics: savedMusic?['onlineLyrics'] as bool? ?? true,
      onSave: persist,
    );
    if (widget.restored != null) {
      ideas
        ..clear()
        ..addAll(
          widget.restored!['workspaceIdeas'] is List
              ? (widget.restored!['workspaceIdeas'] as List).cast<Idea>()
              : (widget.restored!['ideas'] as List).map(
                  (raw) => Idea.fromJson(raw as Map<String, dynamic>),
                ),
        );
      completed.addAll(
        List<String>.from(widget.restored!['completed'] as List? ?? []),
      );
    }
    if (widget.workbench case WorkbenchContentRevisionSource source) {
      for (final idea in ideas) {
        if (source.knownContentRevision(idea.id) case final version?) {
          _knownContentRevisions[idea.id] = version;
        }
      }
    }
    if (widget.restored == null) {
      for (var i = 0; i < ideas.length; i++) {
        _sampleIndexes[ideas[i].id] = i;
      }
    }
    widget.onReady(snapshot());
  }

  void closeCompactSettings() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => compactSettingsOpen = false);
  }

  Widget compactSettings() => SettingsSurface(
    key: const ValueKey('compact-settings-page'),
    title: l.mainSettings,
    onBack: closeCompactSettings,
    backKey: const ValueKey('compact-settings-back'),
    backTooltip: l.mainBackToWorkbench,
    child: compactSettingsOpen && codexFace && canUseCodexCards
        ? codexPanel()
        : _buildInspector(compact: true),
  );

  Map<String, dynamic> snapshot() => {
    // Native content is only a transient presentation, never preference JSON.
    if (widget.workbench is WorkbenchMixedContent)
      'workspaceIdeas': List<Idea>.unmodifiable(ideas),
    'ideas': widget.workbench is WorkbenchMixedContent
        ? <Map<String, dynamic>>[]
        : ideas.map((idea) => idea.toJson()).toList(),
    'completed': completed.toList(),
    'music': music.toJson(),
    'sidebarExpanded': sidebarExpanded,
    'appearanceExpanded': showAppearance,
    'compactCards': compactCards,
    'inspectorTab': inspectorTab.name,
  };
  void persist() {
    _localViews.clear();
    widget.onSave(snapshot());
  }

  void _publishCardProjection() {
    final publish = widget.onWorkspaceCardsChanged;
    if (publish == null) {
      persist();
      return;
    }
    _localViews.clear();
    publish(List<Idea>.unmodifiable(ideas));
  }

  @override
  void didHaveMemoryPressure() {
    _localViews.clear();
    _frameCounts = null;
    _queries.releaseCompletedViews();
    clearPluginCatalogSnapshots();
    AmbientPainter.clearCache();
    LiquidGlassSurface.clearCaches();
    PaintingBinding.instance.imageCache.clear();
  }

  void refreshPage(VoidCallback update) => setState(update);

  @override
  void dispose() {
    _scheduleWatchTimer?.cancel();
    _scheduleWatchTimer = null;
    if (_boundTimer?.onStarted == _handleTimerStarted) {
      _boundTimer?.onStarted = null;
    }
    if (_boundTimer?.onCompleted == _handleTimerCompleted) {
      _boundTimer?.onCompleted = null;
    }
    _boundTimer?.removeListener(_syncDetachedWindows);
    _boundSchedule?.removeListener(_onScheduleOrCountdownChanged);
    _boundCountdown?.removeListener(_onScheduleOrCountdownChanged);
    _boundAutomation?.removeListener(_syncDetachedWindows);
    unawaited(_detachedBridge.closeAll());
    if (widget.detachedWindowBridge == null) _detachedBridge.dispose();
    if (widget.footerReminders == null) _footerReminders.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _queries.dispose();
    _codexSessions?.dispose();
    _dismissDraftHandoffRoute();
    _draftHandoffRecovery?.dispose();
    music.dispose();
    search.dispose();
    quickNote.dispose();
    searchFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.androidWorkbenchPreview && state == AppLifecycleState.hidden) {
      final runtime = _draftRuntimeFor(widget.workbench);
      if (runtime != null) {
        unawaited(runtime.editorDraftWorkspace.checkpointBeforeSuspend());
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final timer = TimerScope.of(context);
    final schedule = SchedulePreferencesScope.of(context);
    final countdown = CountdownScope.of(context);
    final automation = AutomationScope.of(context);
    if (!identical(_boundTimer, timer)) {
      _boundTimer?.removeListener(_syncDetachedWindows);
      if (_boundTimer?.onStarted == _handleTimerStarted) {
        _boundTimer?.onStarted = null;
      }
      if (_boundTimer?.onCompleted == _handleTimerCompleted) {
        _boundTimer?.onCompleted = null;
      }
      _boundTimer = timer;
      _boundTimer?.onStarted = _handleTimerStarted;
      _boundTimer?.onCompleted = _handleTimerCompleted;
      _boundTimer?.addListener(_syncDetachedWindows);
    }
    if (!identical(_boundSchedule, schedule)) {
      _boundSchedule?.removeListener(_onScheduleOrCountdownChanged);
      _boundSchedule = schedule;
      _boundSchedule?.addListener(_onScheduleOrCountdownChanged);
    }
    if (!identical(_boundCountdown, countdown)) {
      _boundCountdown?.removeListener(_onScheduleOrCountdownChanged);
      _boundCountdown = countdown;
      _boundCountdown?.addListener(_onScheduleOrCountdownChanged);
    }
    if (!identical(_boundAutomation, automation)) {
      _boundAutomation?.removeListener(_syncDetachedWindows);
      _boundAutomation = automation;
      _boundAutomation?.addListener(_syncDetachedWindows);
    }
    if (!_suiteHooksAttached) {
      _suiteHooksAttached = true;
      _scheduleWatchTimer?.cancel();
      _scheduleWatchTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _checkDueSchedulesAndCountdowns(),
      );
    }
    final themeSig = _detachedTheme().signature;
    if (_lastDetachedThemeSig != themeSig) {
      _lastDetachedThemeSig = themeSig;
      if (_detachedWidgetPinned.isNotEmpty || _detachedEditors.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _syncDetachedWindows();
          _syncDetachedEditorsTheme();
        });
      }
    }
  }

  AutomationRuntime _automationRuntime() => AutomationRuntime(
    onPlayMusic: () {
      if (!music.playing && music.current != null && !music.blocked) {
        unawaited(music.toggle());
      }
    },
    onPauseMusic: () {
      if (music.playing) {
        unawaited(music.pause());
      }
    },
    onFooterReminder: (alert) => _footerReminders.post(alert),
    onEnterFocusMode: () {
      if (!focusMode && mounted) {
        setState(() {
          focusMode = true;
          compactSettingsOpen = false;
        });
      }
    },
    onExitFocusMode: () {
      if (focusMode && mounted) {
        setState(() => focusMode = false);
      }
    },
    onStartTimer: () => _boundTimer?.start(),
  );

  void _handleTimerStarted() {
    final auto = AutomationScope.of(context);
    if (auto == null || !mounted) return;
    auto.trigger(
      AutomationTrigger.timerStarted,
      runtime: _automationRuntime(),
      subject: _boundTimer?.linkedLabel,
      linkedCardId: _boundTimer?.linkedCardId,
    );
  }

  void _handleTimerCompleted() {
    final auto = AutomationScope.of(context);
    if (auto == null || !mounted) return;
    auto.trigger(
      AutomationTrigger.timerCompleted,
      runtime: _automationRuntime(),
      subject: _boundTimer?.linkedLabel,
      linkedCardId: _boundTimer?.linkedCardId,
    );
  }

  void _onScheduleOrCountdownChanged() {
    _checkDueSchedulesAndCountdowns();
    _syncDetachedWindows();
  }

  void _checkDueSchedulesAndCountdowns() {
    if (!mounted) return;
    final auto = AutomationScope.of(context);
    final schedule = _boundSchedule;
    final countdown = _boundCountdown;
    if (auto == null) return;
    final now = DateTime.now();
    if (schedule != null) {
      for (final entry in schedule.entriesForDate(now)) {
        if (entry.completed || entry.isAllDay) continue;
        final parts = entry.timeText.split(':');
        if (parts.length != 2) continue;
        final hh = int.tryParse(parts[0]);
        final mm = int.tryParse(parts[1]);
        if (hh == null || mm == null) continue;
        final due = DateTime(now.year, now.month, now.day, hh, mm);
        final diff = now.difference(due).inMinutes;
        final fireKey = '${entry.id}@${entry.dateKey}';
        if (diff >= 0 && diff <= 60 && _firedScheduleReminders.add(fireKey)) {
          auto.trigger(
            AutomationTrigger.scheduleDue,
            runtime: _automationRuntime(),
            subject: '${entry.timeText} ${entry.title}',
            scheduleDate: entry.date,
            linkedCardId: entry.linkedCardId,
            now: now,
          );
        }
      }
    }
    if (countdown != null) {
      for (final item in countdown.todayItems(now)) {
        final fireKey = '${item.id}@${item.targetDateKey}';
        if (_firedCountdownReminders.add(fireKey)) {
          auto.trigger(
            AutomationTrigger.countdownToday,
            runtime: _automationRuntime(),
            subject: item.title,
            linkedCardId: item.linkedCardId,
            now: now,
          );
        }
      }
    }
  }

  @override
  void didUpdateWidget(Studio oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.workbench, oldWidget.workbench) ||
        widget.libraryDirectory != oldWidget.libraryDirectory ||
        widget.androidCodexDirectory != oldWidget.androidCodexDirectory) {
      _codexSessions?.dispose();
      _codexSessions = null;
      codexFace = false;
      unawaited(restoreCodexFace());
      _dismissDraftHandoffRoute();
      _draftHandoffRecovery?.dispose();
      _draftHandoffRecovery = null;
      _draftHandoffDialogOwner = null;
      _localViews.clear();
      _frameIdeas = null;
      _knownContentRevisions.clear();
      _pluginBusyOwner = null;
      _pendingVersioned.clear();
      _contentGeneration++;
      // A reused Studio State must never project workspace A cards through B's
      // query IDs, or persist those cards as B's preferences while B loads.
      ideas.clear();
      if (widget.workbench case WorkbenchEditorSupport _) {
        final backend = widget.workbench;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && identical(widget.workbench, backend)) {
            unawaited(_refreshAfterEditorClose(backend));
          }
        });
      } else if (!identical(widget.restored, oldWidget.restored)) {
        if (widget.restored?['ideas'] case final List restoredIdeas) {
          ideas.addAll(
            restoredIdeas.map(
              (raw) => Idea.fromJson(raw as Map<String, dynamic>),
            ),
          );
        }
      }
    }
    if (!soundRequested) {
      backgroundAudible = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) music.setBlocked(false);
      });
    }
  }

  WorkbenchBackend? _pluginBusyOwner;
  final _pendingVersioned = <String, _VersionedUiIntent>{};
  final _knownContentRevisions = <String, BigInt>{};
  int _contentGeneration = 0;

  bool _acceptContentResult(
    Idea result, {
    required bool remove,
    int? position,
  }) {
    final version = result.contentRevision;
    final known = _knownContentRevisions[result.id];
    if (version != null && known != null && version < known) return false;
    if (version != null) {
      if (widget.workbench case WorkbenchContentRevisionSource source) {
        final latest = source.knownContentRevision(result.id);
        if (latest != null && version < latest) return false;
      }
    }
    if (version != null) _knownContentRevisions[result.id] = version;
    setState(() {
      final index = ideas.indexWhere((item) => item.id == result.id);
      if (remove) {
        if (index >= 0) ideas.removeAt(index);
      } else if (index >= 0) {
        ideas[index] = result;
      } else {
        ideas.insert((position ?? 0).clamp(0, ideas.length), result);
      }
      _contentGeneration++;
    });
    _publishCardProjection();
    return true;
  }

  late final _queries = QueryCoordinator(
    onChanged: () {
      if (mounted) setState(() {});
    },
  );
  bool _searchComposing = false;
  Future<Idea> versionedChange(
    Idea idea,
    Object command, {
    int? position,
  }) async {
    final backend = widget.workbench;
    if (idea.contentOwner != null && !identical(idea.contentOwner, backend)) {
      throw const VersionedMutationNotSubmitted();
    }
    if (backend is! WorkbenchMixedContent ||
        !backend!.writable ||
        idea.versioned == null ||
        _pluginBusyOwner != null) {
      throw StateError('Versioned mutation is unavailable');
    }
    final mixed = backend as WorkbenchMixedContent;
    final pending = _pendingVersioned[idea.id];
    if (pending == null) {
      // Only this pre-send branch can safely release an invalid draft.
      if (backend case WorkbenchContentRevisionSource revisions) {
        final known = revisions.knownContentRevision(idea.id);
        if (known != null && known > idea.versioned!.revision) {
          await _refreshAfterEditorClose(backend);
          throw const VersionedMutationNotSubmitted();
        }
      }
      if (command is TaskEditCommand) {
        validateVersionedTaskDraft(idea.versioned!.source, command);
      }
    }
    if (pending != null && !identical(pending.command, command)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.mainSaveUnknown),
          action: SnackBarAction(
            label: l.mainRetry,
            onPressed: () {
              if (mounted && identical(widget.workbench, backend)) {
                unawaited(
                  versionedChange(
                    pending.source,
                    pending.command,
                    position: position,
                  ).catchError((Object _) => pending.source),
                );
              }
            },
          ),
        ),
      );
      throw StateError('Resolve the original versioned operation first');
    }
    final intent =
        pending ??
        _VersionedUiIntent(
          idea,
          command,
          position ?? ideas.indexWhere((item) => item.id == idea.id),
        );
    _pendingVersioned[idea.id] = intent;
    _pluginBusyOwner = backend;
    try {
      final current = await pendingUiWrites.track(switch (intent.command) {
        final TaskEditCommand task => mixed.applyWorkspaceTask(
          intent.operation,
          intent.source,
          task,
        ),
        final CardEditCommand card => mixed.applyWorkspaceCard(
          intent.operation,
          intent.source,
          card,
        ),
        _ => throw StateError('Unsupported versioned UI operation'),
      });
      if (!mounted || !identical(widget.workbench, backend)) return current;
      _pendingVersioned.remove(idea.id);
      if (!_acceptContentResult(
        current,
        remove: current.contentDeleted,
        position: position,
      )) {
        unawaited(_refreshAfterEditorClose(backend));
        throw const WorkbenchCommittedRefreshFailure('Newer view required');
      }
      if (intent.command case CardEditCommand(kind: CardEditKind.delete)) {
        if (current.contentDeleted) {
          _showVersionedDeleteUndo(
            current,
            backend,
            intent.position,
            intent.elapsed,
          );
        }
      }
      return current;
    } catch (error) {
      final noCommit =
          error is VersionedMutationNoCommit &&
          error.id == intent.source.id &&
          error.operation == intent.operation &&
          error.sourceRevision == intent.source.versioned?.revision;
      if (error is VersionedMutationNoCommit && !noCommit) {
        throw StateError('Uncorrelated versioned no-commit result');
      }
      final locallyUnsent =
          error is VersionedMutationNotSubmitted && pending == null;
      if (mounted &&
          identical(widget.workbench, backend) &&
          (noCommit || locallyUnsent)) {
        _pendingVersioned.remove(idea.id);
        if (noCommit) await _refreshAfterEditorClose(backend);
      }
      if (mounted &&
          identical(widget.workbench, backend) &&
          (!(noCommit || locallyUnsent) || intent.command is CardEditCommand)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              noCommit || locallyUnsent
                  ? l.mainSaveNotSubmitted
                  : error is WorkbenchCommittedRefreshFailure
                  ? l.mainContentCommittedRefreshFailed
                  : l.mainSaveUnknown,
            ),
            action: noCommit || locallyUnsent
                ? null
                : SnackBarAction(
                    label: l.mainRetry,
                    onPressed: () {
                      if (!mounted || !identical(widget.workbench, backend)) {
                        return;
                      }
                      if (_pendingVersioned[idea.id] == intent) {
                        unawaited(
                          versionedChange(
                            intent.source,
                            intent.command,
                            position: position,
                          ).catchError((Object _) => intent.source),
                        );
                      } else {
                        unawaited(_refreshAfterEditorClose(backend));
                      }
                    },
                  ),
          ),
        );
      }
      rethrow;
    } finally {
      if (identical(_pluginBusyOwner, backend)) _pluginBusyOwner = null;
    }
  }

  void _showVersionedDeleteUndo(
    Idea deleted,
    WorkbenchBackend backend,
    int position,
    Stopwatch elapsed,
  ) {
    // Host uses its own monotonic clock. Starting before dispatch gives a
    // conservative remaining window without comparing unrelated clock epochs.
    final remaining = 8000 - elapsed.elapsedMilliseconds;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l.mainDeleted(displayTitle(deleted))),
        duration: Duration(milliseconds: remaining > 0 ? remaining : 3000),
        action: remaining <= 0
            ? null
            : SnackBarAction(
                label: l.mainUndo,
                onPressed: () {
                  if (!mounted ||
                      !identical(widget.workbench, backend) ||
                      elapsed.elapsedMilliseconds >= 8000 ||
                      ideas.any((item) => item.id == deleted.id)) {
                    return;
                  }
                  unawaited(
                    pluginChange(
                      PluginAction.restore,
                      deleted,
                      position: position,
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<Idea?> pluginChange(
    PluginAction action,
    Idea idea, {
    String text = '',
    bool flag = false,
    int? position,
  }) async {
    final backend = widget.workbench;
    if (backend == null ||
        _pluginBusyOwner != null ||
        (idea.contentOwner != null && !identical(idea.contentOwner, backend))) {
      return null;
    }
    if (idea.versioned != null) {
      final Object command = switch (action) {
        PluginAction.favorite => CardEditCommand.setFavorite(flag),
        PluginAction.stage => TaskEditCommand.setStage(text),
        PluginAction.toProject => const CardEditCommand.setCategory(
          '进行中',
          '计划中',
        ),
        PluginAction.delete => const CardEditCommand.delete(),
        PluginAction.restore => const CardEditCommand.restore(),
        _ => throw StateError('Use the typed editor or TaskId action'),
      };
      try {
        return await versionedChange(idea, command, position: position);
      } catch (_) {
        return null;
      }
    }
    _pluginBusyOwner = backend;
    try {
      final result = await pendingUiWrites.track(
        backend.apply(action, idea, text: text, flag: flag),
      );
      if (!mounted || !identical(widget.workbench, backend)) return null;
      final remove = result.contentRevision == null
          ? action == PluginAction.delete
          : result.contentDeleted;
      if (_acceptContentResult(result, remove: remove, position: position)) {
        if (widget.cardAttachmentImport != null) {
          for (final attachment in idea.attachments.where((item) => item.pluginId == null)) {
            unawaited(TextureRepository.remove(attachment.source).catchError((_) {}));
          }
        }
        return result;
      }
      if (backend is WorkbenchEditorSupport) {
        unawaited(_refreshAfterEditorClose(backend));
      }
      return null;
    } catch (error) {
      if (mounted && identical(widget.workbench, backend)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is WorkbenchCommittedRefreshFailure
                  ? l.mainContentCommittedRefreshFailed
                  : storageFailureNotice(l, error) ?? l.mainChangeFailed,
            ),
            duration: const Duration(seconds: 30),
            action:
                error is WorkbenchCommittedRefreshFailure ||
                    backend is WorkbenchMutationFailureNeedsRefresh
                ? SnackBarAction(
                    label: l.mainRetry,
                    onPressed: () => _refreshAfterEditorClose(backend),
                  )
                : SnackBarAction(
                    label: l.mainRetry,
                    onPressed: () => pluginChange(
                      action,
                      idea,
                      text: text,
                      flag: flag,
                      position: position,
                    ),
                  ),
          ),
        );
      }
      return null;
    } finally {
      if (identical(_pluginBusyOwner, backend)) _pluginBusyOwner = null;
    }
  }

  bool get _usesHostQueries =>
      !widget.androidWorkbenchPreview && (widget.workbench?.writable ?? false);

  void pluginProjection() {
    if (widget.androidWorkbenchPreview) return;
    _queries.select(widget.workbench, (
      contentGeneration: _contentGeneration,
      section: section,
      filter: filter,
      text: query,
      sort: sort,
    ), deferred: _searchComposing);
  }

  final _localViews =
      <
        ({
          WorkbenchPage page,
          WorkbenchFilter filter,
          String text,
          WorkbenchSort sort,
        }),
        List<Idea>
      >{};
  List<Idea>? _frameIdeas;
  List<Idea> get visibleIdeas =>
      _frameIdeas ??= applyCardOrder(_calculateVisibleIdeas());

  List<Idea> _calculateVisibleIdeas() {
    pluginProjection();
    if (_usesHostQueries) {
      if (_queries.ids.isEmpty) return <Idea>[];
      final byId = {for (final idea in ideas) idea.id: idea};
      return [
        for (final id in _queries.ids)
          if (byId[id] != null) byId[id]!,
      ];
    }

    final conditions = (page: section, filter: filter, text: query, sort: sort);
    final cached = _localViews.remove(conditions);
    if (cached != null) {
      _localViews[conditions] = cached;
      return cached;
    }
    final needle = query.toLowerCase();
    final result = ideas.where((idea) {
      final sectionMatches = switch (section) {
        WorkbenchPage.inbox => idea.category == '灵感',
        WorkbenchPage.projects => idea.category == '进行中',
        WorkbenchPage.laboratory => idea.category == '实验',
        WorkbenchPage.favorites => idea.favorite,
        _ => true,
      };
      return sectionMatches &&
          matchesPageFilter(idea) &&
          (needle.isEmpty ||
              '${idea.title} ${idea.description} ${idea.hypothesis} ${idea.conclusion} ${idea.attachments.map((a) => a.source.name).join(' ')}'
                  .toLowerCase()
                  .contains(needle));
    }).toList();
    if (sort == WorkbenchSort.title) {
      result.sort((a, b) => a.title.compareTo(b.title));
    }
    if (sort == WorkbenchSort.favoritesFirst) {
      result.sort((a, b) => (b.favorite ? 1 : 0).compareTo(a.favorite ? 1 : 0));
    }
    const maxCachedCards = 20000;
    if (result.length > maxCachedCards) {
      // This newest view would evict every older view and then itself.
      _localViews.clear();
      return result;
    }
    _localViews[conditions] = List.unmodifiable(result);
    while (_localViews.length > 8 ||
        _localViews.values.fold<int>(0, (n, v) => n + v.length) >
            maxCachedCards) {
      _localViews.remove(_localViews.keys.first);
    }
    return result;
  }

  ({
    int inbox,
    int activeProjects,
    int totalProjects,
    int experiments,
    int favorites,
  })?
  _frameCounts;

  ({
    int inbox,
    int activeProjects,
    int totalProjects,
    int experiments,
    int favorites,
  })
  _computeFrameCounts() {
    final cached = _frameCounts;
    if (cached != null) return cached;
    var inbox = 0;
    var activeProjects = 0;
    var totalProjects = 0;
    var experiments = 0;
    var favorites = 0;
    for (final idea in ideas) {
      switch (idea.category) {
        case '灵感':
          inbox++;
        case '进行中':
          totalProjects++;
          if (projectStage(idea) != '已完成') activeProjects++;
        case '实验':
          experiments++;
      }
      if (idea.favorite) favorites++;
    }
    return _frameCounts = (
      inbox: inbox,
      activeProjects: activeProjects,
      totalProjects: totalProjects,
      experiments: experiments,
      favorites: favorites,
    );
  }

  int get _inboxCount => _computeFrameCounts().inbox;
  int get _activeProjectsCount => _computeFrameCounts().activeProjects;
  int get _experimentsCount => _computeFrameCounts().experiments;
  int get _favoritesCount => _computeFrameCounts().favorites;
  Map<WorkbenchPage, int> get _pageCounts {
    final counts = _computeFrameCounts();
    return {
      WorkbenchPage.overview: ideas.length,
      WorkbenchPage.inbox: counts.inbox,
      WorkbenchPage.projects: counts.totalProjects,
      WorkbenchPage.laboratory: counts.experiments,
      WorkbenchPage.favorites: counts.favorites,
    };
  }

  void _toggleEcoMode() {
    final effects = EffectPluginScope.of(context);
    if (effects != null) unawaited(effects.setEcoMode(!effects.ecoOverride));
  }

  Future<void> _cycleLayoutPreset() async {
    final layouts = LayoutPluginScope.of(context);
    if (layouts == null || layouts.busy) return;
    final presets = UiLayoutSpec.builtinPresets;
    final idx = presets.indexWhere((e) => e.id == layouts.preset.id);
    await layouts.selectPreset(presets[(idx + 1) % presets.length].id);
  }

  Future<void> _cycleEffectPreset() async {
    final effects = EffectPluginScope.of(context);
    if (effects == null || effects.busy) return;
    final presets = UiEffectSpec.builtinPresets;
    final idx = presets.indexWhere((e) => e.id == effects.preset.id);
    await effects.selectPreset(presets[(idx + 1) % presets.length].id);
  }
  int get _remainingDailyCount =>
      dailyTipItems.where((item) => !completed.contains(item.id)).length;
  bool get _hasPluginSettings =>
      widget.pluginManagementAvailable &&
      (widget.workbench is WorkbenchPluginControl ||
          widget.workbench is ExternalPluginControl ||
          widget.workbench is WorkbenchProtectionBackup);

  void _toggleFocusMode() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => focusMode = !focusMode);
  }

  void _toggleCompactCards() {
    setState(() => compactCards = !compactCards);
    persist();
  }

  void _openCommandPalette() {
    final s = WorkbenchStrings.of(context);
    final desktop = MediaQuery.sizeOf(context).width >= 1050;
    showCommandPalette(
      context: context,
      palette: p,
      pageCounts: _pageCounts,
      onSelectPage: selectSection,
      onApplyWorkspaceFilter: (text) {
        search.text = text;
        search.selection = TextSelection.collapsed(offset: text.length);
        setState(() {
          query = text;
          pluginProjection();
        });
      },
      cards: [
        for (final idea in ideas)
          CommandPaletteCardItem(
            id: idea.id,
            title: displayTitle(idea),
            subtitle: displayDescription(idea),
            category: categoryLabel(idea.category),
            icon: idea.icon,
            color: idea.color,
            onOpen: () => openIdea(idea),
          ),
      ],
      actions: [
        CommandPaletteActionItem(
          id: 'new-idea',
          label: s.actionNewIdea,
          shortcut: 'Ctrl+N',
          icon: Icons.add_rounded,
          onRun: createIdea,
        ),
        CommandPaletteActionItem(
          id: 'new-schedule',
          label: s.scheduleAdd,
          icon: Icons.event_note_rounded,
          onRun: () => _createOrEditSchedule(date: _selectedScheduleDate),
        ),
        CommandPaletteActionItem(
          id: 'float-timer',
          label: '${s.timerTitle} (${s.widgetFloatTooltip})',
          icon: Icons.timer_outlined,
          onRun: () => _openFloatingWidget('timer'),
        ),
        CommandPaletteActionItem(
          id: 'new-countdown',
          label: s.countdownAdd,
          icon: Icons.hourglass_bottom_rounded,
          onRun: () => _createOrEditCountdown(),
        ),
        CommandPaletteActionItem(
          id: 'new-automation',
          label: s.automationAdd,
          icon: Icons.bolt_rounded,
          onRun: _createAutomationRule,
        ),
        CommandPaletteActionItem(
          id: 'focus-mode',
          label: focusMode ? s.actionFocusOff : s.actionFocusOn,
          shortcut: 'Ctrl+Shift+F',
          icon: focusMode
              ? Icons.fullscreen_exit_rounded
              : Icons.fullscreen_rounded,
          onRun: _toggleFocusMode,
        ),
        CommandPaletteActionItem(
          id: 'toggle-sidebar',
          label: sidebarExpanded
              ? s.actionCollapseSidebar
              : s.actionExpandSidebar,
          icon: Icons.view_sidebar_outlined,
          onRun: () {
            setState(() => sidebarExpanded = !sidebarExpanded);
            persist();
          },
        ),
        CommandPaletteActionItem(
          id: 'toggle-inspector',
          label: desktop && showAppearance
              ? s.actionHideInspector
              : s.actionShowInspector,
          icon: Icons.tune_rounded,
          onRun: () {
            if (desktop) {
              setState(() => showAppearance = !showAppearance);
              persist();
            } else {
              FocusManager.instance.primaryFocus?.unfocus();
              setState(() => compactSettingsOpen = true);
            }
          },
        ),
        CommandPaletteActionItem(
          id: 'toggle-density',
          label: compactCards ? s.actionSwitchGrid : s.actionSwitchList,
          icon: compactCards
              ? Icons.grid_view_rounded
              : Icons.view_agenda_outlined,
          onRun: _toggleCompactCards,
        ),
        CommandPaletteActionItem(
          id: 'toggle-theme',
          label: p.dark ? s.actionLightTheme : s.actionDarkTheme,
          icon: p.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          onRun: () =>
              widget.onTheme(p.dark ? StudioTheme.white : StudioTheme.dark),
        ),
        if (!p.overridesMaterials)
          CommandPaletteActionItem(
            id: 'cycle-glass',
            label: s.actionCycleGlass,
            icon: Icons.blur_on_rounded,
            onRun: () {
              const modes = GlassMode.values;
              widget.onMode(modes[(modes.indexOf(p.mode) + 1) % modes.length]);
            },
          ),
        if (!p.overridesMaterials)
          CommandPaletteActionItem(
            id: 'component-materials',
            label: s.actionComponentStyle,
            icon: Icons.palette_outlined,
            onRun: () => settingsNavigator.currentState!.push(
              CanvasSettingsRoute<void>(
                builder: (_) => ComponentMaterialListPage(
                  palette: p,
                  entries: componentEntries,
                  onChanged: (value) {
                    if (!mounted) return;
                    updateSurfaces(value);
                    widget.onAppearanceCommit();
                  },
                ),
              ),
            ),
          ),
        CommandPaletteActionItem(
          id: 'toggle-eco',
          label: s.actionToggleEco,
          shortcut: 'Ctrl+Shift+E',
          icon: Icons.eco_outlined,
          onRun: _toggleEcoMode,
        ),
        CommandPaletteActionItem(
          id: 'cycle-layout',
          label: s.actionCycleLayout,
          icon: Icons.view_quilt_outlined,
          onRun: () => unawaited(_cycleLayoutPreset()),
        ),
        CommandPaletteActionItem(
          id: 'cycle-effect',
          label: s.actionCycleEffect,
          icon: Icons.auto_awesome_outlined,
          onRun: () => unawaited(_cycleEffectPreset()),
        ),
        if (_hasPluginSettings)
          CommandPaletteActionItem(
            id: 'plugin-settings',
            label: s.actionPluginSettings,
            icon: Icons.extension_outlined,
            onRun: openPluginSettings,
          ),
      ],
    );
  }

  Widget _buildInspector({required bool compact}) {
    final layout =
        LayoutPluginScope.of(context)?.effectiveLayout ??
        UiLayoutSpec.defaultPreset;
    return WorkbenchInspector(
      palette: p,
      tab: inspectorTab,
      onTabChanged: (tab) {
        setState(() => inspectorTab = tab);
        persist();
      },
      music: music,
      backgroundAudible: backgroundAudible,
      remainingDailyTasks: _remainingDailyCount,
      inboxCount: _inboxCount,
      activeProjectsCount: _activeProjectsCount,
      experimentsCount: _experimentsCount,
      favoritesCount: _favoritesCount,
      quickCaptureBuilder: (_) => quickCapture(),
      timerBuilder: (_) => timerWidget(),
      scheduleBuilder: (_) => scheduleWidget(),
      countdownBuilder: (_) => countdownWidget(),
      automationBuilder: (_) => automationWidget(),
      scratchpadBuilder: (_) => scratchpad(),
      musicPanelBuilder: (_) => musicPanel(),
      appearanceBuilder: (_) => appearance(showExpand: !compact),
      onOpenCodex: canUseCodexCards ? () => openCodexCard() : null,
      onSelectPage: (page) {
        if (compact) closeCompactSettings();
        selectSection(page);
      },
      currentPage: section,
      compact: compact,
      moduleOrder: layout.inspectorModules,
      showWorkspacePulse: layout.showWorkspacePulse,
    );
  }

  @override
  Widget build(BuildContext context) {
    _frameIdeas = null;
    _frameCounts = null;
    final s = WorkbenchStrings.of(context);
    final layout =
        LayoutPluginScope.of(context)?.effectiveLayout ??
        UiLayoutSpec.defaultPreset;
    return CallbackShortcuts(
      bindings: {
        if (compactSettingsOpen)
          const SingleActivator(LogicalKeyboardKey.escape):
              closeCompactSettings
        else if (focusMode)
          const SingleActivator(LogicalKeyboardKey.escape): _toggleFocusMode,
        if (!compactSettingsOpen) ...{
          const SingleActivator(LogicalKeyboardKey.keyK, control: true):
              _openCommandPalette,
          const SingleActivator(LogicalKeyboardKey.keyN, control: true):
              createIdea,
          const SingleActivator(
            LogicalKeyboardKey.keyF,
            control: true,
            shift: true,
          ): _toggleFocusMode,
          const SingleActivator(
            LogicalKeyboardKey.keyE,
            control: true,
            shift: true,
          ): _toggleEcoMode,
        },
      },
      child: Scaffold(
        body: Stack(
          children: [
            // Keep opaque modes opaque while their foregrounds crossfade.
            // This fill is inside DesktopFrame's clip, never in the native host.
            Positioned.fill(
              child: AnimatedContainer(
                duration: motionDuration(context, 280),
                curve: Curves.easeOutCubic,
                color: p.backdrop == BackgroundMode.transparent
                    ? (!kIsWeb &&
                              defaultTargetPlatform == TargetPlatform.android
                          ? p.background
                          : Colors.transparent)
                    : p.backdrop == BackgroundMode.solid
                    ? p.solidColor
                    : p.background,
              ),
            ),
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: motionDuration(context, 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: RepaintBoundary(
                  key: ValueKey(
                    '${p.theme.name}-${p.backdrop.name}-${p.uiTheme != null}',
                  ),
                  child: SizedBox.expand(
                    child:
                        p.uiTheme != null &&
                            p.backdrop == BackgroundMode.ambient
                        ? ThemeCanvas(
                            key: const ValueKey('theme-plugin-canvas'),
                            tokens: p.uiTheme!,
                          )
                        : CustomPaint(painter: AmbientPainter(p)),
                  ),
                ),
              ),
            ),
            if (!p.overridesMaterials) Positioned.fill(child: mediaCanvas()),
            if (!p.overridesMaterials &&
                p.backdrop == BackgroundMode.transparent)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedContainer(
                    key: const ValueKey('transparent-canvas-tint'),
                    duration: motionDuration(context, 280),
                    curve: Curves.easeOutCubic,
                    color: (p.surfaces.canvasColor ?? p.surface).withValues(
                      alpha: p.surfaces.canvasOpacity,
                    ),
                  ),
                ),
              ),
            if (p.liquidCanvas && !p.overridesMaterials && p.liquidRefractionEnabled)
              Positioned.fill(
                child: IgnorePointer(
                  child: LiquidGlassSurface(
                    key: const ValueKey('liquid-canvas'),
                    canvas: true,
                    transparentCanvas: p.backdrop == BackgroundMode.transparent,
                    tint: p.surface,
                    dark: p.dark,
                    borderRadius: BorderRadius.circular(p.windowRadius),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            if (p.overridesMaterials && p.backdrop != BackgroundMode.ambient)
              Positioned.fill(
                child: ThemeCanvas(
                  key: const ValueKey('theme-plugin-canvas'),
                  tokens: p.uiTheme!,
                ),
              ),
            SafeArea(
              minimum: EdgeInsets.only(top: widget.desktopCaption ? 32 : 0),
              child: BackdropGroup(
                backdropKey: _workbenchBackdropKey,
                child: CanvasNavigation(
                  navigatorKey: settingsNavigator,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final desktop = constraints.maxWidth >= 1050;
                      _hasDesktopRail = desktop;
                      final sidebar = constraints.maxWidth >= 760;
                      final inspectorWidth = codexFace && canUseCodexCards
                          ? codexWidth(constraints.maxWidth)
                          : layout.inspectorWidth;
                      final showInspector =
                          desktop && showAppearance && !focusMode;
                      final railPanel = sidebar
                          ? CollapsiblePanel(
                              key: const ValueKey('sidebar-panel'),
                              expanded: !focusMode,
                              axis: Axis.horizontal,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  left:
                                      layout.railPosition ==
                                          WorkbenchRailPosition.right
                                      ? (desktop ? 20 : 14)
                                      : 0,
                                  right:
                                      layout.railPosition ==
                                          WorkbenchRailPosition.left
                                      ? (desktop ? 20 : 14)
                                      : 0,
                                ),
                                child: WorkbenchRail(
                                  palette: p,
                                  section: section,
                                  expanded: sidebarExpanded,
                                  desktop: desktop,
                                  counts: _pageCounts,
                                  hasPluginSettings: _hasPluginSettings,
                                  focusMode: focusMode,
                                  expandedWidth: desktop
                                      ? layout.railExpandedWidth
                                      : null,
                                  compactWidth: layout.railCompactWidth,
                                  showCornerTips: layout.showCornerTips,
                                  alignRight:
                                      layout.railPosition ==
                                      WorkbenchRailPosition.right,
                                  onSelectPage: selectSection,
                                  onToggleExpanded: () {
                                    setState(
                                      () => sidebarExpanded = !sidebarExpanded,
                                    );
                                    persist();
                                  },
                                  onCreateIdea: createIdea,
                                  onOpenCommandPalette: _openCommandPalette,
                                  onToggleFocusMode: _toggleFocusMode,
                                  onOpenPluginSettings: openPluginSettings,
                                  componentInteractions: componentInteractions,
                                  cornerTipSurface: cornerTipSurface,
                                ),
                              ),
                            )
                          : null;
                      final inspectorPanel = desktop
                          ? CollapsiblePanel(
                              key: const ValueKey('settings-side-panel'),
                              expanded: showInspector,
                              axis: Axis.horizontal,
                              extent: inspectorWidth,
                              child: Padding(
                                padding: EdgeInsets.only(
                                  left:
                                      layout.inspectorSide ==
                                          WorkbenchInspectorSide.right
                                      ? 20
                                      : 0,
                                  right:
                                      layout.inspectorSide ==
                                          WorkbenchInspectorSide.left
                                      ? 20
                                      : 0,
                                ),
                                child: sideFaces(
                                  compactSettingsOpen,
                                  _buildInspector(compact: false),
                                ),
                              ),
                            )
                          : null;
                      return PopScope(
                        canPop: !compactSettingsOpen,
                        onPopInvokedWithResult: (didPop, result) {
                          if (!didPop && compactSettingsOpen) {
                            closeCompactSettings();
                          }
                        },
                        child: SettingsPageTransition(
                          showSettings: compactSettingsOpen,
                          duration: motionDuration(context, 320),
                          settingsBuilder: (_) => compactSettings(),
                          content: Padding(
                          padding: EdgeInsets.all(
                            desktop ? layout.pagePadding : 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (railPanel != null &&
                                  layout.railPosition ==
                                      WorkbenchRailPosition.left)
                                railPanel,
                              if (inspectorPanel != null &&
                                  layout.inspectorSide ==
                                      WorkbenchInspectorSide.left)
                                inspectorPanel,
                              Expanded(
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Column(
                                      children: [
                                        WorkbenchCommandBar(
                                          palette: p,
                                          section: section,
                                          visibleCount: visibleIdeas.length,
                                          sidebar: sidebar,
                                          desktop: desktop,
                                          showAppearance: showAppearance,
                                          focusMode: focusMode,
                                          compactCards: compactCards,
                                          search: search,
                                          searchFocus: searchFocus,
                                          onToggleAppearance: () {
                                            if (desktop) {
                                              if (focusMode) {
                                                setState(() {
                                                  focusMode = false;
                                                  showAppearance = true;
                                                });
                                              } else {
                                                setState(
                                                  () => showAppearance =
                                                      !showAppearance,
                                                );
                                              }
                                              persist();
                                            } else {
                                              FocusManager.instance.primaryFocus
                                                  ?.unfocus();
                                              setState(
                                                () =>
                                                    compactSettingsOpen = true,
                                              );
                                            }
                                          },
                                          onToggleFocusMode: _toggleFocusMode,
                                          onToggleCompactCards:
                                              _toggleCompactCards,
                                          onOpenCommandPalette:
                                              _openCommandPalette,
                                          onCreateIdea: createIdea,
                                          onClearSearch: () => setState(() {
                                            search.clear();
                                            query = '';
                                          }),
                                          wrapSearchInteractions: (child) =>
                                              componentInteractions(
                                                'search',
                                                child,
                                              ),
                                          recoveryControl: _recoveryControl(),
                                        ),
                                        if (widget.onImportLegacyCards != null)
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: TextButton.icon(
                                              onPressed: menuWritable
                                                  ? _importLegacyCards
                                                  : null,
                                              icon: const Icon(Icons.copy_all_outlined, size: 18),
                                              label: Text(_legacyImportLabel),
                                            ),
                                          ),
                                        if (widget.workbench != null &&
                                            !widget.workbench!.writable) ...[
                                          const SizedBox(height: 12),
                                          readOnlyNotice(),
                                        ],
                                        const SizedBox(height: 16),
                                        Expanded(
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Expanded(
                                                child: workspaceViewport(
                                                  desktop: desktop,
                                                  sidebar: sidebar,
                                                ),
                                              ),
                                              if (inspectorPanel != null &&
                                                  layout.inspectorSide ==
                                                      WorkbenchInspectorSide
                                                          .right)
                                                inspectorPanel,
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (layout.showFooterOverlay)
                                      AnimatedPositioned(
                                        duration: desktop
                                            ? workbenchDuration(context, 280)
                                            : Duration.zero,
                                        curve: WorkbenchCurves.emphasized,
                                        left: 0,
                                        right:
                                            (showInspector &&
                                                layout.inspectorSide ==
                                                    WorkbenchInspectorSide
                                                        .right)
                                            ? inspectorWidth
                                            : 0,
                                        bottom: sidebar || focusMode ? 0 : 72,
                                        child: componentInteractions(
                                          'footer',
                                          FooterOverlay(
                                            music: music,
                                            timer: TimerScope.of(context),
                                            schedule:
                                                SchedulePreferencesScope.of(
                                                  context,
                                                ),
                                            countdown: CountdownScope.of(
                                              context,
                                            ),
                                            reminders: _footerReminders,
                                            onTapTimer: () =>
                                                _openFloatingWidget('timer'),
                                            onTapSchedule: _focusScheduleDate,
                                            onTapCard: _openCardById,
                                          ),
                                        ),
                                      ),
                                    if (_floatingWindows.isNotEmpty)
                                      Positioned.fill(
                                        child: FloatingWidgetLayer(
                                          palette: p,
                                          windows: _floatingWindows,
                                          viewportSize: Size(
                                            constraints.maxWidth,
                                            constraints.maxHeight,
                                          ),
                                          canDetach: (_) =>
                                              _detachedBridge.supportedPlatform,
                                          contentBuilder:
                                              _buildFloatingWidgetContent,
                                          onMove: _moveFloatingWidget,
                                          onResize: _resizeFloatingWidget,
                                          onFocus: _focusFloatingWidget,
                                          onDetach: (id) {
                                            final idx = _floatingWindows
                                                .indexWhere((w) => w.id == id);
                                            final relPos = idx >= 0
                                                ? _floatingWindows[idx].offset
                                                : null;
                                            _closeFloatingWidget(id);
                                            _detachNativeWidget(
                                              id,
                                              relPos: relPos,
                                            );
                                          },
                                          onDragEnd: _handleFloatingDragEnd,
                                          onClose: _closeFloatingWidget,
                                        ),
                                      ),
                                    if (!sidebar && !focusMode)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: WorkbenchMobileNav(
                                          palette: p,
                                          section: section,
                                          onSelectPage: selectSection,
                                        ),
                                      ),
                                    if (focusMode)
                                      Positioned(
                                        right: 8,
                                        bottom: 10,
                                        child: Tooltip(
                                          message: s.exitFocusTooltip,
                                          child: FilledButton.tonalIcon(
                                            key: const ValueKey(
                                              'exit-focus-pill',
                                            ),
                                            onPressed: _toggleFocusMode,
                                            icon: const Icon(
                                              Icons.fullscreen_exit_rounded,
                                              size: 16,
                                            ),
                                            label: Text(
                                              s.actionFocusOff,
                                              style: const TextStyle(
                                                fontSize: 11,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void selectSection(WorkbenchPage value) => setState(() {
    FocusManager.instance.primaryFocus?.unfocus();
    section = value;
    filter = GeneralFilter.all;
  });

  Widget? _recoveryControl() {
    if (widget.workbench is WorkbenchEditorDraftRecovery ||
        widget.workbench is WorkbenchEditorDraftHandoffProposalSupport ||
        (widget.workbench is WorkbenchEditorRecovery &&
            widget.workbench is WorkbenchEditorDraftImportSupport)) {
      return Material(
        type: MaterialType.transparency,
        child: PopupMenuButton<String>(
          key: const ValueKey('editor-recovery-open'),
          tooltip: l.mainEditorRecoveryTitle,
          borderRadius: p.borderRadius(11),
          shape: RoundedRectangleBorder(borderRadius: p.borderRadius(12)),
          onSelected: (value) {
            if (value == 'drafts') {
              unawaited(reviewDraftJournal());
            } else if (value == 'handoffs') {
              unawaited(reviewDraftHandoffRecovery());
            } else if (value == 'imports') {
              unawaited(reviewDraftImportRecovery());
            } else {
              unawaited(reviewEditorRecovery());
            }
          },
          itemBuilder: (_) => [
            if (widget.workbench is WorkbenchEditorDraftRecovery)
              PopupMenuItem(
                key: const ValueKey('editor-recovery-menu-drafts'),
                value: 'drafts',
                child: Text(l.mainDraftJournalTitle),
              ),
            if (widget.workbench is WorkbenchEditorRecovery)
              PopupMenuItem(
                key: const ValueKey('editor-recovery-menu-edits'),
                value: 'edits',
                child: Text(l.mainEditorRecoveryTitle),
              ),
            if (widget.workbench is WorkbenchEditorDraftImportSupport)
              PopupMenuItem(
                key: const ValueKey('editor-recovery-menu-imports'),
                value: 'imports',
                child: Text(l.mainDraftImportRecoveryTitle),
              ),
            if (widget.workbench is WorkbenchEditorDraftHandoffProposalSupport)
              PopupMenuItem(
                key: const ValueKey('editor-recovery-menu-handoffs'),
                value: 'handoffs',
                child: Text(l.mainDraftHandoffRecoveryTitle),
              ),
          ],
          child: WorkbenchCommandBar.actionIconBox(
            context: context,
            p: p,
            icon: Icon(Icons.history_rounded, size: 18, color: p.muted),
          ),
        ),
      );
    }
    if (widget.workbench is WorkbenchEditorRecovery) {
      return WorkbenchCommandBar.actionIconButton(
        key: const ValueKey('editor-recovery-open'),
        context: context,
        p: p,
        tooltip: l.mainEditorRecoveryTitle,
        onPressed: reviewEditorRecovery,
        icon: Icon(Icons.history_rounded, size: 18, color: p.muted),
      );
    }
    if (widget.workbench is WorkbenchEditorDraftImportSupport) {
      return WorkbenchCommandBar.actionIconButton(
        key: const ValueKey('draft-import-recovery-open'),
        context: context,
        p: p,
        tooltip: l.mainDraftImportRecoveryTitle,
        onPressed: reviewDraftImportRecovery,
        icon: Icon(Icons.history_rounded, size: 18, color: p.muted),
      );
    }
    return null;
  }

  Widget _heroBackdropArtwork() {
    final plugin = ThemePluginScope.of(context)?.plugin;
    if (p.uiTheme != null && plugin != null) {
      return ThemeArtwork(plugin: plugin);
    }
    if (p.uiEffect?.enableHeroOrb == false) {
      return const SizedBox.shrink();
    }
    return RepaintBoundary(child: CustomPaint(painter: OrbPainter(p)));
  }

  Widget workspaceViewport({required bool desktop, required bool sidebar}) {
    final layout =
        LayoutPluginScope.of(context)?.effectiveLayout ??
        UiLayoutSpec.defaultPreset;
    final items = visibleIdeas;
    final queryPending =
        _usesHostQueries &&
        _queries.phase == QueryPhase.loading &&
        !_queries.refreshing;
    final showInlineCapture = !desktop || !showAppearance || focusMode;
    return WorkspaceViewport(
      page: section.id,
      pageIndex: section.index,
      session: widget.workbench ?? this,
      queryPending: queryPending,
      compactList: compactCards,
      maxColumns: layout.maxGridColumns,
      cardGap: layout.cardGap,
      contentMaxWidth: layout.contentMaxWidth,
      ecoMode: p.ecoMode,
      cardRegionKey: ValueKey(switch (section) {
        WorkbenchPage.inbox => 'inbox-list',
        WorkbenchPage.projects => 'project-board',
        WorkbenchPage.laboratory => 'experiment-journal',
        WorkbenchPage.favorites => 'favorites-library',
        _ => 'overview-cards',
      }),
      ids: [for (final idea in items) idea.id],
      twoColumnWidth: switch (section) {
        WorkbenchPage.overview => 460,
        WorkbenchPage.projects => 660,
        _ => double.infinity,
      },
      threeColumnWidth: section == WorkbenchPage.overview
          ? 860
          : double.infinity,
      status: cardsStatus(items),
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (section == WorkbenchPage.overview) ...[
            if (layout.showHero)
              WorkbenchBentoHero(
                palette: p,
                backdropArtwork: _heroBackdropArtwork(),
                inboxCount: _inboxCount,
                activeProjectsCount: _activeProjectsCount,
                experimentsCount: _experimentsCount,
                favoritesCount: _favoritesCount,
                headerStyle: layout.headerStyle,
                onSelectPage: selectSection,
                onCreateIdea: createIdea,
                wrapInteractions: componentInteractions,
              ),
          ] else
            pageIntro(),
          if (section != WorkbenchPage.overview || layout.showHero)
            const SizedBox(height: 18),
          WorkspaceFilterBar(
            palette: p,
            section: section,
            filter: filter,
            pageFilters: pageFilters,
            query: query,
            visibleCount: items.length,
            queryPending: queryPending,
            sortMenu: cardSortMenu(),
            onSelectFilter: (label) => setState(() => filter = label),
            onClearQuery: () => setState(() {
              search.clear();
              query = '';
            }),
          ),
          const SizedBox(height: 14),
        ],
      ),
      itemBuilder: (_, index) => sortableCard(
        items[index],
        section == WorkbenchPage.overview
            ? ideaCard(items[index])
            : specializedCard(items[index], index),
      ),
      footer: Padding(
        padding: EdgeInsets.only(
          top: showInlineCapture ? 20 : 0,
          bottom: sidebar
              ? (layout.showFooterOverlay ? 76 : 24)
              : (layout.showFooterOverlay ? 136 : 96),
        ),
        child: showInlineCapture ? quickCapture() : const SizedBox.shrink(),
      ),
    );
  }

  Widget? cardsStatus(List<Idea> items) {
    if (_usesHostQueries &&
        _queries.phase != QueryPhase.ready &&
        !_queries.refreshing) {
      final failed = _queries.phase == QueryPhase.failed;
      final capacity = failed && (_queries.failure?.capacity ?? false);
      return Glass(
        componentId: 'query-status',
        p: p,
        child: SizedBox(
          height: 160,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!failed)
                  SizedBox(
                    width: 100,
                    child: LinearProgressIndicator(color: p.accent),
                  ),
                const SizedBox(height: 12),
                Text(
                  failed
                      ? capacity
                            ? l.mainQueryCapacity
                            : (_queries.failure?.terminal ?? false)
                            ? l.mainQueryTerminated
                            : l.mainQueryUnknown
                      : l.mainQueryLoading,
                  key: ValueKey(failed ? 'query-error' : 'query-loading'),
                  style: TextStyle(color: p.muted),
                ),
                if (capacity)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Text(
                      l.mainQueryCapacityDetail,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ),
                if (failed)
                  TextButton(
                    key: const ValueKey('query-retry'),
                    onPressed: _queries.retry,
                    child: Text(
                      capacity
                          ? l.mainCheckAgain
                          : (_queries.failure?.terminal ?? false)
                          ? l.mainQueryAgain
                          : l.mainQueryRetry,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return Glass(
        componentId: 'empty',
        p: p,
        child: SizedBox(
          height: 160,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.search_off_rounded, color: p.muted),
                const SizedBox(height: 12),
                Text(l.mainNoMatches, style: TextStyle(color: p.muted)),
                TextButton(
                  onPressed: () => setState(() {
                    search.clear();
                    query = '';
                    filter = GeneralFilter.all;
                    section = WorkbenchPage.overview;
                  }),
                  child: Text(l.mainViewAll),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return null;
  }

  Widget ideaCard(Idea idea) {
    void toggleFavorite() {
      if (widget.workbench != null) {
        pluginChange(PluginAction.favorite, idea, flag: !idea.favorite);
        return;
      }
      setState(() => idea.favorite = !idea.favorite);
      persist();
    }

    final totalSteps = idea.versioned?.tasks.length ?? idea.todos.length;
    final completedSteps =
        idea.versioned?.completeCount ?? idea.legacyCompletedCount;
    final ambiguousSteps = idea.versioned?.ambiguousCount ?? 0;
    final favoriteTooltip = idea.favorite
        ? l.mainUnfavoriteTooltip(displayTitle(idea))
        : l.mainFavoriteTooltip(displayTitle(idea));
    final attachmentHintLabel = idea.attachments.isNotEmpty
        ? l.mainCardAttachments(
            idea.attachments.length,
            idea.attachments.first.source.name,
          )
        : null;
    final schedulePrefs = SchedulePreferencesScope.of(context);
    final cardSchedules =
        schedulePrefs?.entriesForCard(idea.id) ?? const <ScheduleEntry>[];
    final primarySchedule = schedulePrefs?.primaryEntryForCard(idea.id);
    final s = WorkbenchStrings.of(context);
    final scheduleLabel = primarySchedule == null
        ? null
        : s.formatCardScheduleBadge(
            primarySchedule,
            DateTime.now(),
            cardSchedules.length,
          );
    final scheduleCompleted = primarySchedule?.completed ?? false;
    final onTapSchedule = primarySchedule == null
        ? null
        : () => _focusScheduleDate(primarySchedule.date);

    return cardInteractions(
      idea,
      radius: compactCards ? 16 : 20,
      compactCards
          ? WorkbenchIdeaListRow(
              palette: p,
              id: idea.id,
              title: displayTitle(idea),
              description: displayDescription(idea),
              categoryLabel: categoryLabel(idea.category),
              timeLabel: timeLabel(idea.time),
              icon: idea.icon,
              color: idea.color,
              favorite: idea.favorite,
              favoriteTooltip: favoriteTooltip,
              attachmentCount: idea.attachments.length,
              scheduleLabel: scheduleLabel,
              scheduleCompleted: scheduleCompleted,
              onTapSchedule: onTapSchedule,
              completedSteps: completedSteps,
              totalSteps: totalSteps,
              onTap: () => openIdea(idea),
              onToggleFavorite: toggleFavorite,
            )
          : WorkbenchIdeaCard(
              palette: p,
              id: idea.id,
              title: displayTitle(idea),
              description: displayDescription(idea),
              categoryLabel: categoryLabel(idea.category),
              timeLabel: timeLabel(idea.time),
              icon: idea.icon,
              color: idea.color,
              favorite: idea.favorite,
              favoriteTooltip: favoriteTooltip,
              attachmentCount: idea.attachments.length,
              attachmentHintLabel: attachmentHintLabel,
              scheduleLabel: scheduleLabel,
              scheduleCompleted: scheduleCompleted,
              onTapSchedule: onTapSchedule,
              completedSteps: completedSteps,
              totalSteps: totalSteps,
              ambiguousSteps: ambiguousSteps,
              canEdit: canChangeCard(idea),
              density:
                  (LayoutPluginScope.of(context)?.effectiveLayout ??
                          UiLayoutSpec.defaultPreset)
                      .cardDensity,
              onTap: () => openIdea(idea),
              onToggleFavorite: toggleFavorite,
              onEdit: () => openIdea(idea, initialAction: 'edit'),
            ),
    );
  }

  List<ScheduleCardOption> _scheduleCardOptions() => [
    for (final idea in ideas)
      ScheduleCardOption(
        id: idea.id,
        title: displayTitle(idea),
        categoryLabel: categoryLabel(idea.category),
        icon: idea.icon,
        color: idea.color,
      ),
  ];

  void _focusScheduleDate(DateTime date) {
    final normalized = ScheduleEntry.dateOnly(date);
    final desktop = MediaQuery.sizeOf(context).width >= 1050;
    setState(() {
      _selectedScheduleDate = normalized;
      codexFace = false;
      inspectorTab = InspectorTab.studio;
      if (desktop) {
        focusMode = false;
        showAppearance = true;
      } else {
        compactSettingsOpen = true;
      }
    });
    persist();
  }

  Future<void> _createOrEditSchedule({
    ScheduleEntry? entry,
    DateTime? date,
    String? linkedCardId,
    String? suggestedTitle,
  }) async {
    final prefs = SchedulePreferencesScope.of(context);
    if (prefs == null) return;
    final result = await showScheduleEntryDialog(
      context: context,
      palette: p,
      cards: _scheduleCardOptions(),
      initialDate: entry?.date ?? date ?? _selectedScheduleDate,
      initialEntry: entry,
      initialLinkedCardId: linkedCardId,
      initialTitle: suggestedTitle,
    );
    if (!mounted || result == null) return;
    if (entry == null) {
      await prefs.add(
        title: result.title,
        date: result.date,
        timeText: result.timeText,
        note: result.note,
        linkedCardId: result.linkedCardId,
      );
    } else {
      await prefs.update(result);
    }
    if (!mounted) return;
    setState(() => _selectedScheduleDate = result.date);
  }

  void _openCardById(String cardId) {
    for (final idea in ideas) {
      if (idea.id == cardId) {
        openIdea(idea);
        return;
      }
    }
  }

  Future<void> _createOrEditCountdown({
    CountdownItem? item,
    String? linkedCardId,
  }) async {
    final prefs = CountdownScope.of(context);
    if (prefs == null) return;
    final result = await showCountdownDialog(
      context: context,
      palette: p,
      cards: _scheduleCardOptions(),
      initialItem: item,
      initialLinkedCardId: linkedCardId,
    );
    if (!mounted || result == null) return;
    if (item == null) {
      await prefs.add(
        title: result.title,
        targetDate: result.targetDate,
        note: result.note,
        pinned: result.pinned,
        linkedCardId: result.linkedCardId,
      );
    } else {
      await prefs.update(result);
    }
  }

  Future<void> _createAutomationRule() async {
    final auto = AutomationScope.of(context);
    if (auto == null) return;
    final result = await showAutomationRuleDialog(context: context, palette: p);
    if (!mounted || result == null) return;
    await auto.addRule(
      name: result.name,
      trigger: result.trigger,
      action: result.action,
      customMessage: result.customMessage,
    );
  }

  void _openFloatingWidget(String id) {
    final s = WorkbenchStrings.of(context);
    final existingIdx = _floatingWindows.indexWhere((w) => w.id == id);
    if (existingIdx >= 0) {
      _focusFloatingWidget(id);
      return;
    }
    final meta = switch (id) {
      'timer' => (s.timerTitle, Icons.timer_outlined, const Size(320, 290)),
      'schedule' => (
        s.scheduleTitle,
        Icons.calendar_month_rounded,
        const Size(340, 420),
      ),
      'countdown' => (
        s.countdownTitle,
        Icons.hourglass_bottom_rounded,
        const Size(320, 300),
      ),
      _ => (s.automationTitle, Icons.bolt_rounded, const Size(340, 340)),
    };
    final step = _floatingWindows.length * 28.0;
    setState(() {
      _floatingWindows.add(
        FloatingWindowState(
          id: id,
          title: meta.$1,
          icon: meta.$2,
          offset: Offset(120 + step, 96 + step),
          size: meta.$3,
        ),
      );
    });
  }

  void _focusFloatingWidget(String id) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0 || idx == _floatingWindows.length - 1) return;
    setState(() {
      final item = _floatingWindows.removeAt(idx);
      _floatingWindows.add(item);
    });
  }

  void _moveFloatingWidget(String id, Offset delta) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0) return;
    setState(() {
      final cur = _floatingWindows[idx];
      _floatingWindows[idx] = cur.copyWith(offset: cur.offset + delta);
    });
  }

  void _resizeFloatingWidget(String id, Offset delta) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0) return;
    setState(() {
      final cur = _floatingWindows[idx];
      _floatingWindows[idx] = cur.copyWith(
        size: Size(
          (cur.size.width + delta.dx).clamp(
            FloatingWindowState.minWidth,
            FloatingWindowState.maxWidth,
          ),
          (cur.size.height + delta.dy).clamp(
            FloatingWindowState.minHeight,
            FloatingWindowState.maxHeight,
          ),
        ),
      );
    });
  }

  void _closeFloatingWidget(String id) {
    setState(() {
      _floatingWindows.removeWhere((w) => w.id == id);
    });
  }

  void _handleFloatingDragEnd(String id, Size viewportSize) {
    final idx = _floatingWindows.indexWhere((w) => w.id == id);
    if (idx < 0 || !_detachedBridge.supportedPlatform) return;
    final cur = _floatingWindows[idx];
    const threshold = 36.0;
    final outside = cur.offset.dx < -threshold ||
        cur.offset.dy < -threshold ||
        cur.offset.dx + cur.size.width > viewportSize.width + threshold ||
        cur.offset.dy + cur.size.height > viewportSize.height + threshold;
    if (outside) {
      final relPos = cur.offset;
      _closeFloatingWidget(id);
      _detachNativeWidget(id, relPos: relPos);
    }
  }

  final Map<String, Offset> _detachedWidgetRelPos = {};

  void _detachNativeWidget(String id, {Offset? relPos}) {
    if (!_detachedBridge.supportedPlatform) return;
    setState(() {
      _detachedWidgetPinned[id] = _detachedWidgetPinned[id] ?? true;
      if (relPos != null) {
        _detachedWidgetRelPos[id] = relPos;
      }
    });
    _syncDetachedWindows();
  }

  void _handleDetachedAction(String id, String action) {
    if (!mounted) return;
    switch (action) {
      case 'toggle':
        _boundTimer?.toggle();
      case 'reset':
        _boundTimer?.reset();
      case 'togglePin':
        setState(() {
          _detachedWidgetPinned[id] = !(_detachedWidgetPinned[id] ?? true);
        });
        _syncDetachedWindows();
      case 'dock':
        setState(() {
          _detachedWidgetPinned.remove(id);
          _detachedWidgetRelPos.remove(id);
        });
        unawaited(_detachedBridge.close(id));
    }
  }

  DetachedWindowTheme _detachedTheme() {
    final surfaceColor = p.overridesMaterials
        ? p.surface
        : (p.backdrop == BackgroundMode.solid ? p.solidColor : p.surface);
    final radius = p.overridesMaterials ? p.uiTheme!.radius : p.cornerRadius;
    final family =
        Theme.of(context).textTheme.bodyMedium?.fontFamily ??
        'Microsoft YaHei UI';
    return DetachedWindowTheme(
      dark: p.dark,
      surfaceArgb: surfaceColor.toARGB32(),
      bgArgb: p.background.toARGB32(),
      inkArgb: p.ink.toARGB32(),
      mutedArgb: p.muted.toARGB32(),
      accentArgb: p.accent.toARGB32(),
      onAccentArgb: p.onAccent.toARGB32(),
      lineArgb: p.line.toARGB32(),
      edgeArgb: p.glassEdge.toARGB32(),
      cornerRadius: radius,
      frostedOpacity: p.frostedOpacity,
      isSolid: p.backdrop == BackgroundMode.solid,
      fontFamily: family,
    );
  }

  void _syncDetachedEditorsTheme() {
    if (!mounted || _detachedEditors.isEmpty) return;
    final theme = _detachedTheme();
    for (final entry in List<MapEntry<String, DetachedIdeaDraft>>.from(
      _detachedEditors.entries,
    )) {
      final draft = entry.value;
      final pinned = _detachedEditorPinned[draft.id] ?? true;
      unawaited(
        _detachedBridge.openEditor(
          id: draft.id,
          windowTitle: draft.isEdit ? l.mainEditIdeaTitle : l.mainNewIdeaTitle,
          title: draft.title,
          description: draft.description,
          category: draft.category,
          todos: draft.todos,
          pinned: pinned,
          dark: theme.dark,
          accentArgb: theme.accentArgb,
          bgArgb: theme.bgArgb,
          theme: theme,
          previewMode: draft.previewMode,
          updateThemeOnly: true,
        ),
      );
    }
  }

  void _syncDetachedWindows() {
    if (!mounted || _detachedWidgetPinned.isEmpty) return;
    final s = WorkbenchStrings.of(context);
    final now = DateTime.now();
    final theme = _detachedTheme();
    for (final entry in List<MapEntry<String, bool>>.from(
      _detachedWidgetPinned.entries,
    )) {
      final id = entry.key;
      final pinned = entry.value;
      final relPos = _detachedWidgetRelPos[id];
      if (id == 'timer' && _boundTimer != null) {
        final t = _boundTimer!;
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'timer',
            kind: 'timer',
            title: s.timerTitle,
            primaryText: t.formattedTime,
            secondaryText: t.linkedLabel ?? s.timerModeLabel(t.mode),
            badgeText: s.timerTodayStats(
              t.completedSessionsToday,
              t.focusMinutesToday,
            ),
            progress: t.progress,
            running: t.running,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      } else if (id == 'countdown' && _boundCountdown != null) {
        final item = _boundCountdown!.primaryForFooter(now);
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'countdown',
            kind: 'countdown',
            title: s.countdownTitle,
            primaryText: item == null
                ? s.countdownEmpty
                : s.countdownDaysBadge(item.daysFrom(now)),
            secondaryText: item?.title ?? '',
            badgeText: item?.targetDateKey ?? '',
            progress: 0.0,
            running: false,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      } else if (id == 'schedule' && _boundSchedule != null) {
        final todayItems = _boundSchedule!.entriesForDate(now);
        final first = todayItems.isEmpty ? null : todayItems.first;
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'schedule',
            kind: 'schedule',
            title: s.scheduleTitle,
            primaryText: first?.title ?? s.scheduleEmptyDay,
            secondaryText: first == null
                ? ''
                : (first.isAllDay ? s.scheduleAllDay : first.timeText),
            badgeText: s.scheduleTodayPending(
              _boundSchedule!.pendingCountForDate(now),
            ),
            progress: 0.0,
            running: false,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      } else if (id == 'automation' && _boundAutomation != null) {
        final enabled = _boundAutomation!.rules.where((r) => r.enabled).toList();
        final latestLog = _boundAutomation!.logs.isEmpty
            ? null
            : _boundAutomation!.logs.first;
        unawaited(
          _detachedBridge.openOrUpdate(
            id: 'automation',
            kind: 'automation',
            title: s.automationTitle,
            primaryText: s.automationEnabledBadge(_boundAutomation!.enabledCount),
            secondaryText: latestLog?.summary ??
                (enabled.isNotEmpty ? enabled.first.name : ''),
            badgeText: enabled.isNotEmpty ? enabled.first.name : '',
            progress: 0.0,
            running: false,
            pinned: pinned,
            dark: theme.dark,
            accentArgb: theme.accentArgb,
            bgArgb: theme.bgArgb,
            theme: theme,
            relX: relPos?.dx.round(),
            relY: relPos?.dy.round(),
          ),
        );
      }
    }
  }

  void _openNativeDetachedEditor(DetachedIdeaDraft draft, {Offset? relPos}) {
    if (!_detachedBridge.supportedPlatform) return;
    _detachedEditors[draft.id] = draft;
    _detachedEditorPinned[draft.id] = _detachedEditorPinned[draft.id] ?? true;
    final theme = _detachedTheme();
    unawaited(
      _detachedBridge.openEditor(
        id: draft.id,
        windowTitle: draft.isEdit ? l.mainEditIdeaTitle : l.mainNewIdeaTitle,
        title: draft.title,
        description: draft.description,
        category: draft.category,
        todos: draft.todos,
        pinned: _detachedEditorPinned[draft.id] ?? true,
        dark: theme.dark,
        accentArgb: theme.accentArgb,
        bgArgb: theme.bgArgb,
        theme: theme,
        previewMode: draft.previewMode,
        relX: relPos?.dx.round(),
        relY: relPos?.dy.round(),
      ),
    );
  }

  void _handleDetachedEditorAction(
    String id,
    String action,
    DetachedEditorPayload payload,
  ) {
    if (!mounted) return;
    final draft = _detachedEditors[id];
    if (action == 'close') {
      _detachedEditors.remove(id);
      _detachedEditorPinned.remove(id);
      unawaited(_detachedBridge.close(id));
      return;
    }
    if (draft == null) return;
    final updated = draft.copyWith(
      title: payload.title,
      description: payload.description,
      category: payload.category,
      todos: payload.todos,
    );
    if (action == 'togglePin') {
      final nextPin = !(_detachedEditorPinned[id] ?? true);
      _detachedEditorPinned[id] = nextPin;
      _detachedEditors[id] = updated;
      final theme = _detachedTheme();
      unawaited(
        _detachedBridge.openEditor(
          id: id,
          windowTitle: updated.isEdit
              ? l.mainEditIdeaTitle
              : l.mainNewIdeaTitle,
          title: updated.title,
          description: updated.description,
          category: updated.category,
          todos: updated.todos,
          pinned: nextPin,
          dark: theme.dark,
          accentArgb: theme.accentArgb,
          bgArgb: theme.bgArgb,
          theme: theme,
          previewMode: updated.previewMode,
        ),
      );
      return;
    }
    if (action == 'dock') {
      _detachedEditors.remove(id);
      _detachedEditorPinned.remove(id);
      unawaited(_detachedBridge.close(id));
      if (updated.isEdit && updated.initialIdea != null) {
        unawaited(
          openIdea(
            updated.initialIdea!,
            initialAction: 'edit',
            initialDraft: updated,
          ),
        );
      } else {
        unawaited(createIdea(initialDraft: updated));
      }
      return;
    }
    if (action == 'save') {
      _detachedEditors.remove(id);
      _detachedEditorPinned.remove(id);
      unawaited(_detachedBridge.close(id));
      unawaited(_saveDetachedDraft(updated));
    }
  }

  Future<void> _saveDetachedDraft(DetachedIdeaDraft draft) async {
    final backend = widget.workbench;
    final baseline = draft.initialIdea;
    final cleanTitle = draft.title.trim().isEmpty
        ? l.mainNewIdeaTitle
        : draft.title.trim();
    final cleanDesc = draft.description.trim().isEmpty
        ? '从一个小小的念头开始。'
        : draft.description.trim();
    final todoList = draft.todos
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toSet()
        .toList();
    final idea = Idea(
      cleanTitle,
      cleanDesc,
      draft.category,
      baseline?.icon ?? Icons.auto_awesome_outlined,
      baseline?.color ?? const Color(0xFF9D87D4),
      attachments: List.of(baseline?.attachments ?? const []),
      stage: draft.stage,
      hypothesis: draft.hypothesis,
      conclusion: draft.conclusion,
      id: draft.id,
      versioned: baseline?.versioned,
      contentOwner: baseline?.contentOwner,
      contentRevision: baseline?.contentRevision,
      favorite: baseline?.favorite ?? draft.initialFavorite,
      time: baseline?.time ?? '刚刚',
      todos: todoList,
      completed: (baseline?.completed ?? <String>{}).intersection(
        todoList.toSet(),
      ),
    );
    if (backend == null) {
      setState(() {
        final idx = ideas.indexWhere((item) => item.id == idea.id);
        if (idx >= 0) {
          ideas[idx] = idea;
        } else {
          ideas.insert(0, idea);
        }
        filter = GeneralFilter.all;
        query = '';
        search.clear();
      });
      persist();
    } else {
      try {
        final retained = backend is WorkbenchEditorDraftRuntime
            ? (backend as WorkbenchEditorDraftRuntime).retainedEditorDraft(
                idea.id,
              )
            : null;
        if (retained != null) {
          final saved = await pendingUiWrites.track(
            retained.editor.save(
              idea,
              EditorFields(
                title: cleanTitle,
                description: cleanDesc,
                hypothesis: draft.hypothesis,
                conclusion: draft.conclusion,
                todos: draft.todos,
              ),
            ),
          );
          if (mounted && identical(widget.workbench, backend)) {
            _acceptEditorResult(saved, backend);
          }
        } else if (baseline?.versioned != null &&
            backend is WorkbenchVersionedEditorSupport &&
            backend is WorkbenchMixedContent) {
          WorkbenchEditorSession? editor;
          try {
            final session = await (backend as WorkbenchVersionedEditorSupport)
                .openVersionedEditor(
                  idea.id,
                  expectedRevision: idea.contentRevision,
                );
            editor = VersionedWorkbenchEditorAdapter(
              session,
              baseline!.versioned!,
              (backend as WorkbenchMixedContent).workspaceRecord,
              isCurrent: () => mounted && identical(widget.workbench, backend),
              reopen: (confirmed) =>
                  _openConfirmedVersionedEditor(backend, confirmed),
            );
            final saved = await pendingUiWrites.track(
              editor.save(
                idea,
                EditorFields(
                  title: cleanTitle,
                  description: cleanDesc,
                  hypothesis: draft.hypothesis,
                  conclusion: draft.conclusion,
                  todos: draft.todos,
                ),
              ),
            );
            if (mounted && identical(widget.workbench, backend)) {
              _acceptEditorResult(saved, backend);
            }
          } finally {
            await editor?.close().catchError((_) {});
          }
        } else {
          WorkbenchEditorSession? editor;
          try {
            editor = await _openEditor(idea.id, !draft.isEdit);
            if (editor != null) {
              final saved = await pendingUiWrites.track(
                editor.save(
                  idea,
                  EditorFields(
                    title: cleanTitle,
                    description: cleanDesc,
                    hypothesis: draft.hypothesis,
                    conclusion: draft.conclusion,
                    todos: draft.todos,
                  ),
                ),
              );
              if (mounted && identical(widget.workbench, backend)) {
                _acceptEditorResult(saved, backend);
              }
            } else {
              await pluginChange(
                draft.isEdit ? PluginAction.edit : PluginAction.create,
                idea,
              );
            }
          } finally {
            await editor?.close().catchError((_) {});
          }
        }
      } catch (_) {
        if (!mounted) return;
        _footerReminders.post(
          FooterAlert(
            id: 'detached-save-err-${DateTime.now().microsecondsSinceEpoch}',
            badge: l.mainSaveNotSubmitted,
            message: cleanTitle,
            linkedCardId: idea.id,
            createdAt: DateTime.now(),
          ),
        );
        return;
      }
    }
    if (!mounted) return;
    _footerReminders.post(
      FooterAlert(
        id: 'detached-save-${DateTime.now().microsecondsSinceEpoch}',
        badge: l.mainSaveIdea,
        message: cleanTitle,
        linkedCardId: idea.id,
        createdAt: DateTime.now(),
      ),
    );
  }

  Widget _buildDetachedNoticeCard(
    String id,
    String title,
    IconData icon,
  ) {
    final s = WorkbenchStrings.of(context);
    return Glass(
      componentId: id,
      p: p,
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, size: 16, color: p.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.widgetDetachedBanner(title),
                style: TextStyle(fontSize: 11, color: p.ink),
              ),
            ),
            TextButton(
              onPressed: () => _handleDetachedAction(id, 'dock'),
              child: Text(
                s.widgetDockTooltip,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingWidgetContent(String id) => switch (id) {
    'timer' => timerWidget(embedded: true),
    'schedule' => scheduleWidget(embedded: true),
    'countdown' => countdownWidget(embedded: true),
    _ => automationWidget(embedded: true),
  };

  Widget timerWidget({bool embedded = false}) {
    final timer = TimerScope.of(context);
    if (timer == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('timer')) {
      return _buildDetachedNoticeCard('timer', s.timerTitle, Icons.timer_outlined);
    }
    final card = ListenableBuilder(
      listenable: timer,
      builder: (context, _) => WorkbenchTimerCard(
        palette: p,
        controller: timer,
        cards: _scheduleCardOptions(),
        embedded: embedded,
        onFloat: embedded ? null : () => _openFloatingWidget('timer'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('timer'),
      ),
    );
    return embedded ? card : componentInteractions('timer', card);
  }

  Widget countdownWidget({bool embedded = false}) {
    final prefs = CountdownScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('countdown')) {
      return _buildDetachedNoticeCard(
        'countdown',
        s.countdownTitle,
        Icons.hourglass_bottom_rounded,
      );
    }
    final card = ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => WorkbenchCountdownCard(
        palette: p,
        preferences: prefs,
        cards: _scheduleCardOptions(),
        embedded: embedded,
        onCreate: () => _createOrEditCountdown(),
        onEdit: (item) => _createOrEditCountdown(item: item),
        onOpenCard: _openCardById,
        onFloat: embedded ? null : () => _openFloatingWidget('countdown'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('countdown'),
      ),
    );
    return embedded ? card : componentInteractions('countdown', card);
  }

  Widget automationWidget({bool embedded = false}) {
    final prefs = AutomationScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('automation')) {
      return _buildDetachedNoticeCard(
        'automation',
        s.automationTitle,
        Icons.bolt_rounded,
      );
    }
    final card = ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => WorkbenchAutomationCard(
        palette: p,
        preferences: prefs,
        embedded: embedded,
        onCreateRule: _createAutomationRule,
        onRunRuleNow: (rule) =>
            prefs.runRuleNow(rule, runtime: _automationRuntime()),
        onFloat: embedded ? null : () => _openFloatingWidget('automation'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('automation'),
      ),
    );
    return embedded ? card : componentInteractions('automation', card);
  }

  Widget scheduleWidget({bool embedded = false}) {
    final prefs = SchedulePreferencesScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    if (!embedded && _detachedWidgetPinned.containsKey('schedule')) {
      return _buildDetachedNoticeCard(
        'schedule',
        s.scheduleTitle,
        Icons.calendar_month_rounded,
      );
    }
    final card = ListenableBuilder(
      listenable: prefs,
      builder: (context, _) => WorkbenchScheduleCard(
        palette: p,
        preferences: prefs,
        cards: _scheduleCardOptions(),
        selectedDate: _selectedScheduleDate,
        embedded: embedded,
        onSelectDate: (date) =>
            setState(() => _selectedScheduleDate = ScheduleEntry.dateOnly(date)),
        onOpenCard: _openCardById,
        onCreateEntry: () => _createOrEditSchedule(date: _selectedScheduleDate),
        onEditEntry: (entry) => _createOrEditSchedule(entry: entry),
        onFloat: embedded ? null : () => _openFloatingWidget('schedule'),
        onDetach: embedded || !_detachedBridge.supportedPlatform
            ? null
            : () => _detachNativeWidget('schedule'),
      ),
    );
    return embedded ? card : componentInteractions('schedule', card);
  }

  Widget quickCapture() =>
      componentInteractions('quick-capture', quickCaptureBody());
  Widget quickCaptureBody() {
    final s = WorkbenchStrings.of(context);
    return Glass(
      componentId: 'quick-capture',
      p: p,
      radius: 18,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.edit_note_rounded, color: p.accent, size: 17),
                const SizedBox(width: 6),
                Text(
                  s.quickCaptureTitle,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.quickCaptureSubtitle,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: p.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: quickNote,
                    onSubmitted: (_) => saveQuickNote(),
                    style: TextStyle(fontSize: 12, color: p.ink),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: p.surface.withValues(alpha: p.dark ? 0.25 : 0.45),
                      hintText: l.mainQuickHint,
                      hintStyle: TextStyle(fontSize: 11, color: p.muted),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: l.mainCaptureIdea,
                  child: InkWell(
                    borderRadius: p.borderRadius(11),
                    onTap: saveQuickNote,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: p.borderRadius(11),
                        boxShadow: [
                          BoxShadow(
                            color: p.accent.withValues(
                              alpha: p.dark ? 0.30 : 0.24,
                            ),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.arrow_upward_rounded,
                        size: 17,
                        color: p.onAccent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> saveQuickNote() async {
    final text = quickNote.text.trim();
    if (text.isEmpty) return;
    if (widget.workbench != null) {
      final result = await pluginChange(
        PluginAction.create,
        Idea(
          text,
          '从一个小小的念头开始。',
          section == WorkbenchPage.projects
              ? '进行中'
              : section == WorkbenchPage.laboratory
              ? '实验'
              : '灵感',
          Icons.auto_awesome_outlined,
          const Color(0xFF9D87D4),
          favorite: section == WorkbenchPage.favorites,
        ),
      );
      if (result != null && mounted) {
        setState(() {
          quickNote.clear();
          filter = GeneralFilter.all;
          query = '';
          search.clear();
        });
      }
      return;
    }
    setState(() {
      ideas.insert(
        0,
        Idea(
          text,
          '从一个小小的念头开始。',
          section == WorkbenchPage.projects
              ? '进行中'
              : section == WorkbenchPage.laboratory
              ? '实验'
              : '灵感',
          Icons.auto_awesome_outlined,
          const Color(0xFF9D87D4),
          favorite: section == WorkbenchPage.favorites,
        ),
      );
      quickNote.clear();
      filter = GeneralFilter.all;
      query = '';
      search.clear();
    });
    persist();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l.mainIdeaSaved), duration: Duration(seconds: 2)),
    );
  }

  void updateSurfaces(SurfaceSettings value) => widget.onSurfaces?.call(value);

  Widget materialSlider(
    String key,
    String title,
    double value,
    double max,
    ValueChanged<double> onChanged, {
    bool enabled = true,
  }) => Column(
    children: [
      Row(
        children: [
          Text(title, style: TextStyle(fontSize: 10, color: p.muted)),
          const Spacer(),
          Text(
            '${(value / max * 100).round()}%',
            style: TextStyle(fontSize: 11, color: p.accent),
          ),
        ],
      ),
      AnimatedSliderStyle(
        palette: p,
        flatThumbRadius: 6,
        flatTrackHeight: 3,
        child: Slider(
          key: ValueKey(key),
          value: value,
          min: 0,
          max: max,
          divisions: 100,
          onChanged: enabled ? onChanged : null,
          onChangeEnd: (_) => widget.onAppearanceCommit(),
        ),
      ),
    ],
  );

  Future<void> chooseSurfaceColor(bool canvas) async {
    if (p.overridesMaterials || (!canvas && p.uiTheme != null)) return;
    final before = p.surfaces;
    final chosen = await showStudioDialog<Color>(
      context: context,
      completeAfterTransition: true,
      builder: (_) => ColorCompassDialog(
        title: canvas ? l.mainCanvasCompass : l.mainComponentCompass,
        canEdit: (palette) =>
            !palette.overridesMaterials && (canvas || palette.uiTheme == null),
        initial:
            (canvas ? before.canvasColor : before.componentColor) ?? p.surface,
        onChanged: (color) => updateSurfaces(
          canvas
              ? before.copyWith(canvasColor: color)
              : before.copyWith(componentColor: color),
        ),
      ),
    );
    if (!mounted) return;
    final selected = !p.overridesMaterials && (canvas || p.uiTheme == null)
        ? chosen
        : null;
    updateSurfaces(
      selected == null
          ? before
          : canvas
          ? before.copyWith(canvasColor: selected)
          : before.copyWith(componentColor: selected),
    );
    if (selected != null) widget.onAppearanceCommit();
  }

  Widget surfaceColorButton(bool canvas) => OutlinedButton.icon(
    key: ValueKey(canvas ? 'canvas-color' : 'component-color'),
    onPressed: () => chooseSurfaceColor(canvas),
    icon: Icon(Icons.palette_outlined, size: 16, color: p.accent),
    label: Text(l.mainCustomCompass, style: TextStyle(fontSize: 11)),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(38),
      side: BorderSide(color: p.line),
      shape: RoundedRectangleBorder(borderRadius: p.borderRadius(11)),
    ),
  );

  Widget transparentMaterialSettings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 12),
      materialSlider(
        'canvas-blur',
        l.mainFrostEffect,
        p.surfaces.canvasBlur,
        40,
        (value) => updateSurfaces(p.surfaces.copyWith(canvasBlur: value)),
        enabled: isWindowsDesktop,
      ),
      materialSlider(
        'canvas-opacity',
        l.mainTintOpacity,
        p.surfaces.canvasOpacity,
        1,
        (value) => updateSurfaces(p.surfaces.copyWith(canvasOpacity: value)),
      ),
      surfaceColorButton(true),
      if (!isWindowsDesktop)
        Text(
          l.mainWindowsFrostOnly,
          style: TextStyle(fontSize: 10, color: p.muted),
        ),
    ],
  );

  Widget cornerTipSurface({required Widget child}) =>
      p.surfaces.resolveComponent('corner-tips')?.enabled == true
      ? Glass(
          componentId: 'corner-tips',
          p: p,
          radius: 16,
          child: Padding(padding: const EdgeInsets.all(14), child: child),
        )
      : Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.accent.withValues(alpha: .065),
            borderRadius: p.borderRadius(16),
          ),
          child: child,
        );

  Widget componentMaterialSettings() => OutlinedButton.icon(
    key: const ValueKey('component-settings'),
    onPressed: () => settingsNavigator.currentState!.push(
      CanvasSettingsRoute<void>(
        builder: (_) => ComponentMaterialListPage(
          palette: p,
          entries: componentEntries,
          onChanged: (value) {
            if (!mounted) return;
            updateSurfaces(value);
            widget.onAppearanceCommit();
          },
        ),
      ),
    ),
    icon: Icon(Icons.tune_rounded, size: 16, color: p.accent),
    label: Text(l.mainComponentSettings, style: TextStyle(fontSize: 11)),
    style: OutlinedButton.styleFrom(
      splashFactory: NoSplash.splashFactory,
      minimumSize: const Size.fromHeight(38),
      side: BorderSide(color: p.line),
      shape: RoundedRectangleBorder(borderRadius: p.borderRadius(11)),
    ),
  );

  Map<String, String> get componentEntries => {
    'navigation': l.mainComponentNavigation,
    'corner-tips': Localizations.localeOf(context).languageCode == 'zh'
        ? '侧栏提示'
        : 'Sidebar tips',
    'search': l.mainComponentSearch,
    'hero': l.mainComponentHero,
    'quick-capture': l.mainComponentQuickCapture,
    'timer': WorkbenchStrings.of(context).timerTitle,
    'schedule': WorkbenchStrings.of(context).scheduleTitle,
    'countdown': WorkbenchStrings.of(context).countdownTitle,
    'automation': WorkbenchStrings.of(context).automationTitle,
    'appearance': l.mainAppearance,
    'plugin-settings': l.mainPluginSettings,
    if (widget.workbench is ExternalPluginControl) ...{
      'io:permissions': l.pluginsIoTitle,
      'io:ServiceManager': l.mainServiceSettings,
      'io:ServiceRunManager': l.mainServiceRunSettings,
      'io:HttpTaskManager': l.mainHttpSettings,
      'io:MutationExecutionManager': l.pluginsFileMutationTitle,
      'io:MutationRecoveryManager': l.pluginsMutationTitle,
      'io:CredentialManager': l.mainCredentialSettings,
      'io:EndpointManager': l.mainEndpointSettings,
    },
    if (widget.workbench is WorkbenchPluginControl)
      'plugin-tools': l.mainWorkbenchPlugin,
    if (widget.workbench is ExternalPluginControl)
      'plugin-library': l.mainExtensionPlugins,
    if (widget.workbench is WorkbenchProtectionBackup)
      'protection-backup': l.mainContentProtection,
    'daily': l.mainDaily,
    'music': l.mainMusic,
    'footer': l.mainComponentFooter,
    'empty': l.mainComponentEmpty,
    for (final page in WorkbenchPage.values.where(
      (p) => p != WorkbenchPage.overview,
    ))
      WorkbenchV1.summaryComponentId(page): l.mainPageSummary(
        workbenchLabels.page(page),
      ),
    for (final idea in ideas) 'card:${idea.id}': displayTitle(idea),
  };

  Future<void> openComponentSettings(String id, String title) async {
    if (p.overridesMaterials && !TipPreferences.componentIds.contains(id)) {
      return;
    }
    final result = await settingsNavigator.currentState!
        .push<ComponentMaterial>(
          CanvasSettingsRoute<ComponentMaterial>(
            builder: (_) => ComponentMaterialPage(
              palette: p,
              id: id,
              title: title,
              entries: componentEntries,
              initial:
                  p.surfaces.components[id] ??
                  ComponentMaterial(
                    blur: p.surfaces.componentCustom
                        ? p.surfaces.componentBlur
                        : p.clear
                        ? 1
                        : p.liquid
                        ? 6
                        : 22,
                    opacity: p.surfaces.componentCustom
                        ? p.surfaces.componentOpacity
                        : p.clear
                        ? .10
                        : p.liquid
                        ? .18
                        : p.frostedOpacity,
                    color: p.surfaces.componentColor,
                  ),
            ),
          ),
        );
    if (!mounted || result == null || p.overridesMaterials) return;
    updateSurfaces(
      p.surfaces.copyWith(components: {...p.surfaces.components, id: result}),
    );
    widget.onAppearanceCommit();
  }

  Widget cardInteractions(
    Idea idea,
    Widget child, {
    Key? key,
    double radius = 20,
  }) => ComponentContextMenu(
        key: key,
        actions: () => [
          ComponentMenuAction(
            label: l.mainView,
            icon: Icons.open_in_new,
            onSelected: () => openIdea(idea),
          ),
          ...extraCardActions(idea),
          ComponentMenuAction(
            label: WorkbenchStrings.of(context).scheduleActionLinkCard,
            icon: Icons.event_available_outlined,
            onSelected: () => _createOrEditSchedule(
              date: _selectedScheduleDate,
              linkedCardId: idea.id,
              suggestedTitle: displayTitle(idea),
            ),
          ),
          ComponentMenuAction(
            label: WorkbenchStrings.of(context).timerFocusAction,
            icon: Icons.timer_outlined,
            onSelected: () {
              final timer = TimerScope.of(context);
              timer?.bindCard(idea.id, label: displayTitle(idea));
              timer?.start();
              _openFloatingWidget('timer');
            },
          ),
          ComponentMenuAction(
            label: idea.favorite
                ? l.mainUnfavoriteTooltip(displayTitle(idea))
                : l.mainFavoriteTooltip(displayTitle(idea)),
            icon: idea.favorite
                ? Icons.bookmark_remove_outlined
                : Icons.bookmark_add_outlined,
            isEnabled: () => canChangeCard(idea),
            onSelected: () {
              if (widget.workbench != null) {
                pluginChange(PluginAction.favorite, idea, flag: !idea.favorite);
              } else {
                refreshPage(() => idea.favorite = !idea.favorite);
                persist();
              }
            },
          ),
          if (!p.overridesMaterials)
            ComponentMenuAction(
              label: l.mainComponentSettings,
              icon: Icons.tune,
              enabled: widget.workbench == null || widget.workbench!.writable,
              onSelected: () =>
                  openComponentSettings('card:${idea.id}', displayTitle(idea)),
            ),
        ],
        child: SurfaceInteraction(
          borderRadius: p.componentBorderRadius(
            radius,
            componentId: 'card:${idea.id}',
          ),
          child: child,
        ),
      );

  Future<void> openPluginSettings() async {
    if (!_hasPluginSettings) return;
    final controllers = <UiPluginController?>[
      ThemePluginScope.of(context),
      LayoutPluginScope.of(context),
      EffectPluginScope.of(context),
    ];
    final backend = widget.workbench;
    if (backend == null) return;
    await settingsNavigator.currentState!.push<void>(
      CanvasSettingsRoute<void>(
        builder: (_) => PluginSettingsPage(
          backend: backend,
          openCodexCard: canUseCodexCards
              ? () {
                  settingsNavigator.currentState!.pop();
                  openCodexCard();
                }
              : null,
          onChanged: () {
            unawaited(UiPluginController.refreshAll(controllers));
            if (mounted) setState(() => _queries.invalidate());
          },
        ),
      ),
    );
    await UiPluginController.refreshAll(controllers);
    // Successful plugin mutations invalidate through onChanged above. Merely
    // opening and closing settings must not clear the current query.
  }

  Widget readOnlyNotice() => Glass(
    p: p,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Text(
            widget.pluginManagementAvailable
                ? l.mainReadOnlySettings
                : l.mainDraftHandoffRecoveryReadOnly,
            style: TextStyle(color: p.ink, height: 1.5),
          ),
          if (widget.pluginManagementAvailable)
            TextButton.icon(
              key: const ValueKey('readonly-plugin-settings'),
              style: TextButton.styleFrom(splashFactory: NoSplash.splashFactory),
              onPressed: openPluginSettings,
              icon: const Icon(Icons.extension_outlined),
              label: Text(l.mainPluginSettings),
            ),
        ],
      ),
    ),
  );

  Widget appearance({bool showExpand = false}) {
    final backend = widget.workbench;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        appearanceControls(showExpand: showExpand),
        if (widget.pluginManagementAvailable &&
            (backend is WorkbenchPluginControl ||
                backend is ExternalPluginControl ||
                backend is WorkbenchProtectionBackup)) ...[
          const SizedBox(height: 20),
          Glass(
            p: p,
            componentId: 'plugin-settings',
            child: SettingsNavigationFeedback(
              child: ListTile(
                key: const ValueKey('plugin-settings-open'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                leading: Icon(Icons.extension_outlined, color: p.accent),
                title: Text(
                  l.mainPluginSettings,
                  style: TextStyle(color: p.ink),
                ),
                subtitle: Text(
                  l.mainPluginSettingsSummary,
                  style: TextStyle(color: p.muted),
                ),
                trailing: Icon(Icons.chevron_right, color: p.muted),
                onTap: openPluginSettings,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget languagePicker() {
    final locale = _UiLocaleScope.of(context);
    if (locale == null) return const SizedBox.shrink();
    return DropdownButtonFormField<String>(
      key: const ValueKey('language-picker'),
      initialValue: locale.value,
      isExpanded: true,
      decoration: InputDecoration(labelText: l.mainLanguage),
      items: [
        DropdownMenuItem(value: 'system', child: Text(l.mainLanguageSystem)),
        for (final entry in L10n.nativeNames.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: (value) {
        if (value != null) locale.onChanged(value);
      },
    );
  }

  Widget appearanceControls({required bool showExpand}) => Glass(
    componentId: 'appearance',
    p: p,
    radius: 22,
    child: Padding(
      padding: const EdgeInsets.all(19),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            key: const ValueKey('appearance-heading'),
            children: [
              SizedBox.square(
                dimension: 40,
                child: Center(
                  child: Icon(
                    Icons.tune_rounded,
                    key: const ValueKey('appearance-heading-icon'),
                    size: 16,
                    color: p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.mainAppearance,
                  key: const ValueKey('appearance-heading-title'),
                  textAlign: TextAlign.start,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 100),
                child: Text(
                  l.mainMakeYours,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 7,
                    letterSpacing: 1,
                    color: p.muted,
                  ),
                ),
              ),
              if (showExpand)
                IconButton(
                  key: const ValueKey('settings-expand'),
                  tooltip: l.mainExpandSettings,
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(40),
                    minimumSize: const Size.square(40),
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.standard,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => compactSettingsOpen = true);
                  },
                  icon: Icon(Icons.open_in_full, size: 16, color: p.muted),
                ),
            ],
          ),
          const SizedBox(height: 23),
          VisualStylePicker(
            palette: p,
            onChanged: (style) {
              updateSurfaces(p.surfaces.copyWith(visualStyle: style));
              widget.onAppearanceCommit();
            },
          ),
          if (p.visualStyle.supportsDepth) ...[
            const SizedBox(height: 16),
            StyleDepthSlider(
              key: const ValueKey('style-depth'),
              palette: p,
              value: p.surfaces.styleDepth,
              onChanged: (v) =>
                  updateSurfaces(p.surfaces.copyWith(styleDepth: v)),
              onChangeEnd: (_) => widget.onAppearanceCommit(),
              onReset: () {
                updateSurfaces(p.surfaces.copyWith(styleDepth: 1));
                widget.onAppearanceCommit();
              },
            ),
          ],
          UiPluginStudioSection(palette: p),
          const SizedBox(height: 16),
          languagePicker(),
          const SizedBox(height: 12),
          ListTile(
            key: const ValueKey('font-settings'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.font_download_outlined, color: p.ink),
            title: Text(l.mainFontSettings, style: TextStyle(color: p.ink)),
            trailing: Icon(Icons.chevron_right, color: p.muted),
            onTap: () => settingsNavigator.currentState!.push(
              CanvasSettingsRoute<void>(
                builder: (_) => const FontSettingsPage(),
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (!p.overridesMaterials) ...[
            label(l.mainGlassTexture),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: modeOption(
                    GlassMode.frosted,
                    l.mainFrosted,
                    Icons.blur_on_rounded,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: modeOption(
                    GlassMode.clear,
                    l.mainCrystal,
                    Icons.water_drop_outlined,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: modeOption(
                    GlassMode.liquid,
                    l.mainLiquidGlass,
                    Icons.lens_blur,
                  ),
                ),
              ],
            ),
            SoftSize(
              duration: motionDuration(context, 220),
              alignment: Alignment.topCenter,
              child: Column(
                children: [
                  if (p.mode == GlassMode.frosted) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.mainFrostOpacity,
                            style: TextStyle(fontSize: 10, color: p.muted),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${(p.frostedOpacity * 100).round()}%',
                          style: TextStyle(fontSize: 11, color: p.accent),
                        ),
                      ],
                    ),
                    AnimatedSliderStyle(
                      palette: p,
                      flatThumbRadius: 6,
                      flatTrackHeight: 3,
                      overlayRadius: 12,
                      child: Slider(
                        key: const ValueKey('frosted-opacity'),
                        min: .2,
                        max: 1,
                        divisions: 80,
                        value: p.frostedOpacity,
                        label: '${(p.frostedOpacity * 100).round()}%',
                        onChanged: widget.onOpacity,
                        onChangeEnd: (_) => widget.onAppearanceCommit(),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            l.mainLightOpacity,
                            style: TextStyle(fontSize: 9, color: p.muted),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            l.mainSolidOpacity,
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 9, color: p.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            componentMaterialSettings(),
            const SizedBox(height: 14),
            SizedBox(
              height: 108,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: p.borderRadius(14),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: p.dark
                                ? [
                                    p.themeTint(const Color(0xFF424260), .6),
                                    p.themeTint(const Color(0xFF736381), .6),
                                    p.themeTint(const Color(0xFF343E45), .6),
                                  ]
                                : [
                                    p.themeTint(const Color(0xFFD9E5DB), .6),
                                    p.themeTint(const Color(0xFFD6C3E5), .6),
                                    p.themeTint(const Color(0xFFEDDED6), .6),
                                  ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      top: 13,
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: p.themeTint(const Color(0xFFA18AC7), .6),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 24,
                      bottom: -10,
                      child: Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color: p.themeTint(const Color(0xFFDBC1A6), .6),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    Center(
                      child: SizedBox(
                        width: 140,
                        height: 68,
                        child: Glass(
                          p: p,
                          radius: 13,
                          useBackdropGroup: false,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  p.clear
                                      ? Icons.water_drop_outlined
                                      : Icons.blur_on_rounded,
                                  color: p.ink,
                                  size: 19,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  p.liquid
                                      ? l.mainLiquidGlass
                                      : p.clear
                                      ? l.mainCrystal
                                      : l.mainFrosted,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: p.ink,
                                    letterSpacing: .4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              p.liquid
                  ? l.mainLiquidDetail
                  : p.clear
                  ? l.mainCrystalDetail
                  : l.mainFrostDetail,
              style: TextStyle(fontSize: 9, color: p.muted),
            ),
          ],
          if (p.overridesMaterials) componentMaterialSettings(),
          const SizedBox(height: 22),
          label(l.mainThemeTone),
          const SizedBox(height: 12),
          Row(
            children: StudioTheme.values
                .where(
                  (theme) => p.uiTheme == null || theme != StudioTheme.custom,
                )
                .map((theme) => Expanded(child: themeOption(theme)))
                .toList(),
          ),
          const SizedBox(height: 12),
          if (p.uiTheme == null) ...[
            OutlinedButton.icon(
              key: const ValueKey('theme-color-compass'),
              onPressed: chooseThemeColor,
              icon: Icon(Icons.palette_outlined, color: p.accent, size: 16),
              label: Text(l.mainThemeCompass, style: TextStyle(fontSize: 11)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(38),
                side: BorderSide(color: p.line),
                shape: RoundedRectangleBorder(borderRadius: p.borderRadius(11)),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    p.themeColor == null
                        ? l.mainDefaultGlobalColor
                        : l.mainGlobalColor(
                            '#${p.themeColor!.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                          ),
                    style: TextStyle(color: p.muted, fontSize: 10),
                  ),
                ),
                Flexible(
                  child: TextButton(
                    key: const ValueKey('theme-color-reset'),
                    onPressed: p.themeColor == null
                        ? null
                        : () {
                            widget.onThemeColor(null);
                            widget.onAppearanceCommit();
                          },
                    child: Text(l.mainRestoreDefault),
                  ),
                ),
              ],
            ),
          ],
          if (p.isCustom && p.uiTheme == null) ...[
            const SizedBox(height: 12),
            TextButton(
              key: const ValueKey('custom-tone-toggle'),
              onPressed: () => setState(() => showCustomTone = !showCustomTone),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      showCustomTone
                          ? l.mainHideCustomTone
                          : l.mainAdjustCustomTone,
                    ),
                  ),
                  AnimatedRotation(
                    turns: showCustomTone ? .5 : 0,
                    duration: motionDuration(context, 200),
                    child: const Icon(Icons.expand_more, size: 18),
                  ),
                ],
              ),
            ),
            SoftSize(
              duration: motionDuration(context, 220),
              child: showCustomTone
                  ? Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: label(l.mainThemeGrayscale)),
                            label('${(p.grayscale * 100).round()}%'),
                          ],
                        ),
                        AnimatedSliderStyle(
                          palette: p,
                          child: Slider(
                            key: const ValueKey('theme-grayscale'),
                            value: p.grayscale,
                            divisions: 100,
                            label: '${(p.grayscale * 100).round()}%',
                            onChanged: widget.onGrayscale,
                            onChangeEnd: (_) => widget.onAppearanceCommit(),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            label(l.mainOriginalColors),
                            label(l.mainMonochrome),
                          ],
                        ),
                        Divider(height: 28, color: p.line),
                        Row(
                          children: [
                            Expanded(child: label(l.mainCustomLightness)),
                            label('${(p.lightness * 100).round()}%'),
                          ],
                        ),
                        AnimatedSliderStyle(
                          palette: p,
                          child: Slider(
                            key: const ValueKey('theme-lightness'),
                            value: p.lightness,
                            divisions: 100,
                            label: '${(p.lightness * 100).round()}%',
                            onChanged: widget.onLightness,
                            onChangeEnd: (_) => widget.onAppearanceCommit(),
                          ),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            label(l.mainDeepBlack),
                            label(l.mainBrightWhite),
                          ],
                        ),
                      ],
                    )
                  : const SizedBox.shrink(),
            ),
          ],
          if (!p.overridesMaterials) ...[
            Divider(height: 28, color: p.line),
            Row(
              children: [
                Expanded(child: label(l.mainCornerRadius)),
                label('${p.cornerRadius.round()} / 32'),
              ],
            ),
            AnimatedSliderStyle(
              palette: p,
              child: Slider(
                key: const ValueKey('corner-radius'),
                value: p.cornerRadius,
                min: 0,
                max: 32,
                divisions: 32,
                label: '${p.cornerRadius.round()}',
                onChanged: widget.onRadius,
                onChangeEnd: (_) => widget.onAppearanceCommit(),
              ),
            ),
            Text(
              l.mainSquareCorners,
              style: TextStyle(fontSize: 9, color: p.muted),
            ),
          ],
          if (widget.desktopCaption) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: label(l.mainWindowRadius)),
                label('${p.windowRadius.round()} / 32'),
              ],
            ),
            AnimatedSliderStyle(
              palette: p,
              child: Slider(
                key: const ValueKey('window-radius'),
                value: p.windowRadius,
                max: 32,
                divisions: 32,
                label: '${p.windowRadius.round()}',
                onChanged: widget.onWindowRadius,
                onChangeEnd: (_) => widget.onAppearanceCommit(),
              ),
            ),
            Text(
              l.mainWindowRadiusDetail,
              style: TextStyle(fontSize: 9, color: p.muted),
            ),
          ],
          if (!p.overridesMaterials) ...[
            Divider(height: 24, color: p.line),
            label(l.mainBackgroundCanvas),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (_, constraints) => Wrap(
                spacing: 12,
                runSpacing: 12,
                children: BackgroundMode.values
                    .map(
                      (mode) => SizedBox(
                        width: (constraints.maxWidth - 12) / 2,
                        child: backgroundOption(mode),
                      ),
                    )
                    .toList(),
              ),
            ),
            NeumorphicSwitchListTile(
              palette: p,
              key: const ValueKey('canvas-liquid-toggle'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.mainLiquidEffect, style: TextStyle(fontSize: 12)),
              subtitle: Text(
                l.mainLiquidAllCanvases,
                style: TextStyle(fontSize: 10),
              ),
              value: p.liquidCanvas,
              onChanged: widget.onLiquidCanvas,
            ),
            SoftSize(
              duration: motionDuration(context, 240),
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: motionDuration(context, 220),
                child: Column(
                  key: ValueKey(p.backdrop),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (p.backdrop == BackgroundMode.transparent)
                      transparentMaterialSettings(),
                    if (p.backdrop == BackgroundMode.solid) ...[
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: List.generate(
                          4,
                          (index) => Tooltip(
                            message: [
                              l.mainFollowTheme,
                              l.mainLavender,
                              l.mainSage,
                              l.mainWarmSand,
                            ][index],
                            child: InkWell(
                              key: ValueKey('tint-$index'),
                              onTap: () => widget.onTint(index),
                              borderRadius: p.borderRadius(20),
                              child: AnimatedContainer(
                                duration: motionDuration(context, 220),
                                curve: Curves.easeOutCubic,
                                width: 28,
                                height: 28,
                                transform: Matrix4.diagonal3Values(
                                  p.customColor == null && p.solidTint == index
                                      ? 1.08
                                      : 1.0,
                                  p.customColor == null && p.solidTint == index
                                      ? 1.08
                                      : 1.0,
                                  1.0,
                                ),
                                transformAlignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Palette(
                                    p.theme,
                                    p.mode,
                                    p.backdrop,
                                    index,
                                  ).solidColor,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color:
                                        p.customColor == null &&
                                            p.solidTint == index
                                        ? p.accent
                                        : p.line,
                                    width:
                                        p.customColor == null &&
                                            p.solidTint == index
                                        ? 2.0
                                        : 1.5,
                                  ),
                                ),
                                child:
                                    p.customColor == null &&
                                        p.solidTint == index
                                    ? Icon(Icons.check, size: 13, color: p.ink)
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        key: const ValueKey('custom-color'),
                        onPressed: chooseColor,
                        icon: Icon(
                          Icons.palette_outlined,
                          size: 16,
                          color: p.accent,
                        ),
                        label: Text(
                          p.customColor == null
                              ? l.mainCustomCompass
                              : '#${p.customColor!.toARGB32().toRadixString(16).substring(2).toUpperCase()}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(38),
                          side: BorderSide(color: p.line),
                          shape: RoundedRectangleBorder(
                            borderRadius: p.borderRadius(11),
                          ),
                        ),
                      ),
                    ],
                    if (p.backdrop == BackgroundMode.texture) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          OutlinedButton.icon(
                            key: const ValueKey('texture-file'),
                            onPressed: importing ? null : () => chooseTexture(),
                            icon: const Icon(
                              Icons.upload_file_outlined,
                              size: 15,
                            ),
                            label: Text(
                              l.mainLocalMedia,
                              style: TextStyle(fontSize: 10),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('texture-link'),
                            onPressed: importing
                                ? null
                                : () => chooseTexture(online: true),
                            icon: const Icon(Icons.link, size: 15),
                            label: Text(
                              l.mainOnlineMedia,
                              style: TextStyle(fontSize: 10),
                            ),
                          ),
                        ],
                      ),
                      if (importing)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: LinearProgressIndicator(minHeight: 2),
                        ),
                      if (p.texture != null) ...[
                        const SizedBox(height: 10),
                        if (p.texture!.kind == TextureKind.video)
                          Row(
                            children: [
                              Expanded(child: label(l.mainBackgroundSound)),
                              NeumorphicSwitch(
                                palette: p,
                                key: const ValueKey('background-audio'),
                                value: backgroundSound,
                                onChanged: setBackgroundSound,
                              ),
                            ],
                          ),
                        Text(
                          p.texture!.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10, color: p.ink),
                        ),
                        Row(
                          children: [
                            if (p.texture!.kind != TextureKind.image)
                              TextButton.icon(
                                key: const ValueKey('media-play'),
                                onPressed: () =>
                                    widget.onPlaying(!p.mediaPlaying),
                                icon: SoftSwap(
                                  child: Icon(
                                    p.mediaPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    key: ValueKey(p.mediaPlaying),
                                    size: 16,
                                  ),
                                ),
                                label: Text(
                                  p.mediaPlaying ? l.mainPause : l.mainPlay,
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                            Expanded(
                              child: TextButton(
                                onPressed: () {
                                  setState(() => mediaError = null);
                                  widget.onTexture(null);
                                },
                                child: Text(
                                  l.mainBuiltinTexture,
                                  style: TextStyle(fontSize: 10),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else
                        Text(
                          l.mainMediaLimits,
                          style: TextStyle(fontSize: 9, color: p.muted),
                        ),
                      if (mediaError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            mediaError!,
                            style: TextStyle(
                              fontSize: 10,
                              color: Theme.of(context).colorScheme.error,
                              height: 1.6,
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(switch (p.backdrop) {
              BackgroundMode.ambient => l.mainAmbientDetail,
              BackgroundMode.solid => l.mainSolidDetail,
              BackgroundMode.texture => l.mainTextureDetail,
              BackgroundMode.transparent =>
                !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                    ? l.mainOpaqueFallback
                    : l.mainTransparentDetail,
            }, style: TextStyle(fontSize: 9, color: p.muted, height: 1.6)),
            const SizedBox(height: 13),
            Row(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 12,
                  color: p.accent,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l.mainAutosaveNotice,
                    style: TextStyle(fontSize: 9, color: p.muted),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );

  Widget label(String text) =>
      Text(text, style: TextStyle(fontSize: 10, color: p.muted));

  Widget backgroundOption(BackgroundMode mode) {
    final (title, icon) = switch (mode) {
      BackgroundMode.ambient => (l.mainDefaultCanvas, Icons.gradient_rounded),
      BackgroundMode.solid => (l.mainSolidCanvas, Icons.circle_outlined),
      BackgroundMode.texture => (l.mainTextureCanvas, Icons.grain_rounded),
      BackgroundMode.transparent => (
        l.mainTransparentCanvas,
        Icons.layers_clear_outlined,
      ),
    };
    final selected = p.backdrop == mode;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: ValueKey('background-${mode.name}'),
        onTap: () => widget.onBackground(mode),
        borderRadius: p.borderRadius(10),
        child: NeumorphicSurface(
          palette: p,
          depth: selected ? -0.9 : .6,
          borderRadius: p.borderRadius(10),
          child: AnimatedContainer(
            duration: motionDuration(context, 200),
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? p.accent.withValues(alpha: .14)
                  : Colors.transparent,
              borderRadius: p.borderRadius(10),
              border: Border.all(
                color: selected ? p.accent.withValues(alpha: .5) : p.line,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 14, color: selected ? p.accent : p.muted),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10,
                      color: selected ? p.accent : p.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget modeOption(GlassMode mode, String title, IconData icon) {
    final selected = p.mode == mode;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: ValueKey('mode-${mode.name}'),
        onTap: () => widget.onMode(mode),
        borderRadius: p.borderRadius(10),
        child: NeumorphicSurface(
          palette: p,
          depth: selected ? -0.9 : .6,
          borderRadius: p.borderRadius(10),
          child: AnimatedContainer(
            duration: motionDuration(context, 220),
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 8),
            decoration: BoxDecoration(
              color: selected
                  ? p.accent.withValues(alpha: .14)
                  : p.surface.withValues(alpha: .12),
              border: Border.all(
                color: selected ? p.accent.withValues(alpha: .5) : p.line,
              ),
              borderRadius: p.borderRadius(10),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 15, color: selected ? p.accent : p.muted),
                const SizedBox(height: 5),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: selected ? p.accent : p.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget themeOption(StudioTheme theme) {
    final selected = p.uiTheme == null
        ? p.theme == theme
        : (p.dark ? StudioTheme.dark : StudioTheme.white) == theme;
    final color = switch (theme) {
      StudioTheme.white => const Color(0xFFFAFAFC),
      StudioTheme.custom => const Color(0xFFCFD1DA),
      StudioTheme.dark => const Color(0xFF302E3E),
    };
    final title = switch (theme) {
      StudioTheme.white => l.mainWhiteTheme,
      StudioTheme.custom => l.mainCustomTheme,
      StudioTheme.dark => l.mainDarkTheme,
    };
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        key: ValueKey('theme-${theme.name}'),
        onTap: () {
          setState(() => showCustomTone = false);
          widget.onTheme(theme);
        },
        borderRadius: p.borderRadius(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              NeumorphicSurface(
                palette: p,
                depth: selected ? -1 : .65,
                borderRadius: BorderRadius.circular(24),
                child: AnimatedContainer(
                  duration: motionDuration(context, 220),
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? p.accent : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0x22888899)),
                    ),
                    child: SoftSwap(
                      child: selected
                          ? Icon(
                              Icons.check,
                              key: const ValueKey('checked'),
                              size: 15,
                              color: theme == StudioTheme.dark
                                  ? Colors.white
                                  : const Color(0xFF746095),
                            )
                          : const SizedBox(
                              key: ValueKey('unchecked'),
                              width: 15,
                              height: 15,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                title,
                style: TextStyle(
                  fontSize: 10,
                  color: selected ? p.accent : p.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget scratchpad() => componentInteractions('daily', scratchpadBody());
  Widget scratchpadBody() {
    final items = dailyTipItems;
    final doneCount = items.where((item) => completed.contains(item.id)).length;
    final progress = items.isEmpty ? 0.0 : doneCount / items.length;
    return Glass(
      componentId: 'daily',
      p: p,
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bolt_outlined, color: p.accent, size: 17),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    l.mainDaily,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                ),
                Text(
                  '$doneCount/${items.length}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: p.accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: p.borderRadius(4),
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: progress),
                duration: workbenchDuration(context, WorkbenchDurations.medium),
                curve: WorkbenchCurves.springOut,
                builder: (context, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 4,
                  backgroundColor: p.line,
                  color: p.accent,
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final item in items)
              LittleTask(
                key: ValueKey('daily-task:${item.id}'),
                title: item.text,
                canChange: () =>
                    mounted &&
                    menuWritable &&
                    dailyTipItems.any((current) => current.id == item.id),
                done: completed.contains(item.id),
                onChanged: (done) => setDailyTipCompletion(item.id, done),
              ),
            const SizedBox(height: 8),
            Text(
              TipPreferencesScope.maybeOf(
                    context,
                  )?.dailyCaption(l.mainSlowProgress) ??
                  l.mainSlowProgress,
              style: TextStyle(fontSize: 9, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }

  bool _acceptEditorResult(Idea result, WorkbenchBackend? backend) {
    if (!mounted || !identical(widget.workbench, backend)) return false;
    final accepted = _acceptContentResult(
      result,
      remove: result.contentDeleted,
    );
    if (!accepted && backend is WorkbenchEditorSupport) {
      unawaited(_refreshAfterEditorClose(backend));
    }
    return accepted;
  }

  Future<WorkbenchEditorSession?> _openEditor(String id, bool create) async {
    final backend = widget.workbench;
    if (backend case WorkbenchEditorSupport editor) {
      return editor.openEditor(id, create: create);
    }
    return null;
  }

  WorkbenchEditorDraftRuntime? _draftRuntimeFor(WorkbenchBackend? backend) {
    return backend is WorkbenchEditorDraftRuntime
        ? backend as WorkbenchEditorDraftRuntime
        : null;
  }

  Future<EditorDraftOwner?> _retainEditorDraft(
    WorkbenchBackend? backend,
    WorkbenchEditorSession? editor, {
    Idea? idea,
    required String category,
  }) async {
    final runtime = _draftRuntimeFor(backend);
    if (runtime == null || editor == null) return null;
    EditorDraftTextValue raw(String value) => EditorDraftTextValue(
      text: value,
      selectionBase: -1,
      selectionExtent: -1,
      affinity: 1,
      directional: false,
      composingStart: -1,
      composingEnd: -1,
    );
    return runtime.createEditorDraftOwner(
      editor: editor,
      create: idea == null,
      attachments: idea?.attachments ?? const [],
      initial: EditorDraftSnapshot(
        values: EditorDraftValues(
          title: raw(idea?.title ?? ''),
          description: raw(idea?.description ?? ''),
          hypothesis: raw(idea?.hypothesis ?? ''),
          conclusion: raw(idea?.conclusion ?? ''),
          todos: raw(idea?.todos.join('\n') ?? ''),
          category: idea?.category ?? category,
          stage:
              idea?.stage ??
              (category == '进行中'
                  ? '推进中'
                  : category == '实验'
                  ? '待验证'
                  : '待整理'),
        ),
        assets: const [],
      ),
    );
  }

  Future<WorkbenchEditorSession> _openConfirmedVersionedEditor(
    WorkbenchBackend backend,
    Idea confirmed,
  ) async {
    bool current() => mounted && identical(widget.workbench, backend);
    if (!current() ||
        !backend.writable ||
        backend is! WorkbenchVersionedContent ||
        backend is! WorkbenchVersionedEditorSupport ||
        backend is! WorkbenchMixedContent ||
        confirmed.contentRevision == null ||
        confirmed.contentDeleted) {
      throw StateError('Confirmed editor is no longer available');
    }
    final record = await (backend as WorkbenchVersionedContent).versionedContent
        .read(confirmed.id);
    if (!current() ||
        record.revision != confirmed.contentRevision ||
        record.formatVersion != 2 ||
        record.deleted) {
      throw StateError('Confirmed editor baseline changed');
    }
    final view = await (backend as WorkbenchMixedContent).workspaceRecord(
      record,
    );
    if (!current() || view.contentRevision != confirmed.contentRevision) {
      throw StateError('Confirmed editor presentation changed');
    }
    final session = await (backend as WorkbenchVersionedEditorSupport)
        .openVersionedEditor(
          confirmed.id,
          expectedRevision: confirmed.contentRevision,
        );
    if (!current()) {
      await session.close();
      throw StateError('Editor workspace changed');
    }
    return VersionedWorkbenchEditorAdapter(
      session,
      view.versioned!,
      (backend as WorkbenchMixedContent).workspaceRecord,
      isCurrent: current,
      reopen: (next) => _openConfirmedVersionedEditor(backend, next),
    );
  }

  void _editorOpenError(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.mainEditorUnavailable)));
    }
  }

  Future<void> _refreshAfterEditorClose(
    WorkbenchBackend? backend, {
    bool showFailure = true,
  }) async {
    if (backend case WorkbenchEditorSupport editor) {
      try {
        for (var attempt = 0; attempt < 3; attempt++) {
          final generation = _contentGeneration;
          final current = await editor.refreshEditorContent();
          if (!mounted || !identical(widget.workbench, backend)) return;
          final currentIds = current.map((item) => item.id).toSet();
          final WorkbenchContentRevisionSource? source =
              backend is WorkbenchContentRevisionSource
              ? backend as WorkbenchContentRevisionSource
              : null;
          if (generation != _contentGeneration ||
              (source != null &&
                  source.knownContentIds().any((id) {
                    final deleted = source.knownContentDeleted(id);
                    return deleted == true
                        ? currentIds.contains(id)
                        : !currentIds.contains(id);
                  })) ||
              current.any((item) {
                final known = _knownContentRevisions[item.id];
                final latest = source?.knownContentRevision(item.id);
                final minimum =
                    latest != null && (known == null || latest > known)
                    ? latest
                    : known;
                return minimum != null &&
                    item.contentRevision != null &&
                    item.contentRevision! < minimum;
              })) {
            continue;
          }
          if (_sameContent(current)) return;
          setState(() {
            ideas
              ..clear()
              ..addAll(current);
            for (final item in current) {
              if (item.contentRevision case final version?) {
                _knownContentRevisions[item.id] = version;
              }
            }
            _contentGeneration++;
          });
          _publishCardProjection();
          return;
        }
        throw StateError('Current content changed during refresh');
      } catch (_) {
        if (showFailure && mounted && identical(widget.workbench, backend)) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l.mainEditorClosedUnknown)));
        }
      }
    }
  }

  bool _sameContent(List<Idea> current) {
    if (current.length != ideas.length) return false;
    for (var i = 0; i < current.length; i++) {
      final a = ideas[i], b = current[i];
      // Native content revisions cover tasks/assets too. Legacy backends without
      // revisions deliberately take the existing full refresh path.
      if (a.contentRevision == null ||
          a.contentRevision != b.contentRevision ||
          a.id != b.id ||
          a.contentDeleted != b.contentDeleted ||
          a.title != b.title ||
          a.description != b.description ||
          a.category != b.category ||
          a.stage != b.stage ||
          a.favorite != b.favorite ||
          a.versioned?.projectedStage != b.versioned?.projectedStage) {
        return false;
      }
    }
    return true;
  }

  Future<void> createIdea({
    DetachedIdeaDraft? initialDraft,
    CodexProposal? codexDraft,
    String? codexTitle,
  }) async {
    final backend = widget.workbench;
    final target = initialDraft?.id ?? Idea.nextId();
    WorkbenchEditorSession? editor;
    EditorDraftOwner? draftOwner;
    final category = initialDraft?.category ??
        switch (section) {
          WorkbenchPage.projects => '进行中',
          WorkbenchPage.laboratory => '实验',
          _ => '灵感',
        };
    try {
      editor = await _openEditor(target, true);
      draftOwner = await _retainEditorDraft(
        backend,
        editor,
        category: category,
      );
    } catch (error) {
      if (draftOwner == null) await editor?.close();
      _editorOpenError(error);
      return;
    }
    if (!mounted || !identical(widget.workbench, backend)) {
      if (draftOwner == null) await editor?.close();
      return;
    }
    final result = await showStudioDialog<Idea>(
      context: context,
      builder: (_) => NewIdeaDialog(
        targetId: target,
        importAttachment: widget.cardAttachmentImport,
        codexDraft: codexDraft,
        codexTitle: codexTitle,
        initialDraft: initialDraft,
        editor: editor,
        draftOwner: draftOwner,
        draftRuntime: _draftRuntimeFor(backend),
        isCurrent: () => mounted && identical(widget.workbench, backend),
        initialFavorite:
            initialDraft?.initialFavorite ?? section == WorkbenchPage.favorites,
        plugin: widget.workbench?.studio,
        initialCategory: category,
        onDetachToNative: _detachedBridge.supportedPlatform
            ? (draft, relPos) => _openNativeDetachedEditor(
                draft,
                relPos: relPos,
              )
            : null,
      ),
    );
    if (!mounted || !identical(widget.workbench, backend)) return;
    if (result == null) {
      if (editor != null) await _refreshAfterEditorClose(backend);
      return;
    }
    if (editor != null) {
      if (!_acceptEditorResult(result, backend)) return;
      setState(() {
        filter = GeneralFilter.all;
        query = '';
        search.clear();
      });
      return;
    }
    if (backend != null) {
      if (section == WorkbenchPage.favorites) result.favorite = true;
      final saved = await pluginChange(PluginAction.create, result);
      if (saved != null && mounted && identical(widget.workbench, backend)) {
        setState(() {
          filter = GeneralFilter.all;
          query = '';
          search.clear();
        });
      }
      return;
    }
    setState(() {
      ideas.insert(0, result);
      if (section == WorkbenchPage.favorites) result.favorite = true;
      filter = GeneralFilter.all;
      query = '';
      search.clear();
    });
    persist();
  }

  void _dismissDraftHandoffRoute() {
    final journal = _draftJournalRoute;
    _draftJournalRoute = null;
    if (journal != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (journal.isActive) journal.navigator?.removeRoute(journal);
      });
    }
    final route = _draftHandoffRoute;
    _draftHandoffRoute = null;
    if (route == null) return;
    // Navigation can be locked while Studio updates/disposes. Remove only our
    // owned route after this frame, never pop an unrelated new-workspace page.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  Future<void> reviewDraftHandoffRecovery() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorDraftHandoffProposalSupport) return;
    bool current() => mounted && identical(widget.workbench, backend);
    bool canWrite() => current() && backend!.writable;
    final coordinator = _draftHandoffRecovery ??= EditorDraftHandoffCoordinator(
      (backend as WorkbenchEditorDraftHandoffProposalSupport)
          .editorDraftHandoffProposals,
      isCurrent: current,
      canWrite: canWrite,
      beforeAction: (record, action) async {
        if (backend is! WorkbenchPluginControl) {
          throw StateError('Current plugin state is unavailable');
        }
        final plugin = await (backend as WorkbenchPluginControl).pluginState();
        if (!canWrite() || !plugin.writable) {
          throw StateError('Draft recovery workspace permission changed');
        }
        // Cancellation/retirement release host-owned draft state; they do not
        // require executing an installed plugin or replaying business content.
        if (action == EditorDraftHandoffAction.complete) {
          if (!plugin.enabled ||
              !plugin.approved ||
              !plugin.available ||
              backend is! WorkbenchVersionedContent) {
            throw StateError('Draft recovery source plugin is unavailable');
          }
          final source = await (backend as WorkbenchVersionedContent)
              .versionedContent
              .read(record.summary.cardId);
          if (!canWrite() ||
              source.deleted ||
              source.revision !=
                  record.proposal.handoff.request.sourceRevision) {
            throw StateError('Draft recovery source changed');
          }
        }
      },
    );
    if (identical(_draftHandoffDialogOwner, coordinator)) return;
    _draftHandoffDialogOwner = coordinator;
    final route = DialogRoute<void>(
      context: context,
      builder: (_) => EditorDraftHandoffRecoveryDialog(
        coordinator: coordinator,
        isCurrent: current,
        canWrite: canWrite,
      ),
    );
    _draftHandoffRoute = route;
    try {
      await Navigator.of(context, rootNavigator: true).push(route);
    } finally {
      if (identical(_draftHandoffRoute, route)) _draftHandoffRoute = null;
      if (identical(_draftHandoffDialogOwner, coordinator)) {
        _draftHandoffDialogOwner = null;
      }
    }
  }

  Future<void> reviewDraftJournal() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorDraftRecovery ||
        _draftJournalRoute != null) {
      return;
    }
    final runtime = backend as WorkbenchEditorDraftRecovery;
    bool current() => mounted && identical(widget.workbench, backend);
    final route = DialogRoute<EditorDraftReview>(
      context: context,
      builder: (_) => EditorDraftRecoveryDialog(
        runtime: runtime,
        isCurrent: current,
      ),
    );
    _draftJournalRoute = route;
    final review = await Navigator.of(context, rootNavigator: true).push(route);
    if (identical(_draftJournalRoute, route)) _draftJournalRoute = null;
    if (review == null || !mounted || !current()) return;
    EditorDraftOwner? retained;
    if (backend is WorkbenchEditorDraftRuntime) {
      try {
        final original = (backend as WorkbenchEditorDraftRuntime)
            .retainedEditorDraft(review.record.request.cardId);
        if (original?.session.draftId == review.record.request.draftId) {
          retained = original;
        }
      } catch (_) {
        // Inspection/export remain available when a live view cannot attach.
      }
    }
    final action = retained == null && backend is WorkbenchEditorDraftResumeSupport
        ? (backend as WorkbenchEditorDraftResumeSupport).draftResumeAction(
            review,
          )
        : null;
    final editor = DialogRoute<bool>(
      context: context,
      builder: (_) => NewIdeaDialog(
        savedDraft: review,
        recoveryRuntime: runtime,
        canResumeSavedDraft: retained != null || action != null,
        inspectSavedDraftResume: action?.inspectOnly == true,
        isCurrent: current,
      ),
    );
    _draftJournalRoute = editor;
    bool? resume;
    try {
      resume = await Navigator.of(context, rootNavigator: true).push(editor);
    } finally {
      if (identical(_draftJournalRoute, editor)) _draftJournalRoute = null;
    }
    if (resume != true || !mounted || !current()) return;
    if (retained == null && action == null) return;
    final drafts = backend as WorkbenchEditorDraftRuntime;
    try {
      final owner = retained ?? await action!.run();
      if (!mounted || !current()) return;
      if (!identical(drafts.retainedEditorDraft(owner.session.cardId), owner)) {
        throw StateError('Original live draft owner changed');
      }
      final live = DialogRoute<Idea>(
        context: context,
        builder: (_) => NewIdeaDialog(
          initialIdea: owner.baseline,
          editor: owner.editor,
          draftOwner: owner,
          draftRuntime: drafts,
          autofocusTitle: false,
          isCurrent: current,
        ),
      );
      _draftJournalRoute = live;
      final result = await Navigator.of(
        context,
        rootNavigator: true,
      ).push(live);
      if (identical(_draftJournalRoute, live)) _draftJournalRoute = null;
      if (!current()) return;
      if (result != null) _acceptEditorResult(result, backend);
      await _refreshAfterEditorClose(backend);
    } catch (error) {
      _editorOpenError(error);
    }
  }

  Future<void> reviewDraftImportRecovery() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorDraftImportSupport) return;
    bool current() => mounted && identical(widget.workbench, backend);
    final coordinator = EditorDraftImportDecisionCoordinator(
      (backend as WorkbenchEditorDraftImportSupport).editorDraftImports,
      isCurrent: current,
    );
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => EditorDraftImportRecoveryDialog(
          coordinator: coordinator,
          writable: backend!.writable,
          isCurrent: current,
        ),
      );
    } finally {
      coordinator.dispose();
    }
  }

  Future<void> reviewEditorRecovery() async {
    final backend = widget.workbench;
    if (backend is! WorkbenchEditorRecovery ||
        backend is! WorkbenchVersionedContent ||
        backend is! WorkbenchMixedContent) {
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => EditorRecoveryDialog(
        control: backend as WorkbenchEditorRecovery,
        isCurrent: () => mounted && identical(widget.workbench, backend),
        writable: backend!.writable,
        presentCurrent: (id) async {
          if (!mounted || !identical(widget.workbench, backend)) {
            throw StateError('Workspace changed');
          }
          final record = await (backend as WorkbenchVersionedContent)
              .versionedContent
              .read(id);
          final current = await (backend as WorkbenchMixedContent)
              .workspaceRecord(record);
          if (!mounted || !identical(widget.workbench, backend)) {
            throw StateError('Workspace changed');
          }
          if (!_acceptContentResult(current, remove: current.contentDeleted)) {
            throw StateError('Current view changed');
          }
        },
      ),
    );
  }

  String get _legacyImportLabel =>
      Localizations.localeOf(context).languageCode == 'zh'
      ? '复制旧卡片'
      : 'Copy legacy cards';

  Future<void> _importLegacyCards() async {
    final copy = widget.onImportLegacyCards;
    final backend = widget.workbench;
    if (copy == null || backend == null || !menuWritable) return;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_legacyImportLabel),
        content: Text(
          zh
              ? '将旧卡库中的卡片和附件复制到当前工作台。旧卡库会保留，可安全重试。'
              : 'Copy cards and their attachments into this workbench. The old library is kept so you can retry safely.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              MaterialLocalizations.of(dialogContext).cancelButtonLabel,
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(zh ? '复制' : 'Copy'),
          ),
        ],
      ),
    );
    if (confirm != true ||
        !mounted ||
        !identical(widget.workbench, backend) ||
        !menuWritable) {
      return;
    }

    _pluginBusyOwner = backend;
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(zh ? '正在复制旧卡片' : 'Copying legacy cards'),
          content: const LinearProgressIndicator(),
        ),
      ),
    );
    unawaited(Navigator.of(context, rootNavigator: true).push(route));
    String message;
    try {
      final count = await copy();
      message = switch ((zh, count)) {
        (true, 0) => '没有新的旧卡片可复制。',
        (false, 0) => 'There are no new legacy cards to copy.',
        (true, _) => '已复制 $count 张旧卡片。',
        (false, 1) => 'Copied one legacy card.',
        (false, _) => 'Copied $count legacy cards.',
      };
    } catch (error) {
      message = zh
          ? '复制中断。旧卡库仍可用，已复制的卡片会在重试时跳过。'
          : 'Copy interrupted. The old library is available and a retry skips finished cards.';
      if (error is FormatException) message = '$message ${error.message}';
    } finally {
      if (mounted && identical(widget.workbench, backend)) {
        await _refreshAfterEditorClose(backend);
      }
      if (route.isActive) route.navigator?.removeRoute(route);
      if (identical(_pluginBusyOwner, backend)) _pluginBusyOwner = null;
    }
    if (mounted && identical(widget.workbench, backend)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  bool _canUpgradeChecklist(Idea idea) {
    final backend = widget.workbench;
    return backend != null &&
        backend is WorkbenchVersionedContent &&
        backend is WorkbenchMixedContent &&
        idea.versioned == null &&
        idea.contentRevision != null &&
        !idea.contentDeleted &&
        idea.todos.isNotEmpty &&
        (idea.contentOwner == null || identical(idea.contentOwner, backend)) &&
        canChangeCard(idea);
  }

  Future<void> _upgradeChecklist(Idea idea) async {
    final backend = widget.workbench;
    if (backend == null || !_canUpgradeChecklist(idea)) return;
    final directory = widget.libraryDirectory;
    final revision = idea.contentRevision!;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    bool current() =>
        mounted &&
        identical(widget.workbench, backend) &&
        widget.libraryDirectory == directory;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(zh ? '升级任务清单' : 'Upgrade checklist'),
        content: Text(
          zh
              ? '升级后可独立编辑每个任务。同名任务的旧完成状态需要逐项确认。此升级无法撤销。'
              : 'After the upgrade, you can edit each task separately. Review completion for tasks that shared a name. This upgrade cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('confirm-upgrade-checklist'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(zh ? '升级' : 'Upgrade'),
          ),
        ],
      ),
    );
    if (confirm != true ||
        !current() ||
        !_canUpgradeChecklist(idea) ||
        idea.contentRevision != revision) {
      return;
    }

    final content = (backend as WorkbenchVersionedContent).versionedContent;
    final mixed = backend as WorkbenchMixedContent;
    final workspace = _draftRuntimeFor(backend)?.editorDraftWorkspace;
    void explainDraft() {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            zh
                ? '请先完成这张卡片的草稿，再升级任务清单。'
                : 'Finish the draft for this card before upgrading its checklist.',
          ),
        ),
      );
    }

    // A draft may still be in memory, or appear while the host plans the
    // upgrade. The host also checks the durable draft at commit time.
    bool ready() {
      if (!current() ||
          !identical(_pluginBusyOwner, backend) ||
          !backend.writable ||
          !ideas.any((card) => identical(card, idea)) ||
          idea.contentRevision != revision ||
          idea.contentDeleted ||
          idea.versioned != null) {
        return false;
      }
      if (backend case WorkbenchContentRevisionSource source) {
        final known = source.knownContentRevision(idea.id);
        if ((known != null && known > revision) ||
            source.knownContentDeleted(idea.id) == true) {
          return false;
        }
      }
      if (workspace == null) return true;
      if (!workspace.isCurrent() ||
          workspace.preparingClose ||
          workspace.disposed) {
        return false;
      }
      if (workspace.sessions.any((s) => !s.disposed && s.cardId == idea.id)) {
        explainDraft();
        return false;
      }
      return true;
    }

    var submitted = false;
    var committed = false;
    Future<Idea?> upgrade() async {
      if (!ready()) return null;
      if (backend case WorkbenchEditorDraftSupport support) {
        final drafts = await support.editorDrafts.list();
        if (!ready()) return null;
        if (drafts.any((draft) => draft.cardId == idea.id && draft.active)) {
          explainDraft();
          return null;
        }
      }
      final plan = await content.planMigration(idea.id);
      if (!ready()) return null;
      if (plan.id != idea.id ||
          plan.operation.isEmpty ||
          plan.sourceRevision != revision) {
        throw StateError('Card changed before the upgrade');
      }
      submitted = true;
      final result = await content.migrate(plan);
      committed = true;
      if (!current()) return null;
      final updated = await mixed.workspaceRecord(result.current);
      if (!current()) return null;
      if (updated.id != idea.id ||
          updated.versioned == null ||
          !_acceptContentResult(updated, remove: updated.contentDeleted)) {
        throw const WorkbenchCommittedRefreshFailure('Newer view required');
      }
      return updated.contentDeleted ? null : updated;
    }

    Idea? upgraded;
    _pluginBusyOwner = backend;
    try {
      upgraded = await pendingUiWrites.track(upgrade());
    } catch (error) {
      if (!current()) return;
      await _refreshAfterEditorClose(backend, showFailure: false);
      if (!mounted || !current()) return;
      final message = committed || error is WorkbenchCommittedRefreshFailure
          ? (zh
                ? '清单已升级，当前视图未刷新。请重新打开卡片。'
                : 'Checklist upgraded. Reopen the card to refresh it.')
          : submitted
          ? (zh
                ? '无法确认升级结果。请重新打开卡片核对，系统不会自动重试。'
                : 'Upgrade unconfirmed. Reopen the card to check. No automatic retry.')
          : (zh
                ? '未提交升级。请重新打开卡片，检查最新内容和草稿。'
                : 'Upgrade not submitted. Reopen the card to check its content and drafts.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (current() && identical(_pluginBusyOwner, backend)) {
        _pluginBusyOwner = null;
      }
    }
    if (upgraded != null && current()) await openIdea(upgraded);
  }

  Widget _buildCardScheduleSection(Idea idea) {
    final prefs = SchedulePreferencesScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final s = WorkbenchStrings.of(context);
    final now = DateTime.now();
    return ListenableBuilder(
      listenable: prefs,
      builder: (_, _) {
        final items = prefs.entriesForCard(idea.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Row(
              children: [
                Icon(Icons.event_note_rounded, size: 14, color: p.accent),
                const SizedBox(width: 6),
                Text(
                  s.scheduleCardSectionTitle,
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  key: const ValueKey('idea-detail-add-schedule'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    splashFactory: NoSplash.splashFactory,
                  ),
                  onPressed: () => _createOrEditSchedule(
                    date: _selectedScheduleDate,
                    linkedCardId: idea.id,
                    suggestedTitle: displayTitle(idea),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 15),
                  label: Text(
                    s.scheduleCardAdd,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (items.isEmpty)
              Text(
                s.scheduleCardEmpty,
                style: TextStyle(fontSize: 11, color: p.muted),
              )
            else
              for (final entry in items)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface.withValues(alpha: p.dark ? 0.25 : 0.45),
                    borderRadius: p.borderRadius(10),
                    border: Border.all(color: p.line),
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: p.borderRadius(8),
                        onTap: () => prefs.toggleCompleted(entry.id),
                        child: Icon(
                          entry.completed
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 16,
                          color: entry.completed ? p.accent : p.muted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: entry.completed ? p.muted : p.ink,
                                decoration: entry.completed
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            Text(
                              s.formatScheduleStamp(entry, now),
                              style: TextStyle(fontSize: 10, color: p.accent),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: s.scheduleEdit,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _createOrEditSchedule(entry: entry),
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 14,
                          color: p.muted,
                        ),
                      ),
                      IconButton(
                        tooltip: s.scheduleUnlinkTooltip,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => prefs.update(
                          entry.copyWith(clearLinkedCard: true),
                        ),
                        icon: Icon(
                          Icons.link_off_rounded,
                          size: 14,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        );
      },
    );
  }

  Future<void> openIdea(
    Idea idea, {
    String? initialAction,
    DetachedIdeaDraft? initialDraft,
    CodexProposal? codexDraft,
  }) async {
    final expectedCodexRevision = idea.contentRevision;
    if (initialAction != null && !canChangeCard(idea)) return;
    final backend = widget.workbench;
    void rebindVersionedDialog(
      BuildContext dialogContext,
      StateSetter refresh,
    ) {
      if (!mounted ||
          !dialogContext.mounted ||
          !identical(widget.workbench, backend)) {
        return;
      }
      for (final current in ideas) {
        if (current.id != idea.id ||
            current.versioned?.id != idea.id ||
            (current.contentOwner != null &&
                !identical(current.contentOwner, backend)) ||
            (idea.contentRevision != null &&
                current.contentRevision != null &&
                current.contentRevision! < idea.contentRevision!)) {
          continue;
        }
        refresh(() => idea = current);
        return;
      }
    }

    final action =
        initialAction ??
        await showStudioDialog<String>(
          context: context,
          builder: (dialogContext) => StatefulBuilder(
            builder: (_, refresh) {
              final canDetachCard =
                  _detachedBridge.supportedPlatform && canChangeCard(idea);
              void detachCard([Offset? relPos]) {
                final draft = DetachedIdeaDraft(
                  id: idea.id,
                  isEdit: true,
                  previewMode: true,
                  initialIdea: idea,
                  initialFavorite: idea.favorite,
                  title: idea.title,
                  description: idea.description,
                  category: idea.category,
                  todos: idea.todos.join('\n'),
                  stage: idea.stage,
                  hypothesis: idea.hypothesis,
                  conclusion: idea.conclusion,
                );
                Navigator.pop(dialogContext);
                _openNativeDetachedEditor(draft, relPos: relPos);
              }

              return StudioDialog(
                icon: idea.icon,
                title: displayTitle(idea),
                subtitle: l.mainIdeaDetails,
                width: 520,
                draggable: true,
                resizable: true,
                minWidth: 360,
                maxWidth: 1000,
                minHeight: 300,
                maxHeight: 860,
                headerActions: [
                  if (canDetachCard)
                    IconButton.filledTonal(
                      key: const ValueKey('card-details-detach-window'),
                      tooltip: WorkbenchStrings.of(context).editorDetachTooltip,
                      onPressed: () => detachCard(),
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    ),
                ],
                onDragOutside: canDetachCard
                    ? (offset) => detachCard(offset)
                    : null,
                content: SizedBox(
                width: double.infinity,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        categoryLabel(idea.category),
                        style: TextStyle(color: p.accent, fontSize: 12),
                      ),
                      const SizedBox(height: 18),
                      IdeaMarkdown(
                        data: displayDescription(idea),
                        attachments: idea.attachments,
                      ),
                      if (idea.attachments.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(
                          l.mainAttachmentCount(idea.attachments.length),
                          style: TextStyle(color: p.accent),
                        ),
                        ...idea.attachments.map(
                          (item) => AttachmentTile(attachment: item),
                        ),
                      ],
                      if (idea.category == '实验') ...[
                        const SizedBox(height: 18),
                        Text(
                          l.mainHypothesis,
                          style: TextStyle(color: p.accent),
                        ),
                        SelectableText(
                          idea.hypothesis.isEmpty
                              ? l.mainNoHypothesis
                              : idea.hypothesis,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          l.mainObservations,
                          style: TextStyle(color: p.accent),
                        ),
                        SelectableText(
                          idea.conclusion.isEmpty
                              ? l.mainAwaitDiscovery
                              : idea.conclusion,
                        ),
                      ],
                      if (idea.versioned != null) ...[
                        const SizedBox(height: 18),
                        DropdownButtonFormField<String>(
                          key: ValueKey(
                            'versioned-category-${idea.id}-${idea.contentRevision}',
                          ),
                          initialValue: idea.category,
                          decoration: InputDecoration(
                            labelText: l.mainCategoryPrompt,
                          ),
                          items: ['灵感', '进行中', '实验']
                              .map(
                                (value) => DropdownMenuItem(
                                  value: value,
                                  child: Text(
                                    value == '灵感'
                                        ? l.mainPageInbox
                                        : value == '进行中'
                                        ? l.mainPageProjects
                                        : l.mainPageLaboratory,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: backend?.writable != true
                              ? null
                              : (value) async {
                                  if (!mounted ||
                                      !identical(widget.workbench, backend) ||
                                      value == null ||
                                      value == idea.category) {
                                    return;
                                  }
                                  try {
                                    final updated = await versionedChange(
                                      idea,
                                      CardEditCommand.setCategory(
                                        value,
                                        value == '进行中'
                                            ? '计划中'
                                            : value == '实验'
                                            ? '待验证'
                                            : '待整理',
                                      ),
                                    );
                                    if (mounted &&
                                        dialogContext.mounted &&
                                        identical(widget.workbench, backend)) {
                                      refresh(() => idea = updated);
                                    }
                                  } catch (error) {
                                    if (dialogContext.mounted &&
                                        (error is VersionedMutationNoCommit ||
                                            error
                                                is VersionedMutationNotSubmitted)) {
                                      rebindVersionedDialog(
                                        dialogContext,
                                        refresh,
                                      );
                                    }
                                  }
                                },
                        ),
                        VersionedTaskPanel(
                          key: ValueKey('versioned-tasks-${idea.id}'),
                          view: idea.versioned!,
                          writable: backend?.writable == true,
                          busy: _pluginBusyOwner != null,
                          onCommand: (command) async {
                            if (!mounted ||
                                !identical(widget.workbench, backend)) {
                              throw const VersionedMutationNotSubmitted();
                            }
                            try {
                              final updated = await versionedChange(
                                idea,
                                command,
                              );
                              if (mounted &&
                                  dialogContext.mounted &&
                                  identical(widget.workbench, backend)) {
                                refresh(() => idea = updated);
                              }
                            } catch (error) {
                              if (dialogContext.mounted &&
                                  (error is VersionedMutationNoCommit ||
                                      error is VersionedMutationNotSubmitted)) {
                                rebindVersionedDialog(dialogContext, refresh);
                              }
                              rethrow;
                            }
                          },
                        ),
                      ],
                      if (idea.todos.isNotEmpty) ...[
                        const SizedBox(height: 22),
                        Text(
                          l.mainProgress(
                            idea.legacyCompletedCount,
                            idea.todos.length,
                          ),
                          style: TextStyle(color: p.accent, fontSize: 11),
                        ),
                        const SizedBox(height: 8),
                        ...idea.todos.map(
                          (todo) => LittleTask(
                            canChange: () => canChangeCard(idea),
                            title: displayTodo(idea, todo),
                            done: idea.completed.contains(todo),
                            onChanged: (done) async {
                              if (idea.todos
                                          .where((value) => value == todo)
                                          .length >
                                      1 &&
                                  !await confirmLegacyTodoChange(
                                    l.mainLegacyTodoGroup(todo),
                                  )) {
                                return;
                              }
                              if (!mounted ||
                                  !dialogContext.mounted ||
                                  !identical(widget.workbench, backend)) {
                                return;
                              }
                              if (widget.workbench != null) {
                                final updated = await pluginChange(
                                  PluginAction.todo,
                                  idea,
                                  text: todo,
                                  flag: done,
                                );
                                if (updated != null && dialogContext.mounted) {
                                  refresh(() => idea = updated);
                                }
                                return;
                              }
                              setState(() {
                                if (done) {
                                  idea.completed.add(todo);
                                } else {
                                  idea.completed.remove(todo);
                                }
                              });
                              refresh(() {});
                              persist();
                            },
                          ),
                        ),
                      ],
                      if (_canUpgradeChecklist(idea))
                        TextButton(
                          key: const ValueKey('upgrade-checklist'),
                          onPressed: () => Navigator.pop(dialogContext, 'upgrade'),
                          child: Text(
                            Localizations.localeOf(context).languageCode == 'zh'
                                ? '升级任务清单'
                                : 'Upgrade checklist',
                          ),
                        ),
                      _buildCardScheduleSection(idea),
                    ],
                  ),
                ),
              actions: [
                if (canUseCodexCards && !idea.contentDeleted)
                  TextButton(
                    key: const ValueKey('card-codex'),
                    onPressed: () => Navigator.pop(dialogContext, 'codex'),
                    child: Text(Localizations.localeOf(context).languageCode == 'zh' ? '问 Codex' : 'Ask Codex'),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, 'delete'),
                  child: Text(
                    l.mainDelete,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, 'edit'),
                  child: Text(l.mainEdit),
                ),
                FilledButton.tonal(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(l.mainDone),
                ),
              ],
            );
            },
          ),
        );
    if (!mounted || !identical(widget.workbench, backend)) return;
    if (action == 'codex') {
      await openCodexCard(idea);
      return;
    }
    if (action == 'upgrade') {
      await _upgradeChecklist(idea);
      return;
    }
    if (action == 'edit') {
      WorkbenchEditorSession? editor;
      EditorDraftOwner? draftOwner;
      late final bool autofocusTitle;
      try {
        final draftRuntime = _draftRuntimeFor(backend);
        draftOwner = draftRuntime?.retainedEditorDraft(idea.id);
        autofocusTitle = draftOwner == null;
        if (codexDraft != null && draftOwner != null) {
          throw StateError('An existing draft needs review');
        }
        if (draftOwner != null) {
          editor = draftOwner.editor;
          idea = draftOwner.baseline ?? idea;
        } else if (idea.versioned != null) {
          if (backend is! WorkbenchVersionedContent ||
              backend is! WorkbenchVersionedEditorSupport ||
              backend is! WorkbenchMixedContent ||
              !backend!.writable) {
            throw StateError('Versioned editor unavailable');
          }
          final record = await (backend as WorkbenchVersionedContent)
              .versionedContent
              .read(idea.id);
          idea = await (backend as WorkbenchMixedContent).workspaceRecord(
            record,
          );
          final session = await (backend as WorkbenchVersionedEditorSupport)
              .openVersionedEditor(
                idea.id,
                expectedRevision: idea.contentRevision,
              );
          editor = VersionedWorkbenchEditorAdapter(
            session,
            idea.versioned!,
            (backend as WorkbenchMixedContent).workspaceRecord,
            isCurrent: () => mounted && identical(widget.workbench, backend),
            reopen: (confirmed) =>
                _openConfirmedVersionedEditor(backend, confirmed),
            deferRecoveryAcknowledgement: draftRuntime != null,
          );
        } else {
          editor = await _openEditor(idea.id, false);
        }
        if (codexDraft != null &&
            (editor is! WorkbenchEditorOperationIdentity ||
                (editor as WorkbenchEditorOperationIdentity).sourceRevision !=
                    expectedCodexRevision)) {
          throw StateError('The reviewed card revision changed');
        }
        draftOwner ??= await _retainEditorDraft(
          backend,
          editor,
          idea: idea,
          category: idea.category,
        );
      } catch (error) {
        if (draftOwner == null) await editor?.close();
        _editorOpenError(error);
        return;
      }
      if (!mounted || !identical(widget.workbench, backend)) {
        if (draftOwner == null) await editor?.close();
        return;
      }
      final edited = await showStudioDialog<Idea>(
        context: context,
        builder: (_) => NewIdeaDialog(
          initialIdea: idea,
          importAttachment: widget.cardAttachmentImport,
          initialDraft: initialDraft,
          editor: editor,
          draftOwner: draftOwner,
          autofocusTitle: autofocusTitle,
          codexDraft: codexDraft,
          draftRuntime: _draftRuntimeFor(backend),
          isCurrent: () => mounted && identical(widget.workbench, backend),
          plugin: widget.workbench?.studio,
          onDetachToNative: _detachedBridge.supportedPlatform
              ? (draft, relPos) => _openNativeDetachedEditor(
                  draft,
                  relPos: relPos,
                )
              : null,
        ),
      );
      if (!mounted || !identical(widget.workbench, backend)) return;
      if (edited == null) {
        if (editor != null) await _refreshAfterEditorClose(backend);
        return;
      }
      if (editor != null) {
        _acceptEditorResult(edited, backend);
        return;
      }
      if (backend != null) {
        await pluginChange(PluginAction.edit, edited);
        return;
      }
      setState(() {
        final index = ideas.indexWhere((item) => item.id == idea.id);
        if (index >= 0) ideas[index] = edited;
      });
      persist();
    } else if (action == 'delete') {
      if (idea.versioned != null) {
        await pluginChange(PluginAction.delete, idea);
        return; // Typed success, including original-operation retries, owns Undo.
      }
      final index = ideas.indexOf(idea);
      if (backend != null) {
        final deleted = await pluginChange(PluginAction.delete, idea);
        if (deleted == null ||
            !mounted ||
            !identical(widget.workbench, backend) ||
            (deleted.contentRevision != null && !deleted.contentDeleted)) {
          return;
        }
        idea = deleted;
      } else {
        setState(() => ideas.remove(idea));
        persist();
      }
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l.mainDeleted(displayTitle(idea))),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: l.mainUndo,
            onPressed: () {
              if (!mounted ||
                  !identical(widget.workbench, backend) ||
                  ideas.any((item) => item.id == idea.id)) {
                return;
              }
              if (backend != null) {
                pluginChange(PluginAction.restore, idea, position: index);
                return;
              }
              setState(() => ideas.insert(index.clamp(0, ideas.length), idea));
              persist();
            },
          ),
        ),
      );
    }
  }
}

class LittleTask extends StatelessWidget {
  const LittleTask({
    super.key,
    required this.title,
    required this.done,
    required this.onChanged,
    this.canChange,
  });
  final String title;
  final bool done;
  final ValueChanged<bool> onChanged;
  final bool Function()? canChange;
  @override
  Widget build(BuildContext context) => ComponentContextMenu(
    actions: () => [
      ComponentMenuAction(
        label: done
            ? L10n.of(context).mainTaskMarkIncomplete
            : L10n.of(context).mainTaskMarkComplete,
        icon: done ? Icons.circle_outlined : Icons.check_circle_outline,
        isEnabled: canChange,
        onSelected: () => onChanged(!done),
      ),
    ],
    child: taskBody(context),
  );

  Widget taskBody(BuildContext context) => InkWell(
    borderRadius: AppearanceScope.of(context).borderRadius(7),
    onTap: (canChange?.call() ?? true) ? () => onChanged(!done) : null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          NeumorphicSurface(
            palette: AppearanceScope.of(context),
            depth: done ? -0.7 : 0.45,
            borderRadius: BorderRadius.circular(8),
            child: SoftSwap(
              child: Icon(
                done ? Icons.check_circle_rounded : Icons.circle_outlined,
                key: ValueKey(done),
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: done ? .9 : .4),
                size: 16,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).textTheme.bodySmall?.color,
                decoration: done ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

@immutable
class DetachedIdeaDraft {
  const DetachedIdeaDraft({
    required this.id,
    required this.isEdit,
    this.previewMode = false,
    this.initialIdea,
    this.initialFavorite = false,
    this.title = '',
    this.description = '',
    this.category = '灵感',
    this.todos = '',
    this.stage = '待整理',
    this.hypothesis = '',
    this.conclusion = '',
  });

  final String id;
  final bool isEdit;
  final bool previewMode;
  final Idea? initialIdea;
  final bool initialFavorite;
  final String title;
  final String description;
  final String category;
  final String todos;
  final String stage;
  final String hypothesis;
  final String conclusion;

  DetachedIdeaDraft copyWith({
    String? title,
    String? description,
    String? category,
    String? todos,
    bool? previewMode,
  }) => DetachedIdeaDraft(
    id: id,
    isEdit: isEdit,
    previewMode: previewMode ?? this.previewMode,
    initialIdea: initialIdea,
    initialFavorite: initialFavorite,
    title: title ?? this.title,
    description: description ?? this.description,
    category: category ?? this.category,
    todos: todos ?? this.todos,
    stage: stage,
    hypothesis: hypothesis,
    conclusion: conclusion,
  );
}

class NewIdeaDialog extends StatefulWidget {
  const NewIdeaDialog({
    super.key,
    this.initialIdea,
    this.codexDraft,
    this.codexTitle,
    this.initialDraft,
    this.initialCategory = '灵感',
    this.readClipboard,
    this.importAttachment,
    this.plugin,
    this.editor,
    this.draftOwner,
    this.draftRuntime,
    this.savedDraft,
    this.recoveryRuntime,
    this.canResumeSavedDraft = false,
    this.inspectSavedDraftResume = false,
    this.autofocusTitle = true,
    this.targetId,
    this.initialFavorite = false,
    this.isCurrent,
    this.onDetachToNative,
  });
  final Idea? initialIdea;
  final CodexProposal? codexDraft;
  final String? codexTitle;
  final DetachedIdeaDraft? initialDraft;
  final String? targetId;
  final bool initialFavorite;
  final bool Function()? isCurrent;
  final void Function(DetachedIdeaDraft draft, Offset? relPos)? onDetachToNative;
  final WorkbenchEditorSession? editor;
  final EditorDraftOwner? draftOwner;
  final WorkbenchEditorDraftRuntime? draftRuntime;
  final EditorDraftReview? savedDraft;
  final WorkbenchEditorDraftRecovery? recoveryRuntime;
  final bool canResumeSavedDraft;
  final bool inspectSavedDraftResume;
  final bool autofocusTitle;
  final String initialCategory;
  final Future<PastedContent> Function()? readClipboard;
  final Future<IdeaAttachment> Function(XFile)? importAttachment;
  final StudioBackend? plugin;
  @override
  State<NewIdeaDialog> createState() => _NewIdeaDialogState();
}

class _NewIdeaDialogState extends State<NewIdeaDialog> {
  AppLocalizations get l => L10n.of(context);
  final title = TextEditingController();
  final description = TextEditingController();
  String category = '灵感';
  bool invalid = false;
  final todos = TextEditingController();
  final hypothesis = TextEditingController(),
      conclusion = TextEditingController();
  final titleFocus = FocusNode(),
      descriptionFocus = FocusNode(),
      todosFocus = FocusNode(),
      hypothesisFocus = FocusNode(),
      conclusionFocus = FocusNode();
  final attachments = <IdeaAttachment>[];
  final created = <IdeaAttachment>[];
  bool importing = false, saved = false, preview = false;
  String pasteNotice = '';
  String stage = '待整理';
  late final String _targetId;
  bool saving = false, _submitFrozen = false;
  Idea? _frozenDraft;
  EditorFields? _frozenFields;
  String saveError = '';
  WorkbenchEditorSession? _editor, _preparedSuccessor;
  Idea? _baseline, _confirmedAwaitingContinuation;
  int _editGeneration = 0;
  int? _submittedGeneration;
  bool _hasUnsavedSuccessor = false;
  final _lastFieldValues = <TextEditingController, TextEditingValue>{};
  EditorDraftBinding? _draftBinding;
  EditorDraftViewLease? _draftLease;
  EditorDraftOwner? _draftOwner;
  EditorDraftCommitAttempt? _ownedCommit;
  EditorDraftRetirementAttempt? _journalRetirement;
  bool get _readOnly => widget.savedDraft != null;

  Future<void> _retireSavedDraft() async {
    final review = widget.savedDraft;
    final runtime = widget.recoveryRuntime;
    if (review == null || runtime is! WorkbenchEditorDraftMaintenance ||
        importing || saving || !(widget.isCurrent?.call() ?? true)) {
      return;
    }
    final maintenance = runtime as WorkbenchEditorDraftMaintenance;
    try {
      final attempt = _journalRetirement ??= maintenance.retirementFor(review);
      if (!attempt.dispatched) {
        final approved = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l.mainDraftJournalRetire),
            content: Text(l.mainDraftJournalRetireConfirm),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false),
                  child: Text(l.mainNotNow)),
              FilledButton(key: const ValueKey('idea-confirm-retire-draft'),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(l.mainDraftJournalRetire)),
            ],
          ),
        );
        if (approved != true || !mounted ||
            !(widget.isCurrent?.call() ?? true)) {
          return;
        }
      }
      setState(() => saving = true);
      await pendingUiWrites.track(
          attempt.dispatched ? attempt.inspect() : attempt.start());
      if (mounted && (widget.isCurrent?.call() ?? true)) {
        Navigator.pop(context, false);
      }
    } catch (_) {
      if (mounted) setState(() => saveError = l.mainDraftJournalRetireUnknown);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }


  void _applyRawDraft(EditorDraftValues raw) {
    title.value = EditorDraftBinding.editingValue(raw.title);
    description.value = EditorDraftBinding.editingValue(raw.description);
    hypothesis.value = EditorDraftBinding.editingValue(raw.hypothesis);
    conclusion.value = EditorDraftBinding.editingValue(raw.conclusion);
    todos.value = EditorDraftBinding.editingValue(raw.todos);
    category = raw.category;
    stage = raw.stage;
  }

  void _attachDraftOwner(EditorDraftOwner owner) {
    final binding = EditorDraftBinding(
      session: owner.session,
      title: title,
      description: description,
      hypothesis: hypothesis,
      conclusion: conclusion,
      todos: todos,
      isCurrent: widget.isCurrent,
      readMetadata: () => owner.metadata(
        category: category,
        stage: stage,
        selected: attachments,
      ),
    );
    _draftOwner = owner;
    _draftBinding = binding;
    _draftLease = owner.attach(binding);
    owner.session.addListener(_draftChanged);
  }

  void _detachDraftOwner() {
    _draftOwner?.session.removeListener(_draftChanged);
    _draftBinding?.captureBeforeDetach(_draftLease);
    _draftBinding?.dispose();
    _draftLease?.release();
    _draftBinding = null;
    _draftLease = null;
  }

  Future<void> _saveOwned() async {
    final owner = _draftOwner!;
    if (owner.pendingCommit == null && title.text.trim().isEmpty) {
      setState(() => invalid = true);
      return;
    }
    setState(() {
      saving = true;
      _submitFrozen = true;
      saveError = '';
    });
    try {
      final template = Idea(
        title.text,
        description.text,
        category,
        _baseline?.icon ?? Icons.auto_awesome_outlined,
        _baseline?.color ?? const Color(0xFF9D87D4),
        id: _targetId,
        favorite: _baseline?.favorite ?? widget.initialFavorite,
        time: _baseline?.time ?? '刚刚',
        completed: Set.of(_baseline?.completed ?? <String>{}),
        contentOwner: _baseline?.contentOwner,
        contentRevision: _baseline?.contentRevision,
        versioned: _baseline?.versioned,
      );
      final attempt = _ownedCommit ??=
          owner.pendingCommit ??
          widget.draftRuntime!.beginEditorDraftCommit(owner, template);
      await pendingUiWrites.track(
        attempt.failure == null
            ? attempt.start()
            : attempt.inspectAndContinue(),
      );
      // A disposed route releases its lease. Its original root can still finish
      // the durable handoff; no widget state is needed by the business future.
      if (!attempt.viewTransferred) {
        attempt.transferView((child) {
          if (!mounted) return;
          _detachDraftOwner();
          _editor = child.editor;
          _attachDraftOwner(child);
        });
      }
      await pendingUiWrites.track(attempt.finish());
      if (!mounted || !(widget.isCurrent?.call() ?? true)) return;
      _baseline = attempt.confirmed;
      _ownedCommit = null;
      if (attempt.hasSuccessorChanges || _draftOwner!.session.dirty) {
        setState(() {
          _submitFrozen = false;
          _hasUnsavedSuccessor = true;
          saveError = '';
        });
      } else {
        saved = true;
        Navigator.pop(context, attempt.confirmed);
      }
    } catch (_) {
      if (mounted) setState(() => saveError = l.mainSaveUnknown);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  bool get _canRecoverDraftWrite {
    final owner = _draftOwner;
    final lease = _draftLease;
    final commit = _ownedCommit ?? owner?.pendingCommit;
    return !_readOnly && owner != null && lease != null && !lease.released &&
        identical(lease.session, owner.session) && owner.isCurrent() &&
        (widget.isCurrent?.call() ?? true) &&
        !owner.workspace.disposed && !owner.workspace.preparingClose &&
        !owner.session.disposed && owner.session.unknown &&
        owner.session.pendingRequest != null && !owner.session.conflicted &&
        (commit == null || (commit.stage == 'parent' &&
            identical(commit.parent, owner) && commit.failure != null));
  }

  Future<void> _recoverDraftWrite({required bool retry}) async {
    if (!_canRecoverDraftWrite || saving || importing ||
        _draftOwner!.session.saving) {
      return;
    }
    final owner = _draftOwner!;
    final lease = _draftLease!;
    setState(() => saving = true);
    bool sameView() => mounted && identical(owner, _draftOwner) &&
        identical(lease, _draftLease) && !lease.released &&
        owner.isCurrent() && (widget.isCurrent?.call() ?? true);
    try {
      // Only this frozen draft write is inspected/retried. Business Save and
      // commit continuation require their separate existing user action.
      await pendingUiWrites.track(retry
          ? owner.session.retryPending() : owner.session.inspectPending());
      if (sameView()) {
        setState(() => saveError = owner.session.unknown ? l.mainSaveUnknown : '');
      }
    } catch (_) {
      if (sameView()) setState(() => saveError = l.mainSaveUnknown);
    } finally {
      if (sameView()) setState(() => saving = false);
    }
  }

  void _draftChanged() {
    if (mounted) setState(() {});
  }

  void _captureDraftMetadata() {
    _draftBinding?.capture();
  }

  Future<void> _exportSavedDraft() async {
    final review = widget.savedDraft;
    final runtime = widget.recoveryRuntime;
    if (review == null ||
        runtime == null ||
        importing ||
        saving ||
        !(widget.isCurrent?.call() ?? true)) {
      return;
    }
    setState(() => importing = true);
    bool current() => mounted && (widget.isCurrent?.call() ?? true);
    try {
      String? destination;
      final documents = runtime is WorkbenchEditorDraftDocumentExport
          ? runtime as WorkbenchEditorDraftDocumentExport
          : null;
      if (documents?.supportsDraftDocumentExport == true) {
        if (!await documents!.exportDraftDocument(review, isCurrent: current)) {
          return;
        }
      } else {
        final selected = await getDirectoryPath();
        if (selected == null || !current()) return;
        destination = await runtime.exportEditorDraft(review, selected);
      }
      if (current()) {
        setState(() {
          pasteNotice = destination == null
              ? l.mainDraftJournalExported
              : '${l.mainDraftJournalExported}\n$destination';
          saveError = '';
        });
      }
    } catch (_) {
      if (mounted) setState(() => saveError = l.mainDraftJournalExportFailed);
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Future<void> _inspectDraftImport() async {
    final owner = _draftOwner;
    if (owner == null || importing || saving) return;
    setState(() => importing = true);
    try {
      final view = await pendingUiWrites.track(owner.inspectOriginalImport());
      if (!mounted ||
          !(widget.isCurrent?.call() ?? true) ||
          !identical(owner, _draftOwner)) {
        return;
      }
      setState(() {
        attachments.add(view.attachment);
        _editGeneration++;
        saveError = '';
      });
      _captureDraftMetadata();
    } catch (_) {
      if (mounted) setState(() => saveError = l.mainSaveUnknown);
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  void _observeDraft(TextEditingController controller) {
    final previous = _lastFieldValues[controller];
    final next = controller.value;
    _lastFieldValues[controller] = next;
    // Selection, affinity and direction are part of the user's live draft too.
    // A late S1 receipt must not close a view whose raw editing state changed.
    if (previous != next) {
      setState(() {
        _editGeneration++;
        if (controller == title && next.text.trim().isNotEmpty) invalid = false;
      });
    }
  }

  Future<void> _continueDraft() async {
    if (!(widget.isCurrent?.call() ?? true)) {
      final stale = _preparedSuccessor;
      _preparedSuccessor = null;
      await stale?.close();
      throw StateError('Editor workspace changed');
    }
    final confirmed = _confirmedAwaitingContinuation!;
    final previous = _editor;
    var next = _preparedSuccessor;
    if (next == null) {
      if (previous is WorkbenchEditorContinuation) {
        next = await (previous as WorkbenchEditorContinuation)
            .continueAfterCommit(confirmed);
      } else if (previous != null) {
        throw StateError('Editor cannot continue a confirmed draft');
      }
    }
    if (!mounted || !(widget.isCurrent?.call() ?? true)) {
      _preparedSuccessor = null;
      await next?.close();
      throw StateError('Editor workspace changed');
    }
    if (next != null && next.targetId != _targetId) {
      _preparedSuccessor = null;
      await next.close();
      throw StateError('Successor editor changed target');
    }
    // Opening a successor retires the old editor. Keep the new session even
    // if a live attachment alias needs correction before applying the rebase.
    _preparedSuccessor = next;
    final rebased = rebaseEditorAttachments(
      submitted: _frozenDraft!.attachments,
      confirmed: confirmed.attachments,
      selected: attachments,
      description: description.value,
    );
    _lastFieldValues[description] = rebased.description;
    description.value = rebased.description;
    setState(() {
      attachments
        ..clear()
        ..addAll(rebased.attachments);
      _editor = next;
      _preparedSuccessor = null;
      _baseline = confirmed;
      _confirmedAwaitingContinuation = null;
      _frozenDraft = null;
      _frozenFields = null;
      _submittedGeneration = null;
      _submitFrozen = false;
      _hasUnsavedSuccessor = true;
      saveError = '';
    });
  }

  int _pasteSequence = 0;
  StudioBackend? get _plugin => _editor?.studio ?? widget.plugin;
  String _field(TextEditingController controller) => controller == title
      ? 'title'
      : controller == todos
      ? 'todos'
      : controller == hypothesis
      ? 'hypothesis'
      : controller == conclusion
      ? 'conclusion'
      : 'description';
  Future<void> _insert(
    TextEditingController target,
    String inserted,
    List<PastePart> parts, {
    int? atStart,
    int? atEnd,
  }) async {
    if (_readOnly) return;
    final before = target.text;
    final selection = target.selection;
    final start =
        atStart ?? (selection.isValid ? selection.start : before.length);
    final end = atEnd ?? (selection.isValid ? selection.end : before.length);
    final after = before.replaceRange(start, end, inserted);
    final insertion = PasteInsertion(
      id: 'paste-${DateTime.now().microsecondsSinceEpoch}-${_pasteSequence++}',
      field: _field(target),
      before: before,
      startUtf16: start,
      endUtf16: end,
      parts: List.unmodifiable(
        parts.isEmpty ? [PastePart.literal(inserted)] : parts,
      ),
      after: after,
    );
    if (_draftOwner case final owner?) {
      await owner.recordPaste(insertion);
      return;
    } else {
      await _editor?.recordPaste(insertion);
    }
    if (!mounted) return;
    if (target.text != before) throw StateError(l.mainPasteChanged);
    target.value = TextEditingValue(
      text: after,
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
  }

  Future<void> _save() async {
    if (_readOnly) return;
    if (importing || saving) return;
    if (!(widget.isCurrent?.call() ?? true)) {
      setState(() => saveError = l.mainEditorUnavailable);
      return;
    }
    if (_draftOwner != null) return _saveOwned();
    if (_confirmedAwaitingContinuation != null) {
      setState(() {
        saving = true;
        saveError = '';
      });
      try {
        await _continueDraft();
      } catch (_) {
        if (mounted) setState(() => saveError = l.mainEditorContinueFailed);
      } finally {
        if (mounted) setState(() => saving = false);
      }
      return;
    }
    if (_frozenDraft == null && title.text.trim().isEmpty) {
      setState(() => invalid = true);
      return;
    }
    _submittedGeneration ??= _editGeneration;
    _frozenFields ??= EditorFields(
      title: title.text,
      description: description.text,
      hypothesis: hypothesis.text,
      conclusion: conclusion.text,
      todos: todos.text,
    );
    _frozenDraft ??= Idea(
      title.text.trim(),
      description.text.trim().isEmpty ? '从一个小小的念头开始。' : description.text.trim(),
      category,
      _baseline?.icon ?? Icons.auto_awesome_outlined,
      _baseline?.color ?? const Color(0xFF9D87D4),
      attachments: List.of(attachments),
      stage: stage,
      hypothesis: hypothesis.text.trim(),
      conclusion: conclusion.text.trim(),
      id: _targetId,
      versioned: _baseline?.versioned,
      contentOwner: _baseline?.contentOwner,
      contentRevision: _baseline?.contentRevision,
      favorite: _baseline?.favorite ?? widget.initialFavorite,
      time: _baseline?.time ?? '刚刚',
      todos: todos.text
          .split('\n')
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toSet()
          .toList(),
      completed: (_baseline?.completed ?? <String>{}).intersection(
        todos.text.split('\n').map((line) => line.trim()).toSet(),
      ),
    );
    setState(() {
      saving = true;
      _submitFrozen = true;
      saveError = '';
    });
    try {
      final result = _editor == null
          ? _frozenDraft!
          : await pendingUiWrites.track(
              _editor!.save(_frozenDraft!, _frozenFields!),
            );
      if (!mounted) return;
      if (!(widget.isCurrent?.call() ?? true)) {
        throw WorkbenchCommittedRefreshFailure(
          StateError('Editor workspace changed'),
        );
      }
      if (_editGeneration != _submittedGeneration) {
        _confirmedAwaitingContinuation = result;
        await _continueDraft();
      } else {
        saved = true;
        Navigator.pop(context, result);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          if (_confirmedAwaitingContinuation != null) {
            saveError = l.mainEditorContinueFailed;
          } else if (error is EditorPreparationException) {
            _submitFrozen = false;
            _frozenDraft = null;
            _frozenFields = null;
            _submittedGeneration = null;
            saveError = error.cause is FormatException
                ? (error.cause as FormatException).message
                : l.mainSaveNotSubmitted;
          } else if (error is WorkbenchCommittedRefreshFailure) {
            saveError = l.mainContentCommittedRefreshFailed;
          } else {
            saveError = l.mainSaveUnknown;
          }
        });
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void webPaste(ClipboardReadEvent event) {
    if (_readOnly) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    unawaited(
      safely(() async => insertPaste(await event.getClipboardReader())),
    );
  }

  Future<void> importFiles(List<XFile> files) async {
    if (_readOnly) return;
    for (final file in files) {
      if (attachments.length >= 20) {
        throw FormatException(l.mainAttachmentLimit);
      }
      await _plugin?.validateImport(
        IdeaAttachment.kindFor(file.name).name,
        await file.length(),
        attachment: true,
      );
      final draftOwner = _draftOwner;
      final item = draftOwner == null
          ? await (widget.importAttachment ?? IdeaAttachment.import)(file)
          : await widget.draftRuntime!.importEditorDraftSource(
              draftOwner,
              source: file,
              kind: IdeaAttachment.kindFor(file.name).name,
            );
      if (draftOwner == null) created.add(item);
      if (!mounted) {
        if (draftOwner == null) await TextureRepository.remove(item.source);
        return;
      }
      setState(() {
        attachments.add(item);
        _editGeneration++;
      });
      _captureDraftMetadata();
      if (title.text.trim().isEmpty) {
        final name = item.source.name.length > 60
            ? item.source.name.substring(0, 60)
            : item.source.name;
        await _insert(
          title,
          name,
          [PastePart.literal(name)],
          atStart: 0,
          atEnd: title.text.length,
        );
      }
    }
  }

  Future<void> safely(Future<void> Function() work) async {
    if (importing || saving || _submitFrozen || _readOnly) return;
    setState(() => importing = true);
    try {
      await work();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message
                  : l.mainClipboardReadFailed,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Widget _bodyEditor(BuildContext context) {
    final p = AppearanceScope.of(context);
    final editor = TextField(
      key: const ValueKey('idea-description'),
      controller: description,
      readOnly: importing || _readOnly,
      focusNode: descriptionFocus,
      minLines: 4,
      maxLines: 8,
      style: TextStyle(fontSize: 13, height: 1.7, color: p.ink),
      maxLength: 20000,
      decoration: InputDecoration(
        hintText: l.mainBodyHint,
        border: InputBorder.none,
        alignLabelWithHint: true,
      ),
    );
    final rendered = ValueListenableBuilder<TextEditingValue>(
      valueListenable: description,
      builder: (context, value, _) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 160, maxHeight: 350),
        child: SingleChildScrollView(
          key: const ValueKey('idea-markdown-preview'),
          child: Align(
            alignment: Alignment.topLeft,
            child: value.text.trim().isEmpty
                ? Text(l.mainPreviewEmpty, style: TextStyle(color: p.muted))
                : IdeaMarkdown(data: value.text, attachments: attachments),
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.ink.withValues(alpha: .025),
        border: Border.all(color: p.line),
        borderRadius: p.borderRadius(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.notes_rounded, size: 18, color: p.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.mainMarkdownBody,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  key: const ValueKey('idea-preview-toggle'),
                  tooltip: preview ? l.mainHidePreview : l.mainLivePreview,
                  isSelected: preview,
                  onPressed: () => setState(() => preview = !preview),
                  icon: const Icon(Icons.visibility_outlined, size: 19),
                ),
              ],
            ),
            const Divider(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                if (!preview) return editor;
                if (constraints.maxWidth < 590) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Offstage(offstage: true, child: editor),
                      rendered,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: editor),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: rendered,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> paste([ClipboardReader? reader]) =>
      safely(() => insertPaste(reader));

  Future<void> insertPaste(ClipboardReader? reader) async {
    if (_readOnly) return;
    final target = titleFocus.hasFocus
        ? title
        : todosFocus.hasFocus
        ? todos
        : hypothesisFocus.hasFocus
        ? hypothesis
        : conclusionFocus.hasFocus
        ? conclusion
        : description;
    final content = reader == null && widget.readClipboard != null
        ? await widget.readClipboard!()
        : await readPaste(reader, _plugin, l);
    if (!mounted) return;
    final inserted = target == description && content.markdown.isNotEmpty
        ? content.markdown
        : content.text;
    if (inserted.isNotEmpty) {
      final selection = target.selection;
      final start = selection.isValid ? selection.start : target.text.length;
      final end = selection.isValid ? selection.end : target.text.length;
      final value = target.text.replaceRange(start, end, inserted);
      final limit = target == title
          ? 60
          : target == todos
          ? 1000
          : target == hypothesis
          ? 5000
          : target == conclusion
          ? 10000
          : 20000;
      if (value.characters.length > limit) {
        throw FormatException(l.mainFieldLimit(limit));
      }
      final parts = target == description && content.markdown.isNotEmpty
          ? content.markdownParts
          : content.textParts;
      await _insert(target, inserted, parts, atStart: start, atEnd: end);
      if (!mounted) return;
    }
    await importFiles(content.files);
    if (!mounted) return;
    // Images remain portable: Markdown refers to persisted attachments by name.
    if (target == description && inserted.isEmpty) {
      final images = attachments.where(
        (a) =>
            a.source.kind == TextureKind.image &&
            content.files.any((f) => f.name == a.source.name),
      );
      for (final item in images) {
        final uri = 'attachment:${Uri.encodeComponent(item.source.location)}';
        if (!description.text.contains(uri)) {
          final link = '\n\n![图片]($uri)';
          if ((description.text + link).characters.length <= 20000) {
            await _insert(
              description,
              link,
              [PastePart.literal(link)],
              atStart: description.text.length,
              atEnd: description.text.length,
            );
            if (!mounted) return;
          }
        }
      }
    }
    setState(() {
      preview = target == description && description.text.isNotEmpty;
      pasteNotice = content.warnings.isEmpty
          ? (content.files.isEmpty
                ? l.mainContentRead
                : l.mainContentReadFiles(content.files.length))
          : content.warnings.join('\n');
    });
    if (inserted.isEmpty && content.files.isEmpty && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.mainClipboardEmpty)));
    }
  }

  @override
  void initState() {
    super.initState();
    _editor = widget.editor;
    _baseline = widget.initialIdea;
    _targetId =
        _editor?.targetId ??
        _baseline?.id ??
        widget.savedDraft?.record.request.cardId ??
        widget.targetId ??
        Idea.nextId();
    if (kIsWeb) ClipboardEvents.instance?.registerPasteEventListener(webPaste);
    attachments.addAll(_baseline?.attachments ?? []);
    stage =
        _baseline?.stage ??
        (widget.initialCategory == '进行中'
            ? '推进中'
            : widget.initialCategory == '实验'
            ? '待验证'
            : '待整理');
    hypothesis.text = _baseline?.hypothesis ?? '';
    conclusion.text = _baseline?.conclusion ?? '';
    final idea = _baseline;
    title.text = idea?.title ?? '';
    description.text = idea?.description ?? '';
    category = idea?.category ?? widget.initialCategory;
    todos.text = idea?.todos.join('\n') ?? '';
    final retained = widget.draftOwner;
    if (retained != null) {
      // A replacement view starts from its root's latest complete raw values,
      // including detached S2 and Ready imports, before listeners are attached.
      _applyRawDraft(retained.session.current.values);
      attachments
        ..clear()
        ..addAll(
          retained.catalog
              .viewsForSelections(retained.session.current.assets)
              .map((view) => view.attachment),
        );
    }
    final review = widget.savedDraft;
    if (review != null) {
      if (_editor != null || widget.draftOwner != null) {
        throw StateError('Read-only recovery cannot share a live editor');
      }
      _applyRawDraft(review.record.request.values);
      attachments
        ..clear()
        ..addAll(review.views.map((view) => view.attachment));
    }
    if (widget.initialDraft case final detached?) {
      title.text = detached.title;
      description.text = detached.description;
      category = detached.category;
      todos.text = detached.todos;
      stage = detached.stage;
      hypothesis.text = detached.hypothesis;
      conclusion.text = detached.conclusion;
    }
    for (final controller in [
      title,
      description,
      hypothesis,
      conclusion,
      todos,
    ]) {
      _lastFieldValues[controller] = controller.value;
      controller.addListener(() => _observeDraft(controller));
    }
    final owner = widget.draftOwner;
    if (owner != null) {
      if (!identical(owner.editor, _editor) || widget.draftRuntime == null) {
        throw StateError('Draft view does not belong to its original editor');
      }
      _attachDraftOwner(owner);
      // Includes empty-title new cards. Failures remain in the original owner.
      unawaited(
        owner.session.ensureJournal().then<void>(
          (_) {},
          onError: (Object _) {},
        ),
      );
    }
    final proposal = widget.codexDraft;
    if (proposal != null) {
      if (widget.codexTitle != null) title.text = widget.codexTitle!;
      if (proposal.body != null) description.text = proposal.body!;
      if (proposal.todos.isNotEmpty) {
        if (idea?.versioned != null) {
          final checklist = proposal.todos.map((s) => '- [ ] $s').join('\n');
          description.text = [
            if (description.text.isNotEmpty) description.text,
            checklist,
          ].join('\n\n');
        } else {
          todos.text = [
            if (todos.text.isNotEmpty) todos.text,
            ...proposal.todos,
          ].join('\n');
        }
      }
    }
  }

  @override
  void dispose() {
    final owner = _draftOwner;
    if (owner == null) {
      unawaited(_editor?.close().catchError((_) {}));
      if (!identical(_preparedSuccessor, _editor)) {
        unawaited(_preparedSuccessor?.close().catchError((_) {}));
      }
    } else {
      _detachDraftOwner();
    }
    if (kIsWeb) {
      ClipboardEvents.instance?.unregisterPasteEventListener(webPaste);
    }
    for (final item in created) {
      if (!saved || !attachments.contains(item)) {
        unawaited(TextureRepository.remove(item.source).catchError((_) {}));
      }
    }
    titleFocus.dispose();
    descriptionFocus.dispose();
    todosFocus.dispose();
    hypothesisFocus.dispose();
    conclusionFocus.dispose();
    hypothesis.dispose();
    conclusion.dispose();
    title.dispose();
    description.dispose();
    todos.dispose();
    super.dispose();
  }

  void _detachToNative({Offset? relPos}) {
    final onDetach = widget.onDetachToNative;
    if (_readOnly || onDetach == null || saving || importing) {
      return;
    }
    final draft = DetachedIdeaDraft(
      id: _targetId,
      isEdit: _baseline != null,
      initialIdea: _baseline,
      initialFavorite: _baseline?.favorite ?? widget.initialFavorite,
      title: title.text,
      description: description.text,
      category: category,
      todos: todos.text,
      stage: stage,
      hypothesis: hypothesis.text,
      conclusion: conclusion.text,
    );
    Navigator.pop(context);
    onDetach(draft, relPos);
  }

  @override
  Widget build(BuildContext context) {
    final s = WorkbenchStrings.of(context);
    final canDetach = !_readOnly && widget.onDetachToNative != null;
    return WindowsEditorShortcuts(child: PopScope(
    canPop: !saving && !importing,
    child: Actions(
      actions: <Type, Action<Intent>>{
        PasteTextIntent: CallbackAction<PasteTextIntent>(
          onInvoke: (_) {
            unawaited(paste());
            return null;
          },
        ),
      },
      child: StudioDialog(
        canClose: !saving && !importing,
        width: 820,
        draggable: true,
        resizable: true,
        minWidth: 420,
        maxWidth: 1200,
        minHeight: 380,
        maxHeight: 920,
        headerActions: [
          if (canDetach)
            IconButton.filledTonal(
              key: const ValueKey('idea-detach-window'),
              tooltip: s.editorDetachTooltip,
              onPressed: saving || importing ? null : () => _detachToNative(),
              icon: const Icon(Icons.open_in_new_rounded, size: 17),
            ),
        ],
        onDragOutside: canDetach
            ? (offset) => _detachToNative(relPos: offset)
            : null,
        title: _readOnly
            ? l.mainDraftJournalTitle
            : _baseline == null
            ? l.mainNewIdeaTitle
            : l.mainEditIdeaTitle,
        subtitle: _readOnly ? l.mainDraftJournalReview : l.mainEditorSubtitle,
        content: AbsorbPointer(
          absorbing: importing,
          child: SizedBox(
            width: double.infinity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                  TextField(
                    key: const ValueKey('idea-title'),
                    controller: title,
                    readOnly: importing || _readOnly,
                    focusNode: titleFocus,
                    // Focusing a restored field can replace its saved selection.
                    autofocus: !_readOnly && widget.autofocusTitle,
                    maxLength: 60,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: l.mainIdeaNameHint,
                      errorText: invalid ? l.mainIdeaNameRequired : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.tonalIcon(
                        key: const ValueKey('idea-paste'),
                        onPressed:
                            importing || saving || _submitFrozen || _readOnly
                            ? null
                            : () => paste(),
                        icon: const Icon(Icons.content_paste, size: 16),
                        label: Text(l.mainPasteContent),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('idea-add-files'),
                        onPressed:
                            importing || saving || _submitFrozen || _readOnly
                            ? null
                            : () => safely(
                                () async => importFiles(await openFiles()),
                              ),
                        icon: const Icon(Icons.attach_file, size: 16),
                        label: Text(l.mainImportFile),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(l.mainClipboardSupport, style: TextStyle(fontSize: 11)),
                  if (pasteNotice.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          pasteNotice,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  if (importing) const LinearProgressIndicator(),
                  const SizedBox(height: 12),
                  _bodyEditor(context),
                  const SizedBox(height: 14),
                  if (_readOnly)
                    SelectableText(
                      '${l.mainCategoryPrompt}: $category\n${l.mainTaskStagePrompt}: $stage',
                    ),
                  if (_baseline?.versioned == null && !_readOnly)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: category,
                      decoration: InputDecoration(
                        labelText: l.mainCategoryPrompt,
                      ),
                      items: ['灵感', '进行中', '实验']
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(
                                s == '灵感'
                                    ? l.mainPageInbox
                                    : s == '进行中'
                                    ? l.mainPageProjects
                                    : l.mainPageLaboratory,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _readOnly
                          ? null
                          : (v) => setState(() {
                              _editGeneration++;
                              category = v!;
                              stage = category == '进行中'
                                  ? '推进中'
                                  : category == '实验'
                                  ? '待验证'
                                  : '待整理';
                              _captureDraftMetadata();
                            }),
                    ),
                  const SizedBox(height: 12),
                  ...attachments.map(
                    (item) => AttachmentTile(
                      attachment: item,
                      onRemove: importing || _readOnly
                          ? null
                          : () => setState(() {
                              attachments.remove(item);
                              _editGeneration++;
                              _captureDraftMetadata();
                            }),
                    ),
                  ),
                  if (category == '实验' || _readOnly) ...[
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('experiment-hypothesis'),
                      controller: hypothesis,
                      readOnly: importing || _readOnly,
                      focusNode: hypothesisFocus,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 5000,
                      decoration: InputDecoration(
                        labelText: l.mainHypothesisPrompt,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('experiment-conclusion'),
                      controller: conclusion,
                      readOnly: importing || _readOnly,
                      focusNode: conclusionFocus,
                      minLines: 2,
                      maxLines: 5,
                      maxLength: 10000,
                      decoration: InputDecoration(
                        labelText: l.mainObservationsPrompt,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (_baseline?.versioned == null)
                    CardTipsEditor(
                      key: const ValueKey('idea-todos'),
                      controller: todos,
                      enabled: !importing && !_readOnly,
                      focusNode: todosFocus,
                      title: l.mainTodosPrompt,
                    ),
                ],
              ),
          ),
        ),
        actions: [
          if (_readOnly && widget.recoveryRuntime != null)
            OutlinedButton(
              key: const ValueKey('idea-export-draft'),
              onPressed: importing ? null : _exportSavedDraft,
              child: Text(l.mainDraftJournalExport),
            ),
          if (_draftOwner?.hasUnresolvedImports == true)
            TextButton(
              key: const ValueKey('idea-inspect-draft-import'),
              onPressed: importing || saving ? null : _inspectDraftImport,
              child: Text(l.mainDraftHandoffRecoveryInspect),
            ),
          if (_canRecoverDraftWrite) ...[
            TextButton(
              key: const ValueKey('idea-inspect-draft-write'),
              onPressed: saving || importing || _draftOwner!.session.saving
                  ? null : () => _recoverDraftWrite(retry: false),
              child: Text(l.mainDraftWriteInspect),
            ),
            OutlinedButton(
              key: const ValueKey('idea-retry-draft-write'),
              onPressed: saving || importing || _draftOwner!.session.saving
                  ? null : () => _recoverDraftWrite(retry: true),
              child: Text(l.mainDraftWriteRetry),
            ),
          ],
          if (_submitFrozen ||
              _hasUnsavedSuccessor ||
              saveError.isNotEmpty ||
              _draftOwner?.session.dirty == true ||
              _draftOwner?.session.unknown == true)
            SizedBox(
              width: double.infinity,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 96),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_submitFrozen || _hasUnsavedSuccessor)
                        Text(
                          _submitFrozen
                              ? l.mainEditorPendingDraft
                              : l.mainEditorNewerDraft,
                          key: const ValueKey('idea-draft-status'),
                        ),
                      if (saveError.isNotEmpty)
                        Text(
                          saveError,
                          key: const ValueKey('idea-save-error'),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      if (_draftOwner case final owner?)
                        if (owner.session.dirty || owner.session.unknown)
                          Text(
                            owner.session.unknown
                                ? l.mainSaveUnknown
                                : owner.session.captureBlocked
                                ? l.mainSaveNotSubmitted
                                : owner.session.saving
                                ? l.mainSaving
                                : l.mainEditorNewerDraft,
                            key: const ValueKey('idea-durable-draft-status'),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          TextButton(
            onPressed: importing || saving
                ? null
                : () => Navigator.pop(context),
            child: Text(l.mainNotNow),
          ),
          if (_readOnly &&
              widget.recoveryRuntime is WorkbenchEditorDraftMaintenance)
            TextButton(
              key: const ValueKey('idea-retire-saved-draft'),
              onPressed: importing || saving ? null : _retireSavedDraft,
              child: Text(_journalRetirement?.unknown == true
                  ? l.mainDraftHandoffRecoveryInspect : l.mainDraftJournalRetire),
            ),
          if (_readOnly && widget.canResumeSavedDraft)
            FilledButton(
              key: const ValueKey('idea-resume-live-draft'),
              onPressed: importing || saving || _journalRetirement?.started == true
                  ? null : () => Navigator.pop(context, true),
              child: Text(
                widget.inspectSavedDraftResume
                    ? l.mainDraftHandoffRecoveryInspect
                    : l.mainEditorContinueDraft,
              ),
            ),
          if (!_readOnly)
            FilledButton(
              key: const ValueKey('idea-save'),
              // Keep focus while a save is pending. Disabling the focused Web
              // button returns focus to the autofocus title field and changes
              // its selection, falsely creating a successor draft. _save guards
              // repeated activation while saving; actual edits remain tracked.
              onPressed: importing ? null : _save,
              child: Text(
                saving
                    ? l.mainSaving
                    : _confirmedAwaitingContinuation != null
                    ? l.mainEditorContinueDraft
                    : _submitFrozen
                    ? (_draftOwner == null
                          ? l.mainRetrySave
                          : l.mainEditorContinueDraft)
                    : l.mainSaveIdea,
              ),
            ),
        ],
      ),
    ),
  ));
  }
}

class AmbientPainter extends CustomPainter {
  AmbientPainter(this.p);
  final Palette p;
  static (int, int, Float32List)? _grainCache;

  static void clearCache() => _grainCache = null;

  static Float32List _grainPoints(int w, int h) {
    final cached = _grainCache;
    if (cached != null && cached.$1 == w && cached.$2 == h) {
      return cached.$3;
    }
    const step = 9.0;
    final cols = ((w - 2) / step).ceil().clamp(0, 10000);
    final rows = ((h - 2) / step).ceil().clamp(0, 10000);
    final pts = Float32List(cols * rows * 2);
    final random = math.Random(19);
    var offset = 0;
    for (var y = 2.0; y < h; y += step) {
      for (var x = 2.0; x < w; x += step) {
        if (offset + 1 < pts.length) {
          pts[offset++] = x + random.nextDouble() * 2;
          pts[offset++] = y + random.nextDouble() * 2;
        }
      }
    }
    final trimmed = offset == pts.length ? pts : pts.sublist(0, offset);
    _grainCache = (w, h, trimmed);
    return trimmed;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (p.backdrop == BackgroundMode.transparent) return;
    if (p.backdrop == BackgroundMode.solid) {
      canvas.drawRect(Offset.zero & size, Paint()..color = p.solidColor);
      return;
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = p.background);
    if (p.backdrop == BackgroundMode.texture) {
      if (p.uiEffect?.enableAmbientGrain == false) return;
      final grain = Paint()
        ..color = p.ink.withValues(alpha: p.dark ? .075 : .085)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round;
      canvas.drawRawPoints(
        ui.PointMode.points,
        _grainPoints(size.width.ceil(), size.height.ceil()),
        grain,
      );
      return;
    }
    if (p.uiEffect?.enableAmbientGlow == false) return;
    void glow(Offset center, double radius, Color color) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              p.themeTint(color, .6).withValues(alpha: p.dark ? .25 : .42),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    glow(
      Offset(size.width * .53, size.height * .27),
      size.width * .44,
      const Color(0xFFC4ACEE),
    );
    glow(
      Offset(size.width * .95, size.height * .82),
      size.width * .37,
      const Color(0xFF90B4B1),
    );
    glow(
      Offset(size.width * .35, size.height * 1.03),
      size.width * .37,
      const Color(0xFFE6C3AB),
    );
    final line = Paint()
      ..color = p.accent.withValues(alpha: p.clear ? .10 : .045)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var i = 0; i < 5; i++) {
      final path = Path()
        ..moveTo(size.width * .1, size.height * .88 + i * 22)
        ..cubicTo(
          size.width * .48,
          size.height * .36 + i * 25,
          size.width * .72,
          size.height * 1.2 + i * 30,
          size.width * 1.1,
          size.height * .25 + i * 40,
        );
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(AmbientPainter oldDelegate) =>
      oldDelegate.p.theme != p.theme ||
      oldDelegate.p.mode != p.mode ||
      oldDelegate.p.backdrop != p.backdrop ||
      oldDelegate.p.solidTint != p.solidTint ||
      oldDelegate.p.grayscale != p.grayscale ||
      oldDelegate.p.lightness != p.lightness ||
      oldDelegate.p.customColor != p.customColor ||
      oldDelegate.p.themeColor != p.themeColor ||
      oldDelegate.p.uiEffect?.enableAmbientGrain !=
          p.uiEffect?.enableAmbientGrain ||
      oldDelegate.p.uiEffect?.enableAmbientGlow !=
          p.uiEffect?.enableAmbientGlow;
}

class OrbPainter extends CustomPainter {
  OrbPainter(this.p);
  final Palette p;
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .57, size.height * .52);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.47);
    final rect = Rect.fromCenter(center: Offset.zero, width: 196, height: 136);
    canvas.drawOval(
      rect.shift(const Offset(0, 19)),
      Paint()
        ..color = p
            .themeTint(const Color(0xFF706283), .6)
            .withValues(alpha: .15)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 21),
    );
    for (var i = 0; i < 16; i++) {
      final t = i / 15;
      final ring = Rect.fromCenter(
        center: Offset(0, -10 + t * 23),
        width: 202 - math.sin(t * math.pi) * 21,
        height: 133 - math.sin(t * math.pi) * 14,
      );
      canvas.drawOval(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..shader = SweepGradient(
            colors: [
              p.themeTint(const Color(0xFFE5DBF0), .6).withValues(alpha: .65),
              p.themeTint(const Color(0xFF967CAF), .6).withValues(alpha: .48),
              p.themeTint(const Color(0xFFD8E4DC), .6).withValues(alpha: .83),
              Colors.white.withValues(alpha: .94),
              p.themeTint(const Color(0xFFB1A1CA), .6).withValues(alpha: .6),
              p.themeTint(const Color(0xFFE5DBF0), .6).withValues(alpha: .65),
            ],
            transform: GradientRotation(t * .7),
          ).createShader(ring),
      );
    }
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, -8), width: 196, height: 128),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: .85),
    );
    canvas.restore();
    final star = Paint()
      ..color = p.accent.withValues(alpha: .5)
      ..strokeWidth = 1;
    final pos = Offset(center.dx + 88, center.dy - 85);
    canvas.drawLine(pos - const Offset(0, 6), pos + const Offset(0, 6), star);
    canvas.drawLine(pos - const Offset(6, 0), pos + const Offset(6, 0), star);
  }

  @override
  bool shouldRepaint(OrbPainter oldDelegate) =>
      oldDelegate.p.theme != p.theme ||
      oldDelegate.p.mode != p.mode ||
      oldDelegate.p.themeColor != p.themeColor ||
      oldDelegate.p.grayscale != p.grayscale ||
      oldDelegate.p.lightness != p.lightness;
}
