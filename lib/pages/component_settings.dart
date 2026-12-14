part of '../main.dart';

extension _ComponentSettings on _StudioState {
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
}
