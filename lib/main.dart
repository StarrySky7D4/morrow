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

part 'app/morrow_app.dart';
part 'content/idea.dart';
part 'editor/card_sessions.dart';
part 'editor/detached_editor.dart';
part 'editor/detached_idea_draft.dart';
part 'editor/draft_actions.dart';
part 'editor/editor_fields.dart';
part 'editor/new_idea_dialog.dart';
part 'editor/recovery_actions.dart';
part 'pages/appearance_panel.dart';
part 'pages/background_controls.dart';
part 'pages/card_details.dart';
part 'pages/card_mutations.dart';
part 'pages/card_order.dart';
part 'pages/card_projection.dart';
part 'pages/card_viewport.dart';
part 'pages/codex_cards.dart';
part 'pages/component_menus.dart';
part 'pages/component_settings.dart';
part 'pages/legacy_cards.dart';
part 'pages/quick_capture.dart';
part 'pages/schedule_actions.dart';
part 'pages/studio.dart';
part 'pages/widget_windows.dart';
part 'pages/workbench_commands.dart';
part 'pages/workbench_layout.dart';
part 'pages/workspace_pages.dart';
part 'ui/background_painters.dart';
part 'ui/little_task.dart';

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
