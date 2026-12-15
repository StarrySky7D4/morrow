part of '../main.dart';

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
  CodexSessions get codexBook => _codexSessions ??= CodexSessions(
    widget.androidCodexDirectory ?? widget.libraryDirectory,
  );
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

  final Map<String, Offset> _detachedWidgetRelPos = {};

  WorkbenchBackend? _pluginBusyOwner;
  final _pendingVersioned = <String, _VersionedUiIntent>{};
  final _knownContentRevisions = <String, BigInt>{};
  int _contentGeneration = 0;

  late final _queries = QueryCoordinator(
    onChanged: () {
      if (mounted) setState(() {});
    },
  );
  bool _searchComposing = false;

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
  List<ScheduleCardOption>? _scheduleCards;
  Locale? _scheduleLocale;
  List<Idea> get visibleIdeas =>
      _frameIdeas ??= applyCardOrder(_calculateVisibleIdeas());

  ({
    int inbox,
    int activeProjects,
    int totalProjects,
    int experiments,
    int favorites,
  })?
  _frameCounts;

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
    _scheduleCards = null;
    _localViews.clear();
    widget.onSave(snapshot());
  }

  void _publishCardProjection() {
    _scheduleCards = null;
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
    _scheduleCards = null;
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
    final locale = Localizations.localeOf(context);
    if (_scheduleLocale != locale) {
      _scheduleLocale = locale;
      _scheduleCards = null;
    }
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
      _scheduleCards = null;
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

  Future<Idea> versionedChange(Idea idea, Object command, {int? position}) =>
      _applyVersionedChange(idea, command, position: position);

  Future<Idea?> pluginChange(
    PluginAction action,
    Idea idea, {
    String text = '',
    bool flag = false,
    int? position,
  }) => _applyPluginChange(
    action,
    idea,
    text: text,
    flag: flag,
    position: position,
  );

  Future<void> openIdea(
    Idea idea, {
    String? initialAction,
    DetachedIdeaDraft? initialDraft,
    CodexProposal? codexDraft,
  }) => _showIdea(
    idea,
    initialAction: initialAction,
    initialDraft: initialDraft,
    codexDraft: codexDraft,
  );

  @override
  Widget build(BuildContext context) {
    _frameIdeas = null;
    _frameCounts = null;
    return _buildWorkspace(context);
  }
}
