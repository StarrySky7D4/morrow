part of '../main.dart';

extension _WorkbenchCommands on _StudioState {
  void closeCompactSettings() {
    FocusManager.instance.primaryFocus?.unfocus();
    refreshPage(() => compactSettingsOpen = false);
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
    refreshPage(() => focusMode = !focusMode);
  }

  void _toggleCompactCards() {
    refreshPage(() => compactCards = !compactCards);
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
        refreshPage(() {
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
            refreshPage(() => sidebarExpanded = !sidebarExpanded);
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
              refreshPage(() => showAppearance = !showAppearance);
              persist();
            } else {
              FocusManager.instance.primaryFocus?.unfocus();
              refreshPage(() => compactSettingsOpen = true);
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
        refreshPage(() => inspectorTab = tab);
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

  void selectSection(WorkbenchPage value) => refreshPage(() {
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
            if (mounted) refreshPage(() => _queries.invalidate());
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
              style: TextButton.styleFrom(
                splashFactory: NoSplash.splashFactory,
              ),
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
}
