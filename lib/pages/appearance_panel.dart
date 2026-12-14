part of '../main.dart';

extension _AppearancePanel on _StudioState {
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
                    refreshPage(() => compactSettingsOpen = true);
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
          ..._materialControls(),
          ..._paletteControls(),
          ..._cornerControls(),
          ..._backgroundControls(),
        ],
      ),
    ),
  );

  List<Widget> _materialControls() => [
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
  ];

  List<Widget> _paletteControls() => [
    const SizedBox(height: 22),
    label(l.mainThemeTone),
    const SizedBox(height: 12),
    Row(
      children: StudioTheme.values
          .where((theme) => p.uiTheme == null || theme != StudioTheme.custom)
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
        onPressed: () => refreshPage(() => showCustomTone = !showCustomTone),
        child: Row(
          children: [
            Expanded(
              child: Text(
                showCustomTone ? l.mainHideCustomTone : l.mainAdjustCustomTone,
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
  ];

  List<Widget> _cornerControls() => [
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
      Text(l.mainSquareCorners, style: TextStyle(fontSize: 9, color: p.muted)),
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
  ];

  Widget label(String text) =>
      Text(text, style: TextStyle(fontSize: 10, color: p.muted));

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
          refreshPage(() => showCustomTone = false);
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
}
