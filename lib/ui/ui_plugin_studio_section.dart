import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance.dart';
import '../theme_plugins/theme_plugin_controller.dart';
import '../ui_plugins/effect_plugin_controller.dart';
import '../ui_plugins/layout_plugin_controller.dart';
import '../ui_plugins/ui_effect_spec.dart';
import '../ui_plugins/ui_plugin_controller.dart';
import '../ui_plugins/ui_layout_spec.dart';
import 'workbench_strings.dart';

String _hexRgb(Color color) {
  final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
  return '#${argb.substring(2).toUpperCase()}';
}

/// Unified controls for the orthogonal Layout & Effect UI plugin slots,
/// built-in presets, Eco low-overhead mode, and Figma / plugin JSON export.
class UiPluginStudioSection extends StatefulWidget {
  const UiPluginStudioSection({super.key, required this.palette});

  final Palette palette;

  @override
  State<UiPluginStudioSection> createState() => _UiPluginStudioSectionState();
}

class _UiPluginStudioSectionState extends State<UiPluginStudioSection> {
  bool _copiedSpec = false;

  Future<void> _copyUiSpecBundle(
    BuildContext context,
    LayoutPluginController? layoutController,
    EffectPluginController? effectController,
  ) async {
    final p = widget.palette;
    final themeController = ThemePluginScope.of(context);
    final layout =
        layoutController?.effectiveLayout ?? UiLayoutSpec.defaultPreset;
    final effect =
        effectController?.effectiveEffect ?? UiEffectSpec.defaultPreset;
    final bundle = <String, dynamic>{
      'schema': 'morrow.ui.bundle.v1',
      'theme': {
        'mode': p.dark ? 'dark' : 'light',
        if (themeController?.plugin != null)
          'pluginId': themeController!.plugin!.id,
        'tokens': {
          'background': _hexRgb(p.background),
          'surface': _hexRgb(p.surface),
          'ink': _hexRgb(p.ink),
          'muted': _hexRgb(p.muted),
          'accent': _hexRgb(p.accent),
          'line': _hexRgb(p.line),
        },
        'glassMode': p.mode.name,
        'visualStyle': p.visualStyle.name,
      },
      'layout': layout.toJson(),
      'effect': effect.toJson(),
    };
    await Clipboard.setData(
      ClipboardData(text: const JsonEncoder.withIndent('  ').convert(bundle)),
    );
    if (!mounted) return;
    setState(() => _copiedSpec = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final locale = Localizations.localeOf(context);
    final s = WorkbenchStrings.of(context);
    final layoutController = LayoutPluginScope.of(context);
    final effectController = EffectPluginScope.of(context);
    final layouts = layoutController?.view;
    final effects = effectController?.view;
    final layout =
        layoutController?.effectiveLayout ?? UiLayoutSpec.defaultPreset;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(color: p.line, height: 24),
        Text(
          s.uiPluginsTitle,
          style: TextStyle(color: p.ink, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          s.uiPluginsSubtitle,
          style: TextStyle(color: p.muted, fontSize: 11, height: 1.4),
        ),
        if (layoutController != null && layouts != null) ...[
          const SizedBox(height: 14),
          Text(
            s.layoutSectionTitle,
            style: TextStyle(
              color: p.ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            s.layoutSummary(
              layout.railPosition.name,
              layout.maxGridColumns,
              layout.cardDensity.name,
            ),
            style: TextStyle(color: p.muted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in UiLayoutSpec.builtinPresets)
                ChoiceChip(
                  key: ValueKey('layout-preset-${preset.id}'),
                  label: Text(
                    preset.name(locale),
                    style: const TextStyle(fontSize: 11),
                  ),
                  selected:
                      !layouts.hasEnabled &&
                      layoutController.preset.id == preset.id,
                  onSelected: layoutController.busy
                      ? null
                      : (_) => layoutController.selectPreset(
                          preset.id,
                          displayed: layouts,
                        ),
                ),
            ],
          ),
          for (final entry in layouts.entries) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              key: ValueKey('layout-plugin-${entry.id}'),
              onPressed:
                  layoutController.busy || !entry.available || entry.enabled
                  ? null
                  : () =>
                        layoutController.activate(entry.id, displayed: layouts),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      entry.enabled
                          ? Icons.check_circle_outline
                          : Icons.view_quilt_outlined,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${entry.name} · ${entry.version}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (layouts.hasEnabled) ...[
            const SizedBox(height: 6),
            if (layoutController.externalActive)
              Text(
                s.layoutExternalActive,
                style: TextStyle(color: p.accent, fontSize: 11),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('layout-plugin-deactivate'),
                onPressed: layoutController.busy
                    ? null
                    : () => layoutController.deactivate(displayed: layouts),
                child: Text(s.layoutDisableExternal),
              ),
            ),
          ],
          if (layoutController.busy) ...[
            const SizedBox(height: 6),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (layoutController.error != null) ...[
            const SizedBox(height: 6),
            Text(
              layoutController.error is UiPluginSelectionChanged
                  ? s.pluginSelectionChanged
                  : s.layoutErrorNotice,
              key: const ValueKey('layout-plugin-error'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 11,
              ),
            ),
          ],
        ],
        if (effectController != null && effects != null) ...[
          const SizedBox(height: 14),
          Text(
            s.effectSectionTitle,
            style: TextStyle(
              color: p.ink,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile.adaptive(
              key: const ValueKey('ui-effect-eco-toggle'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                s.effectEcoTitle,
                style: TextStyle(color: p.ink, fontSize: 11),
              ),
              subtitle: Text(
                effectController.ecoEffective && !effectController.ecoOverride
                    ? s.effectEcoPresetNotice
                    : s.effectEcoSubtitle,
                style: TextStyle(color: p.muted, fontSize: 10),
              ),
              value: effectController.ecoOverride,
              onChanged: effectController.busy
                  ? null
                  : effectController.setEcoMode,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in UiEffectSpec.builtinPresets)
                ChoiceChip(
                  key: ValueKey('effect-preset-${preset.id}'),
                  label: Text(
                    preset.name(locale),
                    style: const TextStyle(fontSize: 11),
                  ),
                  selected:
                      !effects.hasEnabled &&
                      effectController.preset.id == preset.id,
                  onSelected: effectController.busy
                      ? null
                      : (_) => effectController.selectPreset(
                          preset.id,
                          displayed: effects,
                        ),
                ),
            ],
          ),
          for (final entry in effects.entries) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              key: ValueKey('effect-plugin-${entry.id}'),
              onPressed:
                  effectController.busy || !entry.available || entry.enabled
                  ? null
                  : () =>
                        effectController.activate(entry.id, displayed: effects),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Icon(
                      entry.enabled
                          ? Icons.check_circle_outline
                          : Icons.auto_awesome_outlined,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${entry.name} · ${entry.version}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (effects.hasEnabled)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey('effect-plugin-deactivate'),
                onPressed: effectController.busy
                    ? null
                    : () => effectController.deactivate(displayed: effects),
                child: Text(s.effectDisableExternal),
              ),
            ),
          if (effectController.busy) ...[
            const SizedBox(height: 6),
            const LinearProgressIndicator(minHeight: 2),
          ],
          if (effectController.error != null) ...[
            const SizedBox(height: 6),
            Text(
              effectController.error is UiPluginSelectionChanged
                  ? s.pluginSelectionChanged
                  : s.effectErrorNotice,
              key: const ValueKey('effect-plugin-error'),
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 11,
              ),
            ),
          ],
        ],
        const SizedBox(height: 14),
        OutlinedButton(
          key: const ValueKey('ui-plugin-copy-spec'),
          onPressed: () =>
              _copyUiSpecBundle(context, layoutController, effectController),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.data_object_rounded, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.uiSpecCopyButton,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_copiedSpec) ...[
          const SizedBox(height: 6),
          Text(
            s.uiSpecCopiedNotice,
            key: const ValueKey('ui-plugin-copied-notice'),
            style: TextStyle(color: p.accent, fontSize: 11),
          ),
        ],
      ],
    );
  }
}
