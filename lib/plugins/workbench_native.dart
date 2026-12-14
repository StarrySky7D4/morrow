import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:capnproto_dart/capnproto_dart.dart';
import 'package:crypto/crypto.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:material_ui/material_ui.dart' show Color;
import 'package:morrow_i18n/locale_codes.dart';
import 'package:morrow_plugin_ui/online.dart';

import '../attachments/attachment.dart';
import '../fonts/font_choice.dart';
import '../main.dart' show Idea;
import '../media/texture_source.dart';
import '../save_recovery.dart';

import 'agent_session_codec_native.dart';
import 'agent_session_control.dart';
import 'agent_session_controller.dart';
import 'agent_session_native.dart';
import 'agent_session_workspace.dart';
import 'agent_task_discovery.dart';
import 'agent_wrapper_control.dart';
import 'agent_wrapper_models.dart';
import 'agent_wrapper_native.dart';
import 'blob_history_delivery_models.dart';
import 'blob_history_delivery_native.dart';
import 'blob_plan_models.dart';
import 'blob_plan_native.dart';
import 'blob_upload_history_models.dart';
import 'blob_upload_history_native.dart';
import 'blob_upload_models.dart';
import 'blob_upload_native.dart';
import 'card_changes_watch.dart';
import 'channel_task_codec_native.dart';
import 'channel_task_models.dart';
import 'channel_task_native.dart';
import 'codex_assist.dart' show WorkbenchCodexBundle;
import 'credential_manager.dart';
import 'directory_task_models.dart';
import 'directory_task_native.dart';
import 'editor_commit_proof.dart';
import 'editor_commit_proof_codec.dart';
import 'editor_draft.dart';
import 'editor_draft_assets.dart';
import 'editor_draft_codec.dart';
import 'editor_draft_import.dart';
import 'editor_draft_import_codec.dart';
import 'editor_draft_owner.dart';
import 'editor_draft_resume.dart';
import 'editor_draft_retirement.dart';
import 'editor_draft_review.dart';
import 'editor_draft_session.dart';
import 'editor_draft_submission.dart';
import 'editor_draft_workspace.dart';
import 'editor_recovery.dart';
import 'editor_session.dart';
import 'endpoint_control.dart';
import 'file_task_models.dart';
import 'file_task_native.dart';
import 'fs_watch_models.dart';
import 'fs_watch_native.dart';
import 'generated/host.capnp.dart' as host;
import 'generated/identity.dart' as contract;
import 'generated/workbench.capnp.dart' as wire;
import 'guest_mutation_models.dart';
import 'guest_mutation_native.dart';
import 'host_request.dart';
import 'io_task_codec_native.dart';
import 'io_task_control.dart';
import 'mutation_recovery_session.dart';
import 'mutation_task_models.dart';
import 'mutation_task_native.dart';
import 'oauth_accounts.dart';
import 'plugin_content_task.dart';
import 'plugin_library.dart';
import 'plugin_tools.dart';
import 'preferences_save_failure.dart';
import 'qualification_session_contract.dart';
import 'service_codec_native.dart';
import 'service_control.dart';
import 'service_run_codec_native.dart';
import 'service_run_control.dart';
import 'service_tls_identity_codec_native.dart';
import 'studio_native.dart';
import 'theme_package_import.dart';
import 'versioned_content.dart';
import 'versioned_content_codec.dart';
import 'versioned_content_scan.dart';
import 'versioned_editor.dart';
import 'versioned_editor_adapter.dart';
import 'versioned_idea_view.dart';
import 'workbench_backend.dart';
import 'workbench_channel.dart';
import 'workbench_channel_native.dart';
import 'workbench_channel_supervised.dart';
import 'workbench_device_files.dart';
import 'workbench_frame_buffer.dart';
import 'workbench_supervision.dart';

part 'service_business_routing_native.dart';
part 'versioned_content_native.dart';
part 'editor_recovery_native.dart';
part 'editor_draft_native.dart';
part 'editor_draft_owner_native.dart';
part 'editor_draft_review_native.dart';
part 'editor_draft_resume_native.dart';
part 'editor_draft_submission_native.dart';
part 'editor_draft_handoff_native.dart';
part 'editor_draft_handoff_proposal_native.dart';
part 'editor_draft_import_native.dart';
part 'versioned_editor_native.dart';
part 'versioned_workspace_native.dart';
part 'qualification_session_native.dart';

