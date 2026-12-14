part of '../main.dart';

extension _WorkbenchLayout on _StudioState {
  Widget _buildWorkspace(BuildContext context) {
    final s = WorkbenchStrings.of(context);
    final layout =
        LayoutPluginScope.of(context)?.effectiveLayout ??
        UiLayoutSpec.defaultPreset;
    return CallbackShortcuts(
      bindings: {
        if (compactSettingsOpen)
          const SingleActivator(LogicalKeyboardKey.escape): closeCompactSettings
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
            if (p.liquidCanvas &&
                !p.overridesMaterials &&
                p.liquidRefractionEnabled)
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
                    builder: (context, constraints) => _responsiveWorkspace(
                      context,
                      constraints.biggest,
                      layout,
                      s,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _responsiveWorkspace(
    BuildContext context,
    Size viewport,
    UiLayoutSpec layout,
    WorkbenchStrings s,
  ) {
    final width = viewport.width;
    final desktop = width >= 1050;
    _hasDesktopRail = desktop;
    final sidebar = width >= 760;
    final inspectorWidth = codexFace && canUseCodexCards
        ? codexWidth(width)
        : layout.inspectorWidth;
    final showInspector = desktop && showAppearance && !focusMode;

    final railPanel = sidebar
        ? _navigationRail(layout, desktop: desktop)
        : null;
    final inspectorPanel = desktop
        ? _inspectorPanel(layout, inspectorWidth, expanded: showInspector)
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
          padding: EdgeInsets.all(desktop ? layout.pagePadding : 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (railPanel != null &&
                  layout.railPosition == WorkbenchRailPosition.left)
                railPanel,
              if (inspectorPanel != null &&
                  layout.inspectorSide == WorkbenchInspectorSide.left)
                inspectorPanel,
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _cardWorkspace(
                      desktop: desktop,
                      sidebar: sidebar,
                      rightInspector:
                          layout.inspectorSide == WorkbenchInspectorSide.right
                          ? inspectorPanel
                          : null,
                    ),
                    if (layout.showFooterOverlay)
                      _workbenchFooter(
                        context,
                        desktop: desktop,
                        sidebar: sidebar,
                        inset:
                            showInspector &&
                                layout.inspectorSide ==
                                    WorkbenchInspectorSide.right
                            ? inspectorWidth
                            : 0,
                      ),
                    if (_floatingWindows.isNotEmpty) _floatingLayer(viewport),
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

                    if (focusMode) _exitFocusButton(s),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navigationRail(UiLayoutSpec layout, {required bool desktop}) =>
      CollapsiblePanel(
        key: const ValueKey('sidebar-panel'),
        expanded: !focusMode,
        axis: Axis.horizontal,
        child: Padding(
          padding: EdgeInsets.only(
            left: layout.railPosition == WorkbenchRailPosition.right
                ? (desktop ? 20 : 14)
                : 0,
            right: layout.railPosition == WorkbenchRailPosition.left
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
            expandedWidth: desktop ? layout.railExpandedWidth : null,
            compactWidth: layout.railCompactWidth,
            showCornerTips: layout.showCornerTips,
            alignRight: layout.railPosition == WorkbenchRailPosition.right,
            onSelectPage: selectSection,
            onToggleExpanded: () {
              refreshPage(() => sidebarExpanded = !sidebarExpanded);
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
      );

  Widget _inspectorPanel(
    UiLayoutSpec layout,
    double inspectorWidth, {
    required bool expanded,
  }) => CollapsiblePanel(
    key: const ValueKey('settings-side-panel'),
    expanded: expanded,
    axis: Axis.horizontal,
    extent: inspectorWidth,
    child: Padding(
      padding: EdgeInsets.only(
        left: layout.inspectorSide == WorkbenchInspectorSide.right ? 20 : 0,
        right: layout.inspectorSide == WorkbenchInspectorSide.left ? 20 : 0,
      ),
      child: sideFaces(compactSettingsOpen, _buildInspector(compact: false)),
    ),
  );

  Widget _cardWorkspace({
    required bool desktop,
    required bool sidebar,
    required Widget? rightInspector,
  }) => Column(
    children: [
      _commandBar(desktop: desktop, sidebar: sidebar),
      if (widget.onImportLegacyCards != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: menuWritable ? _importLegacyCards : null,
            icon: const Icon(Icons.copy_all_outlined, size: 18),
            label: Text(_legacyImportLabel),
          ),
        ),
      if (widget.workbench != null && !widget.workbench!.writable) ...[
        const SizedBox(height: 12),
        readOnlyNotice(),
      ],
      const SizedBox(height: 16),
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: workspaceViewport(desktop: desktop, sidebar: sidebar),
            ),
            ?rightInspector,
          ],
        ),
      ),
    ],
  );

  Widget _commandBar({required bool desktop, required bool sidebar}) =>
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
              refreshPage(() {
                focusMode = false;
                showAppearance = true;
              });
            } else {
              refreshPage(() => showAppearance = !showAppearance);
            }
            persist();
          } else {
            FocusManager.instance.primaryFocus?.unfocus();
            refreshPage(() => compactSettingsOpen = true);
          }
        },
        onToggleFocusMode: _toggleFocusMode,
        onToggleCompactCards: _toggleCompactCards,
        onOpenCommandPalette: _openCommandPalette,
        onCreateIdea: createIdea,
        onClearSearch: () => refreshPage(() {
          search.clear();
          query = '';
        }),
        wrapSearchInteractions: (child) =>
            componentInteractions('search', child),
        recoveryControl: _recoveryControl(),
      );

