part of '../main.dart';

extension _BackgroundControls on _StudioState {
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
    refreshPage(() => backgroundSound = value);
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
                  refreshPage(() => backgroundAudible = value);
                }
                music.setBlocked(value);
              },
              onError: (error) {
                if (mounted &&
                    p.texture?.location == source.location &&
                    mediaError != error) {
                  refreshPage(() {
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
    refreshPage(() => importing = !online);
    try {
      final source = online
          ? await showStudioDialog<TextureSource>(
              context: context,
              builder: (_) => const TextureLinkDialog(),
            )
          : await TextureRepository.pick();
      if (source != null && mounted) {
        refreshPage(() => mediaError = null);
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
      if (mounted) refreshPage(() => importing = false);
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

  List<Widget> _backgroundControls() => [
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
        subtitle: Text(l.mainLiquidAllCanvases, style: TextStyle(fontSize: 10)),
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
                                  p.customColor == null && p.solidTint == index
                                  ? p.accent
                                  : p.line,
                              width:
                                  p.customColor == null && p.solidTint == index
                                  ? 2.0
                                  : 1.5,
                            ),
                          ),
                          child: p.customColor == null && p.solidTint == index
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
                  icon: Icon(Icons.palette_outlined, size: 16, color: p.accent),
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
                      icon: const Icon(Icons.upload_file_outlined, size: 15),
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
                          onPressed: () => widget.onPlaying(!p.mediaPlaying),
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
                            refreshPage(() => mediaError = null);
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
          Icon(Icons.check_circle_outline_rounded, size: 12, color: p.accent),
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
  ];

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
}