part 'workbench_native/transport.dart';
part 'workbench_native/agents.dart';
part 'workbench_native/plugins.dart';
part 'workbench_native/tasks.dart';
part 'workbench_native/services.dart';
part 'workbench_native/endpoints.dart';
part 'workbench_native/preferences.dart';
part 'workbench_native/content.dart';
part 'workbench_native/editor.dart';
part 'workbench_native/drafts.dart';

class RustWorkbench extends _WorkbenchTransport
    with
        _WorkbenchAgents,
        _WorkbenchPlugins,
        _WorkbenchTasks,
        _WorkbenchServices,
        _WorkbenchEndpoints,
        _WorkbenchPreferences,
        _WorkbenchContent,
        _WorkbenchEditor,
        _WorkbenchDrafts
    implements WorkbenchProtectionBackup, WorkbenchCodexBundle {
  RustWorkbench._(
    super.channel,
    super._cache, [
    super._nativeProcess,
    super._qualification,
    this._bundledPluginDirectory,
  ]) {
    channel.output.listen(_receive, onError: _fail, onDone: _ended);
    _stderrDone = channel.diagnostics.listen((bytes) {
      final remaining = 4096 - _stderr.length;
      if (remaining > 0) _stderr.addAll(bytes.take(remaining));
    }).asFuture<void>();
  }

  // Session-bound collaborators and content identity always refer to the
  // original workbench, including calls made from the capability mixins.
  @override
  RustWorkbench get _owner => this;

  static const maxPreferencesBytes = 4 * 1024 * 1024;
  static const _partBytes = 32768;

  final Directory? _bundledPluginDirectory;

  @override
  String? bundledCodexPackage(String name) {
    final directory = _bundledPluginDirectory;
    if (directory == null ||
        (name != 'codex-assist' && name != 'http-forward')) {
      return null;
    }
    return File.fromUri(directory.uri.resolve('$name.morrowplugin')).path;
  }

  QualificationSessionControl? _qualificationControl;
  QualificationSessionControl get qualificationSession {
    final selection = _qualification;
    if (selection == null || !selection.openCompleted) {
      throw StateError('Qualification requires the selected original open');
    }
    return _qualificationControl ??= QualificationSessionControl._(
      this,
      selection,
    );
  }

  @override
  late final RustStudioPlugin studio = RustStudioPlugin(this);
  @override
  bool writable = false;

  final _stderr = <int>[];
  late final Future<void> _stderrDone;
  String? maintenanceWarning;

  Future<void> _ended() async {
    try {
      await _stderrDone;
    } catch (_) {}
    int code;
    try {
      code = await channel.exitCode;
    } catch (error) {
      _fail(error);
      return;
    }
    final detail = utf8.decode(_stderr, allowMalformed: true).trim();
    _fail(StateError(detail.isEmpty ? '内容服务已退出 ($code)' : detail));
  }

  static Future<RustWorkbench> open({
    required String executable,
    required String package,
    required Directory directory,
    bool managed = false,
    void Function(RustWorkbench)? onStarted,
    String? supervisorExecutable,
    QualificationSessionConfiguration? qualification,
    void Function(WorkbenchStartupObservation)? onQualificationStartupFailure,
  }) async {
    // Compile barrier precedes all filesystem/process effects.
    qualification?.requireCompiled();
    if (qualification == null && onQualificationStartupFailure != null) {
      throw ArgumentError('Startup observation requires qualification mode');
    }
    final selection = qualification == null
        ? null
        : await _qualificationPreflight(
            qualification,
            executable: executable,
            package: package,
            directory: directory,
            supervisorExecutable: supervisorExecutable,
            managed: managed,
            onStarted: onStarted,
          );
    if (selection == null) await directory.create(recursive: true);
    final cache = Directory('${directory.path}/preview-cache');
    if (selection == null) await cache.create(recursive: true);
    final supervised = Platform.isWindows && supervisorExecutable != null;
    final supervisorSha =
        selection?.plan.supervisor.sha256 ??
        (supervised
            ? sha256
                  .convert(await File(supervisorExecutable).readAsBytes())
                  .toString()
            : null);
    final hostSha =
        selection?.plan.host.sha256 ??
        (supervised
            ? sha256.convert(await File(executable).readAsBytes()).toString()
            : null);
    final packageSha =
        selection?.plan.package.sha256 ??
        (supervised
            ? sha256.convert(await File(package).readAsBytes()).toString()
            : null);
    var canonicalProfile =
        selection?.canonicalProfile ??
        (supervised
            ? (await directory.resolveSymbolicLinks())
                  .replaceAll('\\', '/')
                  .toLowerCase()
            : '');
    if (canonicalProfile.startsWith('//?/unc/')) {
      canonicalProfile = '//${canonicalProfile.substring(8)}';
    } else if (canonicalProfile.startsWith('//?/')) {
      canonicalProfile = canonicalProfile.substring(4);
    }
    final expectedProfile = sha256
        .convert(utf8.encode(canonicalProfile))
        .toString();
    final process = await Process.start(
      selection?.plan.supervisor.path ??
          (supervised ? supervisorExecutable : executable),
      [
        if (supervised) ...[
          pid.toString(),
          selection?.plan.host.path ?? executable,
        ],
        if (managed) '--managed',
        managed
            ? directory.path
            : '${selection?.plan.profileRoot ?? directory.path}/workbench.db',
        selection?.plan.package.path ?? package,
        if (selection != null) ...selection.plan.configuration.trailer,
      ],
      environment: selection?.plan.configuration.environment,
    );
    void Function()? markQualificationStartupFailed;
    final result = RustWorkbench._(
      supervised
          ? SupervisedWorkbenchChannel(
              process,
              hostSha256: hostSha!,
              supervisorSha256: supervisorSha!,
              expectedProfile: expectedProfile,
              packageSha256: packageSha!,
              qualificationStartupObservationEnabled: selection != null,
              registerQualificationStartupFailure: selection == null
                  ? null
                  : (mark) => markQualificationStartupFailed = mark,
            )
          : NativeWorkbenchChannel(process),
      cache,
      process,
      selection,
      managed && Platform.isWindows
          ? File(selection?.plan.package.path ?? package).absolute.parent
          : null,
    );
    try {
      onStarted?.call(result);
      await result._call(
        host.Action.pageVersioned,
        configure: (r) => r.limit = 1,
      );
      if (selection != null) {
        if (selection.startup == null || !result._supportsPrivateControl) {
          throw StateError('Qualification startup delivery not validated');
        }
        selection.openCompleted = true;
      }
      return result;
    } catch (error, stack) {
      // Only this original startup catch marks the constructor-private channel.
      // No observer, public notifier or normal close can request quarantine.
      markQualificationStartupFailed?.call();
      // Startup failures normally also make the child exit nonzero. Cleanup
      // must not replace the actionable key/identity/library error with that
      // secondary exit status. close() still waits for the process to exit.
      if (selection != null && onQualificationStartupFailure != null) {
        await observeWorkbenchStartupFailure(
          primaryFailure: error,
          capture:
              ({
                required stage,
                required primaryFailure,
                secondaryCloseFailure,
                observerFailure,
              }) => (result.channel as SupervisedWorkbenchChannel)
                  .qualificationStartupObservation(
                    stage: stage,
                    primaryFailure: primaryFailure,
                    secondaryCloseFailure: secondaryCloseFailure,
                    observerFailure: observerFailure,
                  ),
          observe: onQualificationStartupFailure,
          closeOriginal: result.close,
        );
      } else if (onStarted == null) {
        try {
          await result.close();
        } catch (_) {}
      } else {
        // The session owner observes the actual process while recovery renders.
        unawaited(result.close().catchError((Object _) {}));
      }
      Error.throwWithStackTrace(error, stack);
    }
  }

  /// Connect the shared controller to an already opened device-local host.
  /// Startup failure closes that owner; it never retries or initializes a library.
  static Future<RustWorkbench> connect(
    WorkbenchChannel channel, {
    Directory? cache,
  }) async {
    final result = RustWorkbench._(channel, cache);
    try {
      await result._call(
        host.Action.pageVersioned,
        configure: (r) => r.limit = 1,
      );
      return result;
    } catch (error, stack) {
      try {
        await result.close();
      } catch (_) {}
      Error.throwWithStackTrace(error, stack);
    }
  }

  @override
  Future<void> backupProtection(String destination) async {
    await _call(
      host.Action.backupProtection,
      configure: (r) => r.selectedPath = destination,
    );
  }

  @override
  Future<void> backupSnapshot(String destination) async {
    await _call(
      host.Action.backupSnapshot,
      requestTimeout: const Duration(minutes: 30),
      configure: (r) => r.selectedPath = destination,
    );
  }

  static Future<void> restoreSnapshot({
    required String executable,
    required String archive,
    required Directory destination,
  }) async {
    final result = await Process.run(executable, [
      '--restore-snapshot',
      archive,
      destination.path,
    ]);
    if (result.exitCode != 0) throw StateError(result.stderr.toString().trim());
  }

  static Future<void> activateLibrary({
    required String executable,
    required Directory root,
    required Directory selected,
  }) async {
    final result = await Process.run(executable, [
      '--activate-library',
      root.path,
      selected.path,
    ]);
    if (result.exitCode != 0) throw StateError(result.stderr.toString().trim());
  }

  /// The host verifies and restores protected bytes. Dart never loads secret material.
  static Future<void> restoreKey({
    required String executable,
    required Directory directory,
    required String selected,
    bool managed = false,
  }) async {
    final result = await Process.run(executable, [
      managed ? '--restore-active-key' : '--restore-key',
      managed ? directory.path : '${directory.path}/workbench.db',
      selected,
    ]);
    if (result.exitCode != 0) {
      final detail = result.stderr.toString().trim();
      throw StateError(detail.isEmpty ? '恢复未完成，请重新打开内容库核对。' : detail);
    }
  }

  static MessageReader readMessage(
    Uint8List bytes, {
    int maxBytes = 128 * 1024,
  }) {
    if (bytes.length < 8 || bytes.length > maxBytes) {
      throw const FormatException('消息长度');
    }
    final view = ByteData.sublistView(bytes);
    final count = view.getUint32(0, Endian.little) + 1;
    if (count > 512) throw const FormatException('分段数量');
    var total = ((count + 2) ~/ 2) * 8;
    if (total > bytes.length) throw const FormatException('分段头');
    for (var i = 0; i < count; i++) {
      total += view.getUint32(4 + i * 4, Endian.little) * 8;
      if (total > bytes.length) throw const FormatException('分段长度');
    }
    if (total != bytes.length) throw const FormatException('多余消息');
    return MessageReader.deserialize(
      bytes,
      MessageReaderOptions(
        traversalLimitInWords: maxBytes ~/ 8,
        nestingLimit: 20,
        maxSegments: 512,
      ),
    );
  }

  static bool _same(List<int>? a, List<int> b) =>
      a != null &&
      a.length == b.length &&
      List.generate(b.length, (i) => a[i] == b[i]).every((v) => v);

  Future<void> close() {
    if (_draftResumes.values.any((attempt) => attempt.blocksClose)) {
      return Future.error(
        StateError('Resolve the original draft resume before host EOF'),
      );
    }
    if (_draftOwners.isNotEmpty &&
        (_draftWorkspace?.disposed != true ||
            _draftOwners.any((owner) => !owner.captureClosed))) {
      return Future.error(
        StateError('Capture and detach drafts before host EOF'),
      );
    }
    return _closingProcess ??= _closeProcess();
  }

  Future<void> _closeProcess() async {
    // Seal local presentation synchronously. This is not remote detach or join.
    CardChangesWatch.closeFor(this);
    _agentSessions?.dispose();
    Object? failure;
    StackTrace? failureStack;
    try {
      // Finish requests already accepted by the serialized channel before EOF.
      await _queue;
    } catch (error, stack) {
      failure = error;
      failureStack = stack;
    }
    try {
      await channel.closeInput();
    } catch (error, stack) {
      failure ??= error;
      failureStack ??= stack;
    }
    // EOF asks the CLI to stop and join its actual worker. A stop request is not
    // proof of exit, and forcibly killing it after five seconds loses the owner.
    final code = await channel.exitCode;
    try {
      await _stderrDone;
    } catch (error, stack) {
      failure ??= error;
      failureStack ??= stack;
    }
    // Only this host session's exported preview files are removed. A live
    // workspace view may still use its file until the host itself is closed.
    for (final path in _sessionPreviewFiles) {
      try {
        await File(path).delete();
      } catch (_) {}
    }
    _sessionPreviewFiles.clear();
    _deviceFiles?.releaseDevicePreviews();
    _workspaceAssetCache.clear();
    _assets.clear();
    if (code != 0) {
      throw StateError('Content service shutdown failed ($code)');
    }
    if (failure != null) {
      Error.throwWithStackTrace(failure, failureStack!);
    }
    // These are original import inputs, not disposable previews. Keep them
    // through unresolved imports and failed host shutdowns for their owner.
    for (final path in _draftInputFiles.toList()) {
      await File(path).delete();
      _draftInputFiles.remove(path);
    }
  }
}