  Widget _workbenchFooter(
    BuildContext context, {
    required bool desktop,
    required bool sidebar,
    required double inset,
  }) => AnimatedPositioned(
    duration: desktop ? workbenchDuration(context, 280) : Duration.zero,
    curve: WorkbenchCurves.emphasized,
    left: 0,
    right: inset,
    bottom: sidebar || focusMode ? 0 : 72,
    child: componentInteractions(
      'footer',
      FooterOverlay(
        music: music,
        timer: TimerScope.of(context),
        schedule: SchedulePreferencesScope.of(context),
        countdown: CountdownScope.of(context),
        reminders: _footerReminders,
        onTapTimer: () => _openFloatingWidget('timer'),
        onTapSchedule: _focusScheduleDate,
        onTapCard: _openCardById,
      ),
    ),
  );

  Widget _floatingLayer(Size viewport) => Positioned.fill(
    child: FloatingWidgetLayer(
      palette: p,
      windows: _floatingWindows,
      viewportSize: viewport,
      canDetach: (_) => _detachedBridge.supportedPlatform,
      contentBuilder: _buildFloatingWidgetContent,
      onMove: _moveFloatingWidget,
      onResize: _resizeFloatingWidget,
      onFocus: _focusFloatingWidget,
      onDetach: (id) {
        final idx = _floatingWindows.indexWhere((w) => w.id == id);
        final relPos = idx >= 0 ? _floatingWindows[idx].offset : null;
        _closeFloatingWidget(id);
        _detachNativeWidget(id, relPos: relPos);
      },
      onDragEnd: _handleFloatingDragEnd,
      onClose: _closeFloatingWidget,
    ),
  );

  Widget _exitFocusButton(WorkbenchStrings s) => Positioned(
    right: 8,
    bottom: 10,
    child: Tooltip(
      message: s.exitFocusTooltip,
      child: FilledButton.tonalIcon(
        key: const ValueKey('exit-focus-pill'),
        onPressed: _toggleFocusMode,
        icon: const Icon(Icons.fullscreen_exit_rounded, size: 16),
        label: Text(s.actionFocusOff, style: const TextStyle(fontSize: 11)),
      ),
    ),
  );
}
