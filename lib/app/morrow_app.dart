part of '../main.dart';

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
          shape: RoundedRectangleBorder(borderRadius: palette.borderRadius(16)),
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
