import 'editor_commit_proof.dart';
import 'editor_commit_proof_codec.dart';
import 'editor_recovery.dart';
import 'editor_draft.dart';
import 'editor_draft_owner.dart';
import 'editor_draft_review.dart';
import 'editor_draft_resume.dart';
import 'editor_draft_submission.dart';
import 'editor_draft_retirement.dart';
import 'editor_draft_assets.dart';
import 'editor_draft_session.dart';
import 'editor_draft_workspace.dart';
import 'editor_draft_codec.dart';
import 'editor_draft_import.dart';
import 'editor_draft_import_codec.dart';
import 'versioned_content.dart';
import 'versioned_content_scan.dart';
import 'versioned_idea_view.dart';
import 'versioned_editor.dart';
import 'versioned_editor_adapter.dart';
import 'versioned_content_codec.dart';
import 'editor_session.dart';
import 'plugin_tools.dart';
import 'plugin_library.dart';
import 'plugin_content_task.dart';
import 'agent_wrapper_models.dart';
import 'agent_wrapper_control.dart';
import 'agent_wrapper_native.dart';
import 'agent_session_control.dart';
import 'agent_session_native.dart';
import 'agent_session_codec_native.dart';
import 'agent_task_discovery.dart';
import 'agent_session_workspace.dart';
import 'agent_session_controller.dart';
import 'qualification_session_contract.dart';
import 'codex_assist.dart' show WorkbenchCodexBundle;
import 'credential_manager.dart';
import 'oauth_accounts.dart';
import 'endpoint_control.dart';
import 'service_control.dart';
import 'service_codec_native.dart';
import 'service_run_control.dart';
import 'service_run_codec_native.dart';
import 'service_tls_identity_codec_native.dart';
import 'io_task_control.dart';
import 'io_task_codec_native.dart';
import 'file_task_models.dart';
import 'file_task_native.dart';
import 'fs_watch_models.dart';
import 'fs_watch_native.dart';
import 'directory_task_models.dart';
import 'directory_task_native.dart';
import 'blob_upload_models.dart';
import 'blob_upload_history_models.dart';
import 'blob_upload_history_native.dart';
import 'blob_history_delivery_models.dart';
import 'blob_history_delivery_native.dart';
import 'blob_upload_native.dart';
import 'blob_plan_models.dart';
import 'blob_plan_native.dart';
import 'channel_task_models.dart';
import 'channel_task_native.dart';
import 'card_changes_watch.dart';
import 'channel_task_codec_native.dart';
import 'mutation_task_models.dart';
import 'mutation_task_native.dart';
import 'guest_mutation_models.dart';
import 'guest_mutation_native.dart';
import 'mutation_recovery_session.dart';
import 'host_request.dart';
import 'workbench_channel.dart';
import 'workbench_device_files.dart';
import 'theme_package_import.dart';
import 'workbench_channel_native.dart';
import 'workbench_channel_supervised.dart';
import 'workbench_supervision.dart';
import 'package:morrow_plugin_ui/online.dart';
import 'studio_native.dart';
import 'dart:async';
import 'package:morrow_i18n/locale_codes.dart';
import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import '../save_recovery.dart';
import 'dart:math' show Random;
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:capnproto_dart/capnproto_dart.dart';
import 'package:material_ui/material_ui.dart' show Color;
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../main.dart' show Idea;
import '../fonts/font_choice.dart';
import 'preferences_save_failure.dart';
import '../attachments/attachment.dart';
import '../media/texture_source.dart';
import 'workbench_backend.dart';
import 'generated/host.capnp.dart' as host;
import 'generated/workbench.capnp.dart' as wire;
import 'generated/identity.dart' as contract;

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

/// Decode package declarations for display only; no live authority is granted.
@visibleForTesting
PluginLibraryEntry decodePluginLibraryEntry(host.PluginEntryReader row) {
  List<String> texts(Iterable<String?>? values) => [
    for (final value in values ?? <String?>[])
      if (value != null) value else throw const FormatException('插件资料不完整'),
  ];
  if (!row.fsWatchSupported &&
      (row.fsWatchMaxFrames != 0 ||
          row.fsWatchMaxWireBytesBigInt != BigInt.zero ||
          row.fsWatchMaxWindowMs != 0)) {
    throw const FormatException('Observation ceilings without declaration');
  }
  return PluginLibraryEntry(
    id: row.packageId ?? '',
    name: row.name ?? '',
    version: row.packageVersion ?? '',
    digest: Uint8List.fromList(row.digest ?? []),
    enabled: row.enabled,
    builtin: row.builtin,
    available: row.available,
    declared: texts(row.declared),
    approved: texts(row.approved),
    declaredIo: texts(row.declaredIo),
    approvedIo: texts(row.approvedIo),
    ioHandlers: texts(row.ioHandlers),
    channelSupported: row.channelSupported,
    channelHandlers: texts(row.channelHandlers),
    channelKinds: [
      for (final kind in row.channelKinds ?? <int>[])
        if (kind == 1 || kind == 2)
          ChannelSourceKind.values[kind - 1]
        else
          throw const FormatException('Unknown package channel kind'),
    ],
    channelBudget: row.channelBudget == null
        ? null
        : ChannelTaskCodec.hostBudget(row.channelBudget!),
    mutationSupported: row.mutationSupported,
    contentTaskSupported: row.contentTaskSupported,
    changesMetadataSupported: row.changesMetadataSupported,
    directorySupported: row.directorySupported,
    fsWatchSupported: row.fsWatchSupported,
    fsWatchApproved: row.fsWatchApproved,
    fsWatchHandlers: texts(row.fsWatchHandlers),
    fsWatchLimits: row.fsWatchSupported
        ? FsWatchLimits(
            frames: row.fsWatchMaxFrames,
            wireBytes: row.fsWatchMaxWireBytesBigInt,
            windowMs: row.fsWatchMaxWindowMs,
          )
        : null,
    blobUploadSupported: row.blobUploadSupported,
    blobUploadApproved: row.blobUploadApproved,
    blobUploadHandlers: texts(row.blobUploadHandlers),
    blobPlanners: [
      for (final p in row.blobPlanners ?? <host.BlobPlannerReader>[])
        BlobPlannerMapping(p.handler ?? '', p.uploadHandler ?? ''),
    ],
    blobUploadMaxBytes: row.blobUploadSupported
        ? row.blobUploadMaxBytesBigInt
        : null,
    mutationBudget: switch (row.mutationBudget) {
      null => null,
      final budget => PluginMutationBudget(
        maxJobBytes: budget.maxJobBytesBigInt,
        maxBytes: budget.maxBytesBigInt,
        maxResources: budget.maxResources,
      ),
    },
    dependencies: texts(row.dependencies),
    issue: row.issue ?? '',
    handlers: [
      for (final handler in row.handlers ?? <host.PluginHandlerReader>[])
        PluginTransformHandler(
          name: handler.name ?? '',
          inputType: handler.inputType ?? '',
          outputType: handler.outputType ?? '',
          maxInputBytes: handler.maxInputBytes,
          maxOutputBytes: handler.maxOutputBytes,
        ),
    ],
  );
}

class RustWorkbench
    implements
        WorkbenchBackend,
        WorkbenchVersionedContent,
        WorkbenchMixedContent,
        WorkbenchVersionedEditorSupport,
        WorkbenchEditorRecovery,
        WorkbenchEditorCommitInspection,
        WorkbenchEditorDraftSupport,
        WorkbenchEditorDraftRuntime,
        WorkbenchEditorDraftRecovery,
        WorkbenchEditorDraftDocumentExport,
        WorkbenchEditorDraftResumeSupport,
        WorkbenchEditorDraftMaintenance,
        WorkbenchEditorDraftHandoffSupport,
        WorkbenchEditorDraftHandoffProposalSupport,
        WorkbenchEditorDraftImportSupport,
        WorkbenchProtectionBackup,
        WorkbenchPluginControl,
        ExternalPluginControl,
        PluginContentBackend,
        AgentWrapperControl,
        WorkbenchAgentSessionSupport,
        ThemePackageImportControl,
        WorkbenchCredentialControl,
        WorkbenchOAuthControl,
        WorkbenchEndpointControl,
        WorkbenchServiceControl,
        WorkbenchServiceRunControl,
        WorkbenchServiceTlsControl,
        WorkbenchTlsIdentityControl,
        WorkbenchIoTaskControl,
        WorkbenchHttpStreamPreview,
        WorkbenchCodexBundle,
        FileTaskBackend,
        FsWatchBackend,
        FsWatchPlatformCapabilities,
        DirectoryTaskBackend,
        BlobUploadBackend,
        BlobUploadMetadataBackend,
        BlobUploadHistoryBackend,
        BlobHistoryDeliveryBackend,
        BlobPlanBackend,
        DirectoryTaskPlatformCapabilities,
        NativeDirectoryPickerCapabilities,
        ChannelTaskBackend,
        ChangesCheckpointBackend,
        ChangesObservationBackend,
        ChangesWaitBackend,
        FileTaskPlatformCapabilities,
        MutationTaskSupport,
        GuestMutationSupport,
        WorkbenchEditorSupport,
        WorkbenchContentRevisionSource,
        WorkbenchMutationFailureNeedsRefresh {
  RustWorkbench._(
    this.channel,
    this._cache, [
    this._nativeProcess,
    this._qualification,
    this._bundledPluginDirectory,
  ]) {
    channel.output.listen(_receive, onError: _fail, onDone: _ended);
    _stderrDone = channel.diagnostics.listen((bytes) {
      final remaining = 4096 - _stderr.length;
      if (remaining > 0) _stderr.addAll(bytes.take(remaining));
    }).asFuture<void>();
  }
  @override
  late final VersionedContentControl versionedContent = NativeVersionedContent(
    this,
  );

  @override
  late final EditorDraftControl editorDrafts = NativeEditorDraftControl(this);

  @override
  late final EditorDraftHandoffControl editorDraftHandoffs =
      NativeEditorDraftHandoffControl(this);

  @override
  late final EditorDraftHandoffProposalControl editorDraftHandoffProposals =
      NativeEditorDraftHandoffProposalControl(this);

  @override
  late final EditorDraftImportControl editorDraftImports =
      NativeEditorDraftImportControl(this);

  final _draftOwners = <EditorDraftOwner>[];
  final _draftResumes = <(String, String), _NativeDraftResumeAttempt>{};

  @override
  EditorDraftResumeAction? draftResumeAction(EditorDraftReview original) {
    final request = original.record.request;
    final key = (request.cardId, request.draftId);
    final attempt = _draftResumes[key];
    // A temporarily read-only workspace can reject _current before _start.
    // Only this unstarted placeholder can still take the fresh path.
    if (attempt != null && attempt._started) {
      return pendingDraftResumeAction(
        original,
        pending: () => identical(_draftResumes[key], attempt)
            ? attempt.pendingProposal
            : null,
        inspect: attempt.run,
      );
    }
    if (!original.mayStartResume(knownContentRevision(key.$1))) return null;
    return (
      inspectOnly: false,
      run: () async {
        if (!identical(_draftResumes[key], attempt) || attempt?._started == true) {
          throw StateError('Original draft resume changed during review');
        }
        return resumeEditorDraft(original);
      },
    );
  }

  @override
  Future<EditorDraftOwner> resumeEditorDraft(EditorDraftReview original) {
    if (!original.hasOriginalCommitOperation) {
      return Future.error(
        StateError('Saved draft has no original business operation to resume'),
      );
    }
    final record = original.record;
    final key = (record.request.cardId, record.request.draftId);
    // A confirmed parent stays available for inspection and export. Starting
    // another capture for it (especially Create) could strand a close blocker.
    // Existing attempts must still reconcile their own outstanding dispatch.
    if (_draftResumes[key]?._started != true &&
        !original.mayStartResume(knownContentRevision(key.$1))) {
      return Future.error(
        StateError(
          original.commit != null
              ? 'Saved draft business operation is already committed'
              : 'Business source changed; review the saved draft',
        ),
      );
    }
    final attempt = _draftResumes.putIfAbsent(
      key,
      () => _NativeDraftResumeAttempt(this, record),
    );
    if (attempt.original.generation != record.generation ||
        !_same(attempt.original.requestSha256, record.requestSha256)) {
      return Future.error(
        StateError('Original resume attempt is still retained'),
      );
    }
    return attempt.run();
  }

  final _draftRetirements = <(String, String), EditorDraftRetirementAttempt>{};
  @override
  EditorDraftRetirementAttempt retirementFor(EditorDraftReview review) {
    final record = review.record;
    final key = (record.request.cardId, record.request.draftId);
    bool current() => _closingProcess == null && _failure == null;
    if (!current()) throw StateError('Retirement workspace is unavailable');
    final retained = _draftRetirements[key];
    if (retained != null) {
      if (retained.original.generation != record.generation ||
          !_same(retained.original.requestSha256, record.requestSha256)) {
        throw StateError('An earlier retirement is retained for this draft');
      }
      return retained;
    }
    final owners = _draftOwners
        .where(
          (owner) =>
              owner.session.cardId == key.$1 &&
              owner.session.draftId == key.$2 &&
              !owner.captureClosed,
        )
        .toList();
    if (owners.length > 1) throw StateError('Ambiguous original draft owner');
    final owner = owners.isEmpty ? null : owners.single;
    final operation =
        'draft-retire-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
    EditorDraftRetirementReservation? reservation;
    return _draftRetirements[key] = EditorDraftRetirementAttempt(
      original: record,
      operation: operation,
      control: editorDrafts,
      imports: editorDraftImports,
      isCurrent: () => current() && (owner?.isCurrent() ?? true),
      // Merely opening/cancelling confirmation does not freeze the live owner.
      // start reserves synchronously before its first asynchronous observation.
      reserveOwner: () {
        final actual = _draftOwners
            .where(
              (candidate) =>
                  candidate.session.cardId == key.$1 &&
                  candidate.session.draftId == key.$2 &&
                  !candidate.captureClosed,
            )
            .toList();
        if (actual.length != (owner == null ? 0 : 1) ||
            (owner != null && !identical(actual.single, owner))) {
          throw StateError('Original draft owner changed before retirement');
        }
        if (owner != null) {
          reservation = owner.reserveRetirement(record, operation);
        }
      },
      finishOwner: owner == null
          ? null
          : (retired) => owner.finishRetirement(reservation!, retired),
    );
  }

  @override
  EditorDraftOwner? retainedEditorDraft(String cardId) {
    final owners = _draftOwners
        .where(
          (owner) =>
              owner.session.cardId == cardId &&
              !owner.retired &&
              !owner.session.disposed &&
              owner.commit?.viewTransferred != true,
        )
        .toList();
    if (owners.isEmpty) return null;
    if (owners.length != 1 ||
        !owners.single.isCurrent() ||
        owners.single.captureClosed ||
        owners.single.session.retirementFrozen ||
        editorDraftWorkspace.hasView(owners.single.session)) {
      throw StateError('Original editor draft cannot acquire another view');
    }
    return owners.single;
  }

  @override
  Future<EditorDraftReview> inspectEditorDraft(EditorDraftSummary original) =>
      _inspectEditorDraft(this, original);
  @override
  Future<String> exportEditorDraft(
    EditorDraftReview review,
    String selectedDirectory,
  ) => _exportEditorDraft(this, review, selectedDirectory);

  @override
  bool get supportsDraftDocumentExport => channel is WorkbenchDraftDocuments;

  @override
  Future<bool> exportDraftDocument(
    EditorDraftReview review, {
    required bool Function() isCurrent,
  }) => _exportDraftDocument(this, review, isCurrent);

  @override
  Future<bool> exportDraftHistoryDocument(
    EditorDraftRecord record, {
    required bool Function() isCurrent,
  }) => _exportDraftHistoryDocument(this, record, isCurrent);

  @override
  EditorDraftCommitAttempt beginEditorDraftCommit(
    EditorDraftOwner owner,
    Idea template,
  ) {
    return owner.beginCommit(template, editorDraftCommitServices(owner));
  }

  EditorDraftCommitServices editorDraftCommitServices(EditorDraftOwner owner) {
    if (!_draftOwners.contains(owner) || !writable) {
      throw StateError('Original draft owner is unavailable');
    }
    return EditorDraftCommitServices(
      drafts: editorDrafts,
      proposals: editorDraftHandoffProposals,
      imports: editorDraftImports,
      readSource: versionedContent.read,
      retain: _draftOwners.add,
      presentSource: workspaceRecord,
      inspectCommit: (editor) async {
        if (editor is WorkbenchEditorCommitSource) {
          return (editor as WorkbenchEditorCommitSource)
              .inspectCommittedSource();
        }
        if (editor is EditorDraftPredecessorSource) {
          final original =
              (editor as EditorDraftPredecessorSource).draftPredecessor;
          if (original != null) {
            return EditorDraftCommitEvidence.fromRecovery(original);
          }
        }
        throw StateError('Original S1 proof is unavailable');
      },
      openSuccessor: (confirmed) async {
        if (confirmed.versioned == null) {
          return _openLegacyEditor(
            confirmed.id,
            create: false,
            expectedRevision: confirmed.contentRevision,
          );
        }
        final current = await versionedContent.read(confirmed.id);
        if (current.revision != confirmed.contentRevision ||
            current.deleted ||
            current.formatVersion != 2) {
          throw StateError('Successor baseline changed');
        }
        final presented = await workspaceRecord(current);
        final native = await openVersionedEditor(
          confirmed.id,
          expectedRevision: current.revision,
        );
        return VersionedWorkbenchEditorAdapter(
          native,
          presented.versioned!,
          workspaceRecord,
          isCurrent: owner.isCurrent,
          deferRecoveryAcknowledgement: true,
        );
      },
      acknowledge: (editor, proof) async {
        if (editor is VersionedEditorDeferredAcknowledgement) {
          await (editor as VersionedEditorDeferredAcknowledgement)
              .acknowledgeAccepted(
                VersionedCommitReceipt(
                  id: proof.id,
                  operation: proof.operation,
                  revision: proof.committedRevision,
                  repeated: false,
                ),
              );
        }
      },
    );
  }

  EditorDraftWorkspace? _draftWorkspace;
  EditorDraftClosePreparation? _draftClosePreparation;

  @override
  EditorDraftWorkspace get editorDraftWorkspace =>
      _draftWorkspace ??= EditorDraftWorkspace(
        isCurrent: () => _closingProcess == null && _failure == null,
      );

  @override
  Future<EditorDraftOwner> createEditorDraftOwner({
    required WorkbenchEditorSession editor,
    required EditorDraftSnapshot initial,
    required List<IdeaAttachment> attachments,
    required bool create,
  }) => _createEditorDraftOwner(this, editor, initial, attachments, create);

  @override
  Future<IdeaAttachment> importEditorDraftFile(
    EditorDraftOwner owner, {
    required String path,
    required String name,
    required String kind,
  }) => _importEditorDraftFile(this, owner, path, name, kind);

  @override
  Future<IdeaAttachment> importEditorDraftSource(
    EditorDraftOwner owner, {
    required XFile source,
    required String kind,
  }) => _importEditorDraftSource(this, owner, source, kind);

  @override
  Future<EditorDraftClosePreparation> prepareEditorDraftClose() async {
    if (_draftResumes.values.any((attempt) => attempt.blocksClose)) {
      throw StateError('Original draft resume still needs resolution');
    }
    if (_draftOwners.any(
      (owner) =>
          (owner.commit != null && !owner.commit!.finished) ||
          owner.importing ||
          owner.hasUnresolvedImports ||
          (!owner.captureClosed && !owner.captureIdentity.complete),
    )) {
      throw StateError('Original draft imports still need resolution');
    }
    return _draftClosePreparation ??= await editorDraftWorkspace.prepareClose(
      timeout: const Duration(seconds: 20),
    );
  }

  @override
  Future<void> finishEditorDraftClose(
    EditorDraftClosePreparation preparation,
  ) async {
    if (!identical(preparation, _draftClosePreparation)) {
      throw StateError('Draft close preparation belongs to another workbench');
    }
    if (_draftResumes.values.any((attempt) => attempt.blocksClose)) {
      throw StateError('Original draft resume still needs resolution');
    }
    if (!editorDraftWorkspace.disposed) {
      editorDraftWorkspace.finishClose(preparation);
    }
    for (final owner in _draftOwners) {
      await owner.closeCaptureAfterDrafts();
    }
  }

  @override
  Future<VersionedEditorSession> openVersionedEditor(
    String id, {
    BigInt? expectedRevision,
  }) => openNativeVersionedEditor(this, id, expectedRevision: expectedRevision);

  @override
  Future<EditorDraftCommitEvidence> inspectEditorCommit({
    required String id,
    required String operation,
  }) {
    EditorCommitProofCodec.validateIdentity(id, operation);
    return _callDecoded(
      host.Action.inspectEditorCommit,
      configure: (request) {
        request.id = id;
        request.operation = operation;
      },
      decode: (response) =>
          EditorCommitProofCodec.decode(response, id: id, operation: operation),
    );
  }

  @override
  Future<List<EditorRecovery>> inspectEditorRecoveries({String? id}) =>
      _inspectEditorRecoveries(id: id);
  @override
  Future<VersionedMutationResult> resumeEditorRecovery(
    EditorRecovery observed,
  ) => _resumeEditorRecovery(observed);
  @override
  Future<void> acknowledgeEditorRecovery(EditorRecovery observed) =>
      _acknowledgeEditorRecovery(observed);
  @override
  Future<void> abandonEditorRecovery(EditorRecovery observed) =>
      _abandonEditorRecovery(observed);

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

  final WorkbenchChannel channel;
  WorkbenchDeviceFiles? get _deviceFiles =>
      channel is WorkbenchDeviceFiles ? channel as WorkbenchDeviceFiles : null;
  Future<T> _deviceFileJob<T>(
    Future<T> Function(WorkbenchDeviceFiles files) action,
  ) {
    if (_failure != null) return Future.error(_failure!);
    if (_closingProcess != null) {
      return Future.error(StateError('Content service is closing'));
    }
    final result = _businessQueue.then((_) {
      final job = _queue.then((_) {
        if (_failure != null) throw _failure!;
        if (_serviceRoute != null ||
            _serviceAdmissionUncertain ||
            _closingProcess != null) {
          throw StateError(
            'Device files require the active local workbench owner',
          );
        }
        return action(_deviceFiles!);
      });
      _queue = job.then<void>((_) {}, onError: (Object _, StackTrace _) {});
      return job;
    });
    _businessQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  final Directory? _bundledPluginDirectory;

  @override
  String? bundledCodexPackage(String name) {
    final directory = _bundledPluginDirectory;
    if (directory == null || (name != 'codex-assist' && name != 'http-forward')) {
      return null;
    }
    return File.fromUri(directory.uri.resolve('$name.morrowplugin')).path;
  }

  final Process? _nativeProcess;
  final _QualificationSelection? _qualification;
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

  final Directory? _cache;
  Process get process =>
      _nativeProcess ??
      (throw StateError('This workbench has no native process'));
  Directory get cache =>
      _cache ??
      (throw UnsupportedError('Device preview adapter is not connected'));
  final _revisions = <String, BigInt>{};
  final _knownDeleted = <String, bool>{};
  final _assets = <String, IdeaAttachment>{};
  final _workspaceAssetCache = <String, _WorkspaceCachedAsset>{};
  final _sessionPreviewFiles = <String>{};
  final _draftInputFiles = <String>{};
  final _importAliases = <String, Set<String>>{};
  final _buffer = <int>[];
  Completer<Uint8List>? _response;
  int _responseFrameCap = 256 * 1024;
  Object? _failure;
  Future<void> _queue = Future.value();
  Future<void> _businessQueue = Future.value();
  ServiceRunSnapshot? _serviceRoute;
  bool _serviceStopping = false;
  bool _serviceAdmissionUncertain = false;
  Future<void>? _closingProcess;
  int _sequence = 0;
  @override
  late final RustStudioPlugin studio = RustStudioPlugin(this);
  @override
  bool writable = false;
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

  PluginManagementState _pluginState(host.ResponseReader r) =>
      PluginManagementState(
        revision: r.revisionBigInt,
        digest: Uint8List.fromList(r.sha256 ?? []),
        enabled: r.pluginEnabled,
        approved: r.pluginApproved,
        available: r.pluginAvailable,
        writable: !r.readOnly,
      );

  NativeAgentSessionClient? _agentSessionClient;
  final AgentSessionCodec _agentSessionCodec = AgentSessionCodec();

  /// One private client on this original native owner. The fixed codec passed
  /// actual generated Rust vector interchange; construction starts no task.
  /// Supervised admission also requires its original validated open identity.
  AgentSessionControl agentSessionControl() =>
      _agentSessionClient ??= NativeAgentSessionClient(
        _exchangeAgentSession,
        () => _supportsPrivateControl,
        _agentSessionCodec,
      );

  NativeAgentTaskDiscovery? _agentTaskDiscovery;

  /// Explicit immutable observation on this original host; no Start or Attach.
  AgentTaskDiscovery agentTaskDiscovery() =>
      _agentTaskDiscovery ??= NativeAgentTaskDiscovery(
        _exchangeAgentDiscovery,
        () => _supportsPrivateControl,
      );

  AgentSessionWorkspace? _agentSessions;

  /// One presentation session per original host; opening settings starts no RPC.
  @override
  AgentSessionWorkspace get agentSessions {
    final workspace = _agentSessions ??= AgentSessionWorkspace(
      discovery: agentTaskDiscovery(),
      control: agentSessionControl(),
    );
    // A first settings visit cannot outlive this original owner. This seals
    // presentation only; it neither sends a request nor proves remote join.
    if (_closingProcess != null || _failure != null) {
      workspace.dispose();
    }
    return workspace;
  }

  Future<T> _exchangeAgentDiscovery<T>(
    Uint8List frame,
    T Function(Uint8List) decode,
  ) => _exchangePrivate(
    frame,
    decode,
    requestLimit: AgentTaskDiscoveryCodec.maxFrameBytes,
    replyLimit: AgentTaskDiscoveryCodec.maxFrameBytes,
    qualificationProfile: 'AD31',
  );

  /// Short private RPC only. Pending work returns its token; it never occupies
  /// the pipe while waiting for session completion or joins the business queue.
  bool get _supportsPrivateControl =>
      _failure == null &&
      _closingProcess == null &&
      (channel is NativeWorkbenchChannel ||
          (channel is SupervisedWorkbenchChannel &&
              (channel as SupervisedWorkbenchChannel).supportsPrivateControl));

  Future<T> _exchangeAgentSession<T>(
    Uint8List frame,
    T Function(Uint8List) decode,
  ) {
    if (_qualification?.failure != null) {
      return Future.error(
        const AgentSessionFailure(AgentSessionFailureKind.unknown),
      );
    }
    if (_qualification != null && _qualificationControl == null) {
      return Future.error(
        StateError('Qualification requires actual Start before PS30'),
      );
    }
    return _exchangePrivate(
      frame,
      decode,
      requestLimit: NativeAgentSessionClient.maxRequestBytes,
      replyLimit: NativeAgentSessionClient.maxReplyBytes,
      qualificationProfile: 'PS30',
      qualificationBudget: _qualification == null
          ? null
          : () => _qualificationControl!._remainingBusiness(),
    );
  }

  // Fixed internal profile wrappers choose these limits. This is not a public
  // codec, channel, supervisor or authority injection point.
  Future<T> _exchangePrivate<T>(
    Uint8List frame,
    T Function(Uint8List) decode, {
    required int requestLimit,
    required int replyLimit,
    String? qualificationProfile,
    bool qualificationRetainBeforeGate = false,
    Duration Function()? qualificationBudget,
  }) {
    if (_failure != null) return Future.error(_failure!);
    if (!_supportsPrivateControl) {
      return Future.error(
        const AgentSessionFailure(AgentSessionFailureKind.unavailable),
      );
    }
    if (frame.isEmpty || frame.length > requestLimit) {
      return Future.error(
        const FormatException('Private session request exceeds limit'),
      );
    }
    final payload = Uint8List.fromList(frame), completion = Completer<T>();
    _queue = _queue.then((_) async {
      Completer<Uint8List>? pending;
      Uint8List? received;
      final elapsed = Stopwatch()..start();
      Never timeout() {
        final error = TimeoutException('Private session response timed out');
        _fail(error);
        unawaited(close().catchError((Object _) {}));
        throw error;
      }

      Duration remaining() {
        final duration = const Duration(seconds: 60) - elapsed.elapsed;
        if (duration <= Duration.zero) timeout();
        final selected = qualificationBudget?.call();
        if (selected != null && selected <= Duration.zero) timeout();
        return selected != null && selected < duration ? selected : duration;
      }

      try {
        if (_failure != null) throw _failure!;
        if (!_supportsPrivateControl) {
          throw const AgentSessionFailure(AgentSessionFailureKind.unknown);
        }
        if (_qualification != null && qualificationProfile != null) {
          _qualification.requireTraceCapacity(payload.length, replyLimit);
        }
        if (_response != null) throw StateError('Original pipe slot occupied');
        pending = Completer<Uint8List>();
        pending.future.ignore();
        _responseFrameCap = replyLimit;
        _response = pending;
        final selectedSendBudget = qualificationBudget == null
            ? null
            : remaining();
        await channel
            .send(payload)
            .timeout(selectedSendBudget ?? remaining(), onTimeout: timeout);
        received = await pending.future.timeout(
          remaining(),
          onTimeout: timeout,
        );
        // Only the fixed qualification decoder may retain a fully validated
        // actual key/consumed ACK before a later original gate rejects delivery.
        T? retained;
        if (qualificationRetainBeforeGate) retained = decode(received);
        // A supervisor may revoke admission while this exact RPC is pending.
        // Even a correlated frame cannot bypass that final original gate.
        if (!_supportsPrivateControl) {
          throw const AgentSessionFailure(AgentSessionFailureKind.unknown);
        }
        if (received.length > replyLimit) {
          throw const FormatException('Private session reply exceeds limit');
        }
        final decoded = qualificationRetainBeforeGate
            ? retained as T
            : decode(received);
        if (_qualification != null && qualificationProfile != null) {
          _qualification.record(
            qualificationProfile,
            payload,
            received,
            decoded,
          );
        }
        completion.complete(decoded);
      } catch (error, stack) {
        _qualification?.fence(error);
        if (pending != null && received == null) {
          _fail(StateError('Original session delivery is unknown'));
          unawaited(close().catchError((Object _) {}));
        }
        completion.completeError(error, stack);
      } finally {
        _responseFrameCap = 256 * 1024;
        payload.fillRange(0, payload.length, 0);
        if (received != null) {
          received.fillRange(0, received.length, 0);
        } else if (pending != null) {
          unawaited(
            pending.future.then<void>(
              (bytes) => bytes.fillRange(0, bytes.length, 0),
              onError: (Object _, StackTrace _) {},
            ),
          );
        }
      }
    });
    return completion.future;
  }

  late final _agentWrappers = NativeAgentWrapperClient(
    _exchangeAgentAdmin,
    () =>
        channel is NativeWorkbenchChannel ||
        channel is SupervisedWorkbenchChannel,
  );
  @override
  bool get supportsAgentWrappers => _agentWrappers.supportsAgentWrappers;
  @override
  bool get wrapperOutcomeUnknown => _agentWrappers.wrapperOutcomeUnknown;
  @override
  Future<AgentWrapperResult> wrapperState() => _agentWrappers.wrapperState();
  @override
  Future<AgentWrapperResult> wrapperPage(
    AgentWrapperRevisions revisions, {
    String cursor = '',
  }) => _agentWrappers.wrapperPage(revisions, cursor: cursor);
  @override
  Future<AgentWrapperResult> inspectWrapper(
    String path,
    AgentWrapperRevisions revisions,
  ) => _agentWrappers.inspectWrapper(path, revisions);
  @override
  Future<AgentWrapperResult> installWrapper(
    String path,
    AgentWrapperReview review,
    AgentWrapperRevisions revisions,
  ) => _agentWrappers.installWrapper(path, review, revisions);
  @override
  Future<AgentWrapperResult> selectWrapperBase(
    AgentWrapperReview review,
    AgentWrapperRevisions revisions,
  ) => _agentWrappers.selectWrapperBase(review, revisions);
  @override
  Future<AgentWrapperResult> enableWrapperBase(
    AgentWrapperReview review,
    AgentWrapperRevisions revisions,
    bool enabled,
  ) => _agentWrappers.enableWrapperBase(review, revisions, enabled);
  @override
  Future<AgentWrapperResult> selectWrapper(
    AgentWrapperReview review,
    AgentWrapperRevisions revisions,
  ) => _agentWrappers.selectWrapper(review, revisions);
  @override
  Future<AgentWrapperResult> approveWrapper(
    AgentWrapperReview review,
    AgentWrapperRevisions revisions,
    AgentWrapperApproval approval,
  ) => _agentWrappers.approveWrapper(review, revisions, approval);
  @override
  Future<AgentWrapperResult> enableWrapper(
    AgentWrapperReview review,
    AgentWrapperRevisions revisions,
    bool enabled,
  ) => _agentWrappers.enableWrapper(review, revisions, enabled);
  @override
  Future<AgentWrapperResult> removeWrapper(
    AgentWrapperReview review,
    AgentWrapperRevisions revisions,
  ) => _agentWrappers.removeWrapper(review, revisions);

  /// Fixed private management profile, sharing the original pipe slot and owner.
  /// It never enters the business queue or forwards selected paths to a guest.
  Future<T> _exchangeAgentAdmin<T>(
    Uint8List frame,
    T Function(Uint8List) decode,
  ) {
    if (_failure != null) return Future.error(_failure!);
    if (!supportsAgentWrappers || _closingProcess != null) {
      return Future.error(
        const AgentWrapperFailure(AgentWrapperFailureKind.unavailable),
      );
    }
    if (frame.isEmpty || frame.length > 128 * 1024) {
      return Future.error(const FormatException('Catalog frame exceeds limit'));
    }
    final payload = Uint8List.fromList(frame);
    final completion = Completer<T>();
    _queue = _queue.then((_) async {
      Completer<Uint8List>? pending;
      Uint8List? received;
      final elapsed = Stopwatch()..start();
      Never timeout() {
        final error = TimeoutException('Plugin management response timed out');
        _fail(error);
        unawaited(close().catchError((Object _) {}));
        throw error;
      }

      Duration remaining() {
        final duration = const Duration(seconds: 60) - elapsed.elapsed;
        if (duration <= Duration.zero) timeout();
        return duration;
      }

      try {
        if (_failure != null) throw _failure!;
        if (_closingProcess != null) {
          throw const AgentWrapperFailure(AgentWrapperFailureKind.lost);
        }
        if (_response != null) {
          throw StateError('Plugin management pipe slot is occupied');
        }
        pending = Completer<Uint8List>();
        pending.future.ignore();
        _response = pending;
        await channel.send(payload).timeout(remaining(), onTimeout: timeout);
        received = await pending.future.timeout(
          remaining(),
          onTimeout: timeout,
        );
        if (received.length > 128 * 1024) {
          throw const FormatException('Catalog reply exceeds limit');
        }
        completion.complete(decode(received));
      } catch (error, stack) {
        if (pending != null && received == null) {
          _fail(StateError('Plugin management outcome is unknown'));
          unawaited(close().catchError((Object _) {}));
        }
        completion.completeError(error, stack);
      } finally {
        payload.fillRange(0, payload.length, 0);
        if (received != null) {
          received.fillRange(0, received.length, 0);
        } else if (pending != null) {
          unawaited(
            pending.future.then<void>(
              (bytes) => bytes.fillRange(0, bytes.length, 0),
              onError: (Object _, StackTrace _) {},
            ),
          );
        }
      }
    });
    return completion.future;
  }

  @override
  Future<PluginManagementState> pluginState() async =>
      _pluginState(await _call(host.Action.pluginState));
  @override
  Future<PluginManagementState> configurePlugin(
    PluginManagementState expected,
    bool enable,
  ) async => _pluginState(
    await _call(
      host.Action.pluginConfigure,
      configure: (r) {
        r.revisionBigInt = expected.revision;
        r.sha256 = expected.digest;
        r.limit = enable ? 1 : 0;
      },
    ),
  );
  @override
  PluginUiTransport createPluginUi() => _WorkbenchUiTransport(this);

  PluginLibraryPage _libraryPage(host.ResponseReader response) {
    final rows = response.plugins;
    if (rows != null && rows.length > 2) {
      throw const FormatException('插件目录超出分页范围');
    }
    return PluginLibraryPage(
      revision: response.revisionBigInt,
      cursor: response.cursor ?? '',
      entries: [
        for (final row in rows ?? <host.PluginEntryReader>[])
          decodePluginLibraryEntry(row),
      ],
    );
  }

  @override
  Future<PluginLibraryPage> pluginPage({
    String cursor = '',
    BigInt? revision,
  }) async => _libraryPage(
    await _call(
      host.Action.pluginCatalog,
      configure: (r) {
        r.cursor = cursor;
        r.catalogRevisionBound = revision != null;
        if (revision != null) r.revisionBigInt = revision;
      },
    ),
  );

  @override
  Future<PluginLibraryPage> inspectPlugin(String path) async => _libraryPage(
    await _call(
      host.Action.pluginInspect,
      configure: (r) => r.selectedPath = path,
    ),
  );

  @override
  bool get supportsThemePackageImport => channel is WorkbenchDeviceThemes;

  @override
  Future<PluginLibraryPage> inspectThemePackage(
    ThemePackageSelection selected,
  ) => _callDecoded(
    host.Action.pluginInspect,
    themeSelection: selected,
    decode: _libraryPage,
  );

  @override
  Future<void> importThemePackage(
    ThemePackageSelection selected,
    Uint8List digest,
    BigInt revision,
  ) => _callDecoded<void>(
    host.Action.pluginImport,
    themeSelection: selected,
    configure: (r) {
      r.sha256 = digest;
      r.revisionBigInt = revision;
    },
    decode: (_) {},
  );

  @override
  Future<void> importPlugin(
    String path,
    Uint8List digest,
    BigInt revision,
  ) async {
    await _call(
      host.Action.pluginImport,
      configure: (r) {
        r.selectedPath = path;
        r.sha256 = digest;
        r.revisionBigInt = revision;
      },
    );
  }

  void _externalSelection(
    host.RequestBuilder r,
    PluginLibraryEntry entry,
    BigInt revision,
  ) {
    r.id = entry.id;
    r.sha256 = entry.digest;
    r.revisionBigInt = revision;
  }

  @override
  bool get supportsOAuthAccounts => Platform.isWindows;

  @override
  Future<OAuthResult> accountControl(
    PluginLibraryEntry entry,
    BigInt revision,
    OAuthCommand command,
  ) {
    if (!supportsOAuthAccounts) throw UnsupportedError('Windows accounts');
    return _callDecoded<OAuthResult>(
      host.Action.oauthControl,
      configure: (r) {
        _externalSelection(r, entry, revision);
        command.encode(r.initOauthControl());
      },
      decode: (r) => command.decode(
        r.oauthView ??
            (throw const FormatException('Missing Windows account response')),
      ),
      clearReply: true,
    );
  }

  @override
  Future<PluginContentReceipt> runPluginContent(
    PluginLibraryEntry entry,
    BigInt revision,
    PluginContentRequest task,
  ) => _callDecoded<PluginContentReceipt>(
    host.Action.pluginContentTask,
    configure: (r) {
      _externalSelection(r, entry, revision);
      task.encode(r.initPluginContentTask());
    },
    decode: (r) => task.decode(r.pluginContentResult ?? (throw const FormatException("Missing card task receipt"))),
  );

  @override
  Future<void> configureExternal(
    PluginLibraryEntry entry,
    BigInt revision,
    List<String> approved,
    bool enable,
  ) async {
    await _call(
      host.Action.pluginApprove,
      configure: (r) {
        _externalSelection(r, entry, revision);
        r.limit = enable ? 1 : 0;
        final decisions = r.initApprovedCapabilities(approved.length);
        for (var index = 0; index < approved.length; index++) {
          decisions[index] = approved[index];
        }
      },
    );
  }

  IoTaskSnapshot _ioSnapshot(host.ResponseReader response, {Uint8List? key}) {
    final snapshot = HttpTaskCodec.snapshot(response.ioState);
    if (key != null && !_same(snapshot.key, key)) {
      throw const FormatException('IO task response identity changed');
    }
    return snapshot;
  }

  @override
  bool get supportsSelectedFileTasks => _nativeProcess != null;

  @override
  bool get supportsMutationTasks =>
      Platform.isWindows && _nativeProcess != null;

  @override
  late final MutationTaskBackend mutationTasks = NativeMutationTaskClient(
    _callDecoded,
  );

  @override
  bool get supportsGuestMutationTasks =>
      Platform.isWindows && _nativeProcess != null;

  @override
  late final GuestMutationBackend guestMutationTasks =
      NativeGuestMutationClient(_callDecoded);

  /// Retained per backend; attaching a recovery view never starts IO.
  late final MutationRecoverySession mutationRecovery =
      MutationRecoverySession.forBackend(mutationTasks, this);

  @override
  bool get supportsLocalChannels =>
      Platform.isWindows &&
      channel is SupervisedWorkbenchChannel &&
      (channel as SupervisedWorkbenchChannel).supervision.value?.phase ==
          'Running';

  late final _channelTasks = NativeChannelTaskClient(
    _localChannelExchange,
    () => supportsLocalChannels,
  );
  Future<T> _localChannelExchange<T>(
    host.Action action, {
    void Function(host.RequestBuilder)? configure,
    required T Function(host.ResponseReader) decode,
    required bool clearReply,
  }) => _exchangeDecoded<T>(
    action,
    configure: configure,
    decode: decode,
    clearReply: clearReply,
    updatePresentation: false,
    routeBusiness: false,
  );
  @override
  Future<ReviewedChangesProgress> inspectChangesCheckpoint(
    String packageId, Uint8List digest, BigInt revision, ChangesWindowReview selection,
  ) => _channelTasks.inspectChangesCheckpoint(packageId, digest, revision, selection);
  @override
  Future<ReviewedChangesProgress?> observeChangesCheckpoint(
    String packageId, Uint8List digest, BigInt revision, ChangesWindowReview selection,
  ) => _channelTasks.observeChangesCheckpoint(packageId, digest, revision, selection);
  @override
  Future<ChangesWaitStatus> startChangesWait(ChannelPrepareRequest request) =>
      _channelTasks.startChangesWait(request);
  @override
  Future<ChangesWaitStatus> changesWaitStatus(Uint8List submission, {bool cancel = false}) =>
      _channelTasks.changesWaitStatus(submission, cancel: cancel);
  @override
  Future<ChannelTaskSnapshot> claimChangesWait(Uint8List submission) =>
      _channelTasks.claimChangesWait(submission);
  @override
  Future<ChannelTaskSnapshot> prepareChannel(ChannelPrepareRequest request) =>
      _channelTasks.prepareChannel(request);
  @override
  Future<ChannelTaskSnapshot> appendChannel(
    Uint8List key,
    ChannelSourceFrame frame,
  ) => _channelTasks.appendChannel(key, frame);
  @override
  Future<ChannelTaskSnapshot> runChannel(Uint8List key, Uint8List input) =>
      _channelTasks.runChannel(key, input);
  @override
  Future<ChannelTaskSnapshot> statusChannel(Uint8List key) =>
      _channelTasks.statusChannel(key);
  @override
  Future<ChannelTaskSnapshot> closeChannel(Uint8List key) =>
      _channelTasks.closeChannel(key);
  @override
  Future<ChannelSentFrame?> readChannelSent(Uint8List key, BigInt sequence) =>
      _channelTasks.readChannelSent(key, sequence);

  @override
  bool get supportsFsWatch => Platform.isWindows;
  late final _fsWatch = NativeFsWatchClient(_callDecoded);
  @override
  Future<void> approveFsWatch(
    String packageId,
    Uint8List digest,
    BigInt revision,
    bool approved,
  ) => _fsWatch.approveFsWatch(packageId, digest, revision, approved);
  @override
  Future<FsWatchSnapshot> startFsWatch(FsWatchRequest request) =>
      _fsWatch.startFsWatch(request);
  @override
  Future<FsWatchSnapshot> pollFsWatch(Uint8List key) =>
      _fsWatch.pollFsWatch(key);
  @override
  Future<FsWatchReply> readFsWatch(Uint8List key) => _fsWatch.readFsWatch(key);
  late final _fileTasks = NativeFileTaskClient(_callDecoded);
  late final _directoryTasks = NativeDirectoryTaskClient(_callDecoded);
  late final _blobPlans = NativeBlobPlanClient(_callDecoded);
  @override
  Future<BlobPlanSnapshot> startBlobPlan(BlobPlanRequest request) =>
      _blobPlans.startBlobPlan(request);
  @override
  Future<BlobPlanSnapshot> statusBlobPlan(Uint8List key) =>
      _blobPlans.statusBlobPlan(key);
  @override
  Future<BlobPlanReply> readBlobPlan(Uint8List key) =>
      _blobPlans.readBlobPlan(key);
  @override
  Future<BlobPlanSnapshot> cancelBlobPlan(Uint8List key) =>
      _blobPlans.cancelBlobPlan(key);
  @override
  Future<void> acknowledgeBlobPlan(Uint8List key) =>
      _blobPlans.acknowledgeBlobPlan(key);
  @override
  Future<BlobPlanSnapshot> approveBlobPlan(
    Uint8List key,
    BlobPlanView reviewed,
  ) => _blobPlans.approveBlobPlan(key, reviewed);
  @override
  Future<BlobPlanSnapshot?> discoverBlobPlan(Uint8List submission) =>
      _blobPlans.discoverBlobPlan(submission);
  late final _blobUploads = NativeBlobUploadClient(_callDecoded);
  late final _blobUploadMetadata = NativeBlobUploadClient(
    _localChannelExchange,
  );
  @override
  Future<BlobUploadMetadataReview> reviewBlobUploadMetadata(Uint8List key) =>
      _blobUploadMetadata.reviewBlobUploadMetadata(key);
  @override
  Future<BlobUploadMetadataCompletion> completeBlobUploadMetadata(
    BlobUploadMetadataReview review,
  ) => _blobUploadMetadata.completeBlobUploadMetadata(review);
  late final _blobHistoryDeliveries = NativeBlobHistoryDeliveryClient(
    _localChannelExchange,
  );
  @override
  Future<BlobHistoryDeliveryPreview> prepareBlobHistoryDelivery(
    BlobHistoryDeliveryRequest request,
  ) => _blobHistoryDeliveries.prepareBlobHistoryDelivery(request);
  @override
  Future<BlobHistoryDeliveryPreview> previewBlobHistoryDelivery(
    Uint8List key,
    BlobHistoryDeliveryRequest expected,
  ) => _blobHistoryDeliveries.previewBlobHistoryDelivery(key, expected);
  @override
  Future<BlobHistoryDeliveryReceipt> approveBlobHistoryDelivery(
    BlobHistoryDeliveryPreview reviewed,
  ) => _blobHistoryDeliveries.approveBlobHistoryDelivery(reviewed);
  @override
  Future<BlobHistoryDeliveryReceipt> readBlobHistoryDelivery(
    Uint8List key,
    Uint8List requestId, {
    String? expectedOutputType,
  }) => _blobHistoryDeliveries.readBlobHistoryDelivery(
    key,
    requestId,
    expectedOutputType: expectedOutputType,
  );
  @override
  Future<BlobHistoryDeliveryReceipt> cancelBlobHistoryDelivery(
    Uint8List key,
    Uint8List requestId,
  ) => _blobHistoryDeliveries.cancelBlobHistoryDelivery(key, requestId);
  @override
  Future<BlobHistoryDeliveryReceipt> acknowledgeBlobHistoryDelivery(
    BlobHistoryDeliveryReceipt original,
  ) => _blobHistoryDeliveries.acknowledgeBlobHistoryDelivery(original);
  @override
  Future<BlobHistoryDeliveryReceipt?> discoverBlobHistoryDelivery(
    Uint8List requestId, {
    String? expectedOutputType,
  }) => _blobHistoryDeliveries.discoverBlobHistoryDelivery(
    requestId,
    expectedOutputType: expectedOutputType,
  );
  late final _blobUploadHistory = NativeBlobUploadHistoryClient(
    _localChannelExchange,
  );
  @override
  Future<BlobUploadHistoryPage> listBlobUploadHistory({
    Uint8List? after,
    int limit = 16,
  }) => _blobUploadHistory.listBlobUploadHistory(after: after, limit: limit);
  @override
  Future<BlobUploadHistoryInspection> inspectBlobUploadHistory(
    Uint8List submission,
  ) => _blobUploadHistory.inspectBlobUploadHistory(submission);
  @override
  Future<void> approveBlobUpload(
    String packageId,
    Uint8List digest,
    BigInt revision,
    bool approved,
  ) => _blobUploads.approveBlobUpload(packageId, digest, revision, approved);
  @override
  Future<BlobUploadSnapshot> startBlobUpload(BlobUploadRequest request) =>
      _blobUploads.startBlobUpload(request);
  @override
  Future<BlobUploadSnapshot> statusBlobUpload(Uint8List key) =>
      _blobUploads.statusBlobUpload(key);
  @override
  Future<BlobUploadReply> readBlobUpload(Uint8List key) =>
      _blobUploads.readBlobUpload(key);
  @override
  Future<BlobUploadSnapshot> inspectBlobUpload(Uint8List key) =>
      _blobUploads.inspectBlobUpload(key);
  @override
  Future<BlobUploadSnapshot> confirmBlobUpload(
    Uint8List key,
    BlobUploadObservation expected,
  ) => _blobUploads.confirmBlobUpload(key, expected);
  @override
  bool get supportsSelectedDirectoryTasks =>
      Platform.isWindows && _nativeProcess != null;
  @override
  bool get supportsNativeDirectoryPicker => supportsSelectedDirectoryTasks;
  @override
  Future<IoTaskSnapshot> startDirectory(DirectoryTaskRequest request) =>
      _directoryTasks.startDirectory(request);
  @override
  Future<IoTaskSnapshot> runDirectoryGuest(Uint8List key, int timeoutMs) =>
      _directoryTasks.runDirectoryGuest(key, timeoutMs);
  @override
  Future<IoTaskSnapshot> finishDirectory(Uint8List key) =>
      _directoryTasks.finishDirectory(key);
  @override
  Future<DirectoryTaskRead> readDirectory(Uint8List key) =>
      _directoryTasks.readDirectory(key);
  @override
  Future<DirectoryTaskRead> readDirectoryGuest(Uint8List key) =>
      _directoryTasks.readDirectoryGuest(key);

  @override
  Future<IoTaskSnapshot> startFile(FileTaskRequest request) =>
      _fileTasks.startFile(request);
  @override
  Future<IoTaskSnapshot> requestFileChunk(
    Uint8List key,
    BigInt offset,
    int limit,
  ) => _fileTasks.requestFileChunk(key, offset, limit);
  @override
  Future<IoTaskSnapshot> finishFile(Uint8List key) =>
      _fileTasks.finishFile(key);
  @override
  Future<FileTaskRead> readFile(Uint8List key) => _fileTasks.readFile(key);

  @override
  Future<IoTaskSnapshot> startHttp(HttpTaskRequest request) async {
    HttpTaskCodec.validateRequest(request);
    final response = await _call(
      host.Action.httpStart,
      configure: (r) => HttpTaskCodec.writeRequest(request, r.initHttpStart()),
    );
    final snapshot = _ioSnapshot(response);
    if (snapshot.key == null ||
        !_same(snapshot.submission, request.submission)) {
      throw const FormatException('HTTP submission acknowledgement changed');
    }
    return snapshot;
  }

  @override
  Future<IoTaskSnapshot> ioStatus() async =>
      _ioSnapshot(await _call(host.Action.ioStatus));

  Future<IoTaskSnapshot> _ioAction(host.Action action, Uint8List key) async {
    final expected = HttpTaskCodec.identity(key);
    final response = await _call(action, configure: (r) => r.ioKey = expected);
    if (action == host.Action.ioAcknowledge) {
      final snapshot = _ioSnapshot(response);
      if (snapshot.key != null || snapshot.storage != IoStoragePhase.local) {
        throw const FormatException('IO task acknowledgement incomplete');
      }
      return snapshot;
    }
    return _ioSnapshot(response, key: expected);
  }

  @override
  Future<(IoTaskSnapshot, Uint8List)> pollHttpStream(
    Uint8List key,
    int offset,
  ) async {
    final expected = HttpTaskValidation.identity(key);
    if (offset < 0 || offset > 65536) throw RangeError.range(offset, 0, 65536);
    final response = await _call(host.Action.ioPoll, configure: (r) {
      r.ioKey = expected;
      r.operation = 'morrow.sse.preview.v1';
      r.offset = offset;
    });
    final bytes = Uint8List.fromList(response.payload ?? const []);
    if (bytes.length > 16384 || offset + bytes.length > 65536) {
      throw const FormatException('Invalid SSE preview');
    }
    return (_ioSnapshot(response, key: expected), bytes);
  }

  @override
  Future<IoTaskSnapshot> pollIo(Uint8List key) =>
      _ioAction(host.Action.ioPoll, key);
  @override
  Future<IoTaskSnapshot> cancelIo(Uint8List key) =>
      _ioAction(host.Action.ioCancel, key);
  @override
  Future<IoTaskSnapshot> repairIo(Uint8List key) =>
      _ioAction(host.Action.ioRepair, key);
  @override
  Future<IoTaskSnapshot> acknowledgeIo(Uint8List key) =>
      _ioAction(host.Action.ioAcknowledge, key);
  @override
  Future<IoTaskRead> readIo(Uint8List key) async {
    final expected = HttpTaskCodec.identity(key);
    final response = await _call(
      host.Action.ioRead,
      configure: (r) => r.ioKey = expected,
    );
    return IoTaskRead(
      snapshot: _ioSnapshot(response, key: expected),
      result: HttpTaskCodec.result(response.ioResult),
    );
  }

  @override
  Future<ServiceConfigPage> serviceConfigPage({
    String? after,
    Uint8List? snapshot,
  }) {
    final bound = snapshot == null ? null : Uint8List.fromList(snapshot);
    return _callDecoded<ServiceConfigPage>(
      host.Action.serviceConfigPage,
      configure: (r) =>
          ServiceCodec.writeConfigPage(r, after: after, snapshot: bound),
      decode: ServiceCodec.configPage,
      clearReply: true,
    );
  }

  @override
  Future<StoredServiceConfig> saveServiceConfig(ServiceConfigUpdate update) =>
      _callDecoded<StoredServiceConfig>(
        host.Action.serviceConfigSave,
        configure: (r) =>
            ServiceCodec.writeConfig(update, r.initServiceConfig()),
        decode: ServiceCodec.configResult,
        clearReply: true,
      );

  @override
  Future<StoredServiceConfig> disableServiceConfig(
    String id,
    BigInt expectedRevision,
  ) => _callDecoded<StoredServiceConfig>(
    host.Action.serviceConfigDisable,
    configure: (r) => ServiceCodec.writeConfigDisable(id, expectedRevision, r),
    decode: ServiceCodec.configResult,
    clearReply: true,
  );

  @override
  Future<ServiceAuthorityPage> serviceAuthorityPage({
    Uint8List? after,
    Uint8List? snapshot,
  }) {
    final cursor = after == null ? null : Uint8List.fromList(after);
    final bound = snapshot == null ? null : Uint8List.fromList(snapshot);
    return _callDecoded<ServiceAuthorityPage>(
      host.Action.serviceAuthorityPage,
      configure: (r) =>
          ServiceCodec.writeAuthorityPage(r, after: cursor, snapshot: bound),
      decode: ServiceCodec.authorityPage,
      clearReply: true,
    );
  }

  @override
  Future<IssuedServiceAuthentication> issueServiceAuthentication({
    required Uint8List reference,
    required BigInt expectedRevision,
    required String principalId,
    required int lifetimeDays,
  }) {
    final owned = Uint8List.fromList(reference);
    return _callDecoded<IssuedServiceAuthentication>(
      host.Action.serviceAuthenticationIssue,
      configure: (r) => ServiceCodec.writeAuthentication(
        r,
        reference: owned,
        expectedRevision: expectedRevision,
        principalId: principalId,
        lifetimeDays: lifetimeDays,
      ),
      decode: ServiceCodec.issuedAuthentication,
      clearReply: true,
    );
  }

  @override
  Future<StoredServiceAuthority> disableServiceAuthority(
    Uint8List reference,
    BigInt expectedRevision,
  ) {
    final owned = Uint8List.fromList(reference);
    return _callDecoded<StoredServiceAuthority>(
      host.Action.serviceAuthorityDisable,
      configure: (r) =>
          ServiceCodec.writeAuthorityDisable(owned, expectedRevision, r),
      decode: ServiceCodec.authorityResult,
      clearReply: true,
    );
  }

  @override
  Future<StoredServiceAuthority> saveServicePublication(
    ServicePublicationUpdate update,
  ) => _callDecoded<StoredServiceAuthority>(
    host.Action.servicePublicationSave,
    configure: (r) =>
        ServiceCodec.writePublication(update, r.initServicePublication()),
    decode: ServiceCodec.publicationResult,
    clearReply: true,
  );

  EndpointPolicy _endpointPolicy(host.EndpointPolicyReader row) {
    final methods = row.methods;
    if (methods == null || methods.length > 16) {
      throw const FormatException('Invalid endpoint methods');
    }
    final value = EndpointPolicy(
      packageId: row.packageId ?? '',
      packageDigest: Uint8List.fromList(row.packageDigest ?? []),
      origin: row.origin ?? '',
      profile: row.profile,
      methods: [
        for (final method in methods)
          method ?? (throw const FormatException('Missing endpoint method')),
      ],
      credentialReference: Uint8List.fromList(row.credentialReference ?? []),
      rootCertificate: Uint8List.fromList(row.rootCertificate ?? []),
      maxRequestBytes: row.maxRequestBytes,
      maxResponseBytes: row.maxResponseBytes,
      maxHeaderBytes: row.maxHeaderBytes,
      maxConcurrent: row.maxConcurrent,
      timeoutMs: row.timeoutMs,
      maxFrameBytes: row.maxFrameBytes,
    );
    _checkEndpointPolicy(value);
    return value;
  }

  void _checkEndpointPolicy(EndpointPolicy value, {bool forSave = false}) {
    const methods = {
      'GET',
      'HEAD',
      'POST',
      'PUT',
      'PATCH',
      'DELETE',
      'OPTIONS',
    };
    bool bounded(int n, int max) => n > 0 && n <= max;
    if (value.packageId.isEmpty ||
        value.packageId.length > 256 ||
        value.packageDigest.length != 32 ||
        value.packageDigest.every((v) => v == 0) ||
        value.origin.isEmpty ||
        value.origin.length > 2048 ||
        value.profile < 1 ||
        value.profile > 3 ||
        value.methods.isEmpty ||
        value.methods.length > 16 ||
        !value.methods.every((v) => RegExp(r'^[A-Z-]{1,32}$').hasMatch(v)) ||
        (forSave && !value.methods.every(methods.contains)) ||
        (value.credentialReference.isNotEmpty &&
            (value.credentialReference.length != 32 ||
                value.credentialReference.every((v) => v == 0))) ||
        value.rootCertificate.length > 32768 ||
        !bounded(value.maxRequestBytes, 65536) ||
        !bounded(value.maxResponseBytes, 65536) ||
        !bounded(value.maxHeaderBytes, 16384) ||
        !bounded(value.maxConcurrent, 128) ||
        !bounded(value.timeoutMs, 30000) ||
        !bounded(value.maxFrameBytes, 131072)) {
      throw const FormatException('Invalid endpoint policy');
    }
    for (var i = 1; i < value.methods.length; i++) {
      if (value.methods[i - 1].compareTo(value.methods[i]) >= 0) {
        throw const FormatException('Invalid endpoint method ordering');
      }
    }
  }

  StoredEndpoint _endpoint(host.EndpointInfoReader row) {
    final reference = Uint8List.fromList(row.reference ?? []);
    final revision = row.revisionBigInt;
    final created = row.createdMsBigInt;
    final expires = row.expiresMsBigInt;
    _credentialIdentity(reference, revision);
    if (created <= BigInt.zero ||
        expires <= created ||
        expires - created > BigInt.from(30 * 86400000)) {
      throw const FormatException('Invalid endpoint lifetime');
    }
    return StoredEndpoint(
      reference: reference,
      revision: revision,
      createdMs: created,
      expiresMs: expires,
      disabled: row.disabled,
      policy: _endpointPolicy(
        row.policy ?? (throw const FormatException('Missing endpoint policy')),
      ),
    );
  }

  @override
  Future<EndpointPage> endpointPage({
    Uint8List? after,
    Uint8List? snapshot,
  }) async {
    if ((after != null && after.length != 32) ||
        (snapshot != null && snapshot.length != 32)) {
      throw const FormatException('Invalid endpoint cursor');
    }
    final result = await _call(
      host.Action.endpointPage,
      configure: (r) {
        if (after != null) r.endpointCursor = after;
        if (snapshot != null) r.endpointSnapshot = snapshot;
      },
    );
    final entries = result.endpoints;
    final bound = Uint8List.fromList(result.endpointSnapshot ?? []);
    final next = Uint8List.fromList(result.endpointCursor ?? []);
    if (entries == null ||
        entries.length > 2 ||
        bound.length != 32 ||
        (next.isNotEmpty && next.length != 32)) {
      throw const FormatException('Invalid endpoint page');
    }
    return EndpointPage(
      entries: [for (final row in entries) _endpoint(row)],
      snapshot: bound,
      next: next.isEmpty ? null : next,
    );
  }

  StoredEndpoint _endpointResult(host.ResponseReader result) {
    final entries = result.endpoints;
    if (entries == null || entries.length != 1) {
      throw const FormatException('Endpoint update result unavailable');
    }
    return _endpoint(entries[0]);
  }

  @override
  Future<StoredEndpoint> saveEndpoint({
    required Uint8List reference,
    required BigInt expectedRevision,
    required BigInt registryRevision,
    required int lifetimeDays,
    required EndpointPolicy policy,
  }) async {
    _credentialIdentity(reference, expectedRevision, create: true);
    _checkEndpointPolicy(policy, forSave: true);
    if (registryRevision < BigInt.zero ||
        registryRevision > (BigInt.one << 63) - BigInt.one ||
        lifetimeDays < 1 ||
        lifetimeDays > 30) {
      throw const FormatException('Invalid endpoint approval');
    }
    return _endpointResult(
      await _call(
        host.Action.endpointSave,
        configure: (r) {
          r.endpointReference = reference;
          r.revisionBigInt = expectedRevision;
          r.endpointRegistryRevisionBigInt = registryRevision;
          r.endpointDays = lifetimeDays;
          final p = r.initEndpointPolicy();
          p.packageId = policy.packageId;
          p.packageDigest = policy.packageDigest;
          p.origin = policy.origin;
          p.profile = policy.profile;
          p.credentialReference = policy.credentialReference;
          p.rootCertificate = policy.rootCertificate;
          p.maxRequestBytes = policy.maxRequestBytes;
          p.maxResponseBytes = policy.maxResponseBytes;
          p.maxHeaderBytes = policy.maxHeaderBytes;
          p.maxConcurrent = policy.maxConcurrent;
          p.timeoutMs = policy.timeoutMs;
          p.maxFrameBytes = policy.maxFrameBytes;
          final methods = p.initMethods(policy.methods.length);
          for (var i = 0; i < policy.methods.length; i++) {
            methods[i] = policy.methods[i];
          }
        },
      ),
    );
  }

  @override
  Future<StoredEndpoint> disableEndpoint(StoredEndpoint expected) async {
    _credentialIdentity(expected.reference, expected.revision);
    return _endpointResult(
      await _call(
        host.Action.endpointDisable,
        configure: (r) {
          r.endpointReference = expected.reference;
          r.revisionBigInt = expected.revision;
        },
      ),
    );
  }

  StoredCredential _credential(host.CredentialInfoReader row) {
    final reference = Uint8List.fromList(row.reference ?? []);
    final revision = row.revisionBigInt;
    final created = row.createdMsBigInt;
    final expires = row.expiresMsBigInt;
    if (reference.length != 32 ||
        reference.every((b) => b == 0) ||
        revision <= BigInt.zero ||
        revision > (BigInt.one << 63) - BigInt.one ||
        created <= BigInt.zero ||
        expires <= created ||
        expires - created > BigInt.from(30 * 86400000)) {
      throw const FormatException('Invalid credential metadata');
    }
    return StoredCredential(
      reference: reference,
      revision: revision,
      createdMs: created,
      expiresMs: expires,
      disabled: row.disabled,
    );
  }

  @override
  Future<CredentialPage> credentialPage({
    Uint8List? after,
    Uint8List? snapshot,
  }) async {
    final result = await _call(
      host.Action.credentialPage,
      configure: (r) {
        if (after != null) r.credentialCursor = after;
        if (snapshot != null) r.credentialSnapshot = snapshot;
      },
    );
    final rows = result.credentials;
    final bound = Uint8List.fromList(result.credentialSnapshot ?? []);
    final cursor = Uint8List.fromList(result.credentialCursor ?? []);
    if (rows == null ||
        rows.length > 16 ||
        bound.length != 32 ||
        (cursor.isNotEmpty && cursor.length != 32)) {
      throw const FormatException('Invalid credential page');
    }
    return CredentialPage(
      entries: [for (final row in rows) _credential(row)],
      snapshot: bound,
      next: cursor.isEmpty ? null : cursor,
    );
  }

  StoredCredential _credentialResult(host.ResponseReader result) {
    final rows = result.credentials;
    if (rows == null || rows.length != 1) {
      throw const FormatException('Credential update result unavailable');
    }
    return _credential(rows[0]);
  }

  void _credentialIdentity(
    Uint8List reference,
    BigInt revision, {
    bool create = false,
  }) {
    if (revision < BigInt.zero ||
        revision > (BigInt.one << 63) - BigInt.one ||
        (reference.isEmpty
            ? !create || revision != BigInt.zero
            : reference.length != 32 ||
                  reference.every((b) => b == 0) ||
                  revision == BigInt.zero)) {
      throw const FormatException('Invalid credential update identity');
    }
  }

  @override
  Future<StoredCredential> saveCredential({
    required Uint8List reference,
    required BigInt expectedRevision,
    required String headerName,
    required String headerValue,
    required int lifetimeDays,
  }) async {
    _credentialIdentity(reference, expectedRevision, create: true);
    if (lifetimeDays < 1 ||
        lifetimeDays > 30 ||
        headerName.isEmpty ||
        headerName.length > 128 ||
        headerValue.isEmpty ||
        headerValue.length > 8192 ||
        !headerName.codeUnits.every((v) => v >= 0x21 && v <= 0x7e) ||
        !headerValue.codeUnits.every((v) => v >= 0x20 && v <= 0x7e)) {
      throw const FormatException('Invalid credential input');
    }
    return _credentialResult(
      await _call(
        host.Action.credentialSave,
        configure: (r) {
          r.credentialReference = reference;
          r.revisionBigInt = expectedRevision;
          r.credentialHeader = headerName;
          r.credentialSecret = headerValue;
          r.credentialDays = lifetimeDays;
        },
      ),
    );
  }

  @override
  Future<StoredCredential> disableCredential(StoredCredential expected) async {
    _credentialIdentity(expected.reference, expected.revision);
    return _credentialResult(
      await _call(
        host.Action.credentialDisable,
        configure: (r) {
          r.credentialReference = expected.reference;
          r.revisionBigInt = expected.revision;
        },
      ),
    );
  }

  @override
  Future<void> configureExternalIo(
    PluginLibraryEntry entry,
    BigInt revision,
    List<String> approved,
  ) async {
    await _call(
      host.Action.pluginApproveIo,
      configure: (r) {
        _externalSelection(r, entry, revision);
        final decisions = r.initApprovedIoCapabilities(approved.length);
        for (var index = 0; index < approved.length; index++) {
          decisions[index] = approved[index];
        }
      },
    );
  }

  @override
  Future<void> removeExternal(PluginLibraryEntry entry, BigInt revision) async {
    await _call(
      host.Action.pluginRemove,
      configure: (r) => _externalSelection(r, entry, revision),
    );
  }

  @override
  Future<Uint8List> transformExternal(
    PluginLibraryEntry entry,
    BigInt revision,
    PluginTransformHandler handler,
    Uint8List input,
  ) async {
    final response = await _call(
      host.Action.pluginTransform,
      configure: (r) {
        _externalSelection(r, entry, revision);
        r.handler = handler.name;
        r.inputType = handler.inputType;
        r.outputType = handler.outputType;
        r.payload = input;
      },
    );
    return Uint8List.fromList(response.payload ?? []);
  }

  @override
  PluginUiTransport createExternalPluginUi(
    PluginLibraryEntry entry,
    BigInt revision,
  ) => _WorkbenchUiTransport(this, entry: entry, expectedRevision: revision);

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

  @override
  Future<ServiceRunSnapshot> startServiceRun(ServiceRunRequest request) async {
    ServiceRunValidation.request(request);
    try {
      return await _callDecoded<ServiceRunSnapshot>(
        host.Action.serviceRunStart,
        configure: (r) =>
            ServiceRunCodec.writeRequest(request, r.initServiceRun()),
        decode: (r) =>
            ServiceRunCodec.snapshot(r, expectedSubmission: request.submission),
        clearReply: true,
        updatePresentation: false,
      );
    } on _HostResponseError catch (error) {
      throw ServiceRunStartFailure(error.message);
    }
  }

  @override
  Future<ServiceTlsSelection> inspectServiceTls({
    required String certificatePath,
    required String privateKeyPath,
  }) {
    ServiceRunValidation.tlsPath(certificatePath);
    ServiceRunValidation.tlsPath(privateKeyPath);
    return _callDecoded<ServiceTlsSelection>(
      host.Action.serviceTlsInspect,
      configure: (r) {
        final selected = r.initServiceTls();
        selected.certificatePath = certificatePath;
        selected.privateKeyPath = privateKeyPath;
      },
      decode: (r) => ServiceRunCodec.tlsSelection(
        r,
        certificatePath: certificatePath,
        privateKeyPath: privateKeyPath,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceTlsIdentityPage> tlsIdentityPage({
    Uint8List? after,
    Uint8List? snapshot,
  }) {
    final cursor = after == null ? null : ServiceRunValidation.identity(after);
    final frozenSnapshot = snapshot == null
        ? null
        : ServiceRunValidation.identity(snapshot);
    if (cursor != null && frozenSnapshot == null) {
      throw const FormatException('TLS identity snapshot required');
    }
    return _callDecoded<ServiceTlsIdentityPage>(
      host.Action.tlsIdentityPage,
      configure: (r) {
        if (cursor != null) r.serviceCursor = cursor;
        if (frozenSnapshot != null) r.serviceSnapshot = frozenSnapshot;
      },
      decode: (r) => ServiceTlsIdentityCodec.page(
        r,
        after: cursor,
        expectedSnapshot: frozenSnapshot,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceTlsIdentityInfo> saveTlsIdentity({
    required ServiceTlsSelection selection,
    required Uint8List reference,
    required BigInt expectedRevision,
  }) {
    final frozenReference = Uint8List.fromList(reference).asUnmodifiableView();
    final frozen = ServiceTlsSelection(
      certificatePath: selection.certificatePath,
      privateKeyPath: selection.privateKeyPath,
      certificateSha256: selection.certificateSha256,
      validity: selection.validity,
    );
    ServiceRunValidation.tlsMutation(
      frozenReference,
      expectedRevision,
      create: true,
    );
    ServiceRunValidation.tlsSelection(frozen);
    if (expectedRevision == ServiceRunValidation.maxTlsRevision) {
      throw const FormatException('TLS identity revision exhausted');
    }
    return _callDecoded<ServiceTlsIdentityInfo>(
      host.Action.tlsIdentitySave,
      configure: (r) {
        r.serviceReference = frozenReference;
        r.revisionBigInt = expectedRevision;
        ServiceRunCodec.writeTls(frozen, r.initServiceTls());
      },
      decode: (r) => ServiceTlsIdentityCodec.saved(
        r,
        reference: frozenReference,
        revision: expectedRevision + BigInt.one,
        certificateSha256: frozen.certificateSha256,
        disabled: false,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceTlsIdentityInfo> disableTlsIdentity(
    ServiceTlsIdentityInfo expected,
  ) {
    final choice = expected.choice;
    ServiceRunValidation.tlsIdentity(choice);
    if (!expected.disabled &&
        choice.revision == ServiceRunValidation.maxTlsRevision) {
      throw const FormatException('TLS identity revision exhausted');
    }
    return _callDecoded<ServiceTlsIdentityInfo>(
      host.Action.tlsIdentityDisable,
      configure: (r) {
        r.serviceReference = choice.reference;
        r.revisionBigInt = choice.revision;
      },
      decode: (r) => ServiceTlsIdentityCodec.saved(
        r,
        reference: choice.reference,
        revision:
            choice.revision + (expected.disabled ? BigInt.zero : BigInt.one),
        certificateSha256: choice.certificateSha256,
        disabled: true,
      ),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<ServiceRunSnapshot> serviceRunStatus({Uint8List? key}) {
    final owned = key == null ? null : ServiceRunValidation.identity(key);
    return _callDecoded<ServiceRunSnapshot>(
      host.Action.serviceRunStatus,
      configure: (r) {
        if (owned != null) r.ioKey = owned;
      },
      decode: (r) => ServiceRunCodec.snapshot(r, expectedKey: owned),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<OwnerCommandSnapshot> submitServiceCommand(
    Uint8List task,
    Uint8List submission,
    Uint8List frame,
  ) async {
    final taskId = ServiceRunValidation.identity(task);
    final attempt = ServiceRunValidation.identity(submission);
    ServiceRunValidation.command(frame);
    // The caller owns its original frame. Protect this asynchronous queue copy
    // until host_request has serialized and wiped its own command envelope.
    final input = Uint8List.fromList(frame);
    try {
      return await _callDecoded<OwnerCommandSnapshot>(
        host.Action.commandSubmit,
        configure: (r) {
          r.ioKey = taskId;
          r.commandSubmission = attempt;
          r.payload = input;
        },
        decode: (r) => ServiceRunCodec.command(r, expectedSubmission: attempt),
        clearReply: true,
        updatePresentation: false,
      );
    } finally {
      input.fillRange(0, input.length, 0);
    }
  }

  Future<OwnerCommandSnapshot> _serviceCommandAction(
    host.Action action,
    Uint8List task,
    Uint8List key,
  ) {
    final taskId = ServiceRunValidation.identity(task);
    final commandId = ServiceRunValidation.identity(key);
    return _callDecoded<OwnerCommandSnapshot>(
      action,
      configure: (r) {
        r.ioKey = taskId;
        r.commandKey = commandId;
      },
      decode: (r) => ServiceRunCodec.command(r, expectedKey: commandId),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<OwnerCommandSnapshot> serviceCommandStatus(
    Uint8List task,
    Uint8List key,
  ) => _serviceCommandAction(host.Action.commandStatus, task, key);

  @override
  Future<OwnerCommandSnapshot> serviceCommandBySubmission(
    Uint8List task,
    Uint8List submission,
  ) {
    final taskId = ServiceRunValidation.identity(task);
    final attempt = ServiceRunValidation.identity(submission);
    return _callDecoded<OwnerCommandSnapshot>(
      host.Action.commandStatus,
      configure: (r) {
        r.ioKey = taskId;
        r.commandSubmission = attempt;
      },
      decode: (r) => ServiceRunCodec.command(r, expectedSubmission: attempt),
      clearReply: true,
      updatePresentation: false,
    );
  }

  @override
  Future<OwnerCommandSnapshot> cancelServiceCommand(
    Uint8List task,
    Uint8List key,
  ) => _serviceCommandAction(host.Action.commandCancel, task, key);

  @override
  Future<OwnerCommandRead> readServiceCommand(Uint8List task, Uint8List key) {
    final taskId = ServiceRunValidation.identity(task);
    final commandId = ServiceRunValidation.identity(key);
    return _callDecoded<OwnerCommandRead>(
      host.Action.commandRead,
      configure: (r) {
        r.ioKey = taskId;
        r.commandKey = commandId;
      },
      decode: (r) => ServiceRunCodec.read(r, expectedKey: commandId),
      clearReply: true,
      updatePresentation: false,
    );
  }

  void _fail(Object error) {
    _failure ??= error;
    _agentSessions?.dispose();
    _buffer.fillRange(0, _buffer.length, 0);
    _buffer.clear();
    final pending = _response;
    _response = null;
    if (pending != null && !pending.isCompleted) pending.completeError(error);
  }

  void _receive(List<int> bytes) {
    try {
      if (_failure != null) return;
      final cap = _response == null ? 256 * 1024 : _responseFrameCap;
      if (_buffer.length + bytes.length > cap + 4) {
        _fail(const FormatException('内容服务消息过大'));
        return;
      }
      _buffer.addAll(bytes);
      if (_buffer.length < 4) return;
      final size = ByteData.sublistView(
        Uint8List.fromList(_buffer.take(4).toList()),
      ).getUint32(0, Endian.little);
      if (size == 0 || size > cap || _buffer.length > cap + 4) {
        _fail(const FormatException('内容服务消息过大'));
        return;
      }
      if (_buffer.length < size + 4) return;
      if (_buffer.length != size + 4 || _response == null) {
        _fail(const FormatException('内容服务响应顺序错误'));
        return;
      }
      final reply = Uint8List(size)..setRange(0, size, _buffer, 4);
      _buffer.fillRange(0, _buffer.length, 0);
      _buffer.clear();
      final pending = _response!;
      _response = null;
      pending.complete(reply);
    } finally {
      // Process stdout has one subscriber. Erase writable delivered chunks after
      // copying them; immutable runtime-owned chunks cannot be guaranteed wiped.
      try {
        bytes.fillRange(0, bytes.length, 0);
      } on UnsupportedError {
        // The aggregation buffer and owned decoded frame are still cleared.
      }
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
  Future<host.ResponseReader> _call(
    host.Action action, {
    void Function(host.RequestBuilder)? configure,
    Duration requestTimeout = const Duration(seconds: 60),
  }) => _callDecoded<host.ResponseReader>(
    action,
    configure: configure,
    requestTimeout: requestTimeout,
    decode: (reply) => reply,
  );

  /// Decode owned service models before clearing the private reply frame.
  /// Native readers borrow that frame; a decoder must not return reader views.
  Future<T> _callDecoded<T>(
    host.Action action, {
    void Function(host.RequestBuilder)? configure,
    Duration requestTimeout = const Duration(seconds: 60),
    required T Function(host.ResponseReader) decode,
    bool clearReply = false,
    bool updatePresentation = true,
    ThemePackageSelection? themeSelection,
  }) {
    if (_isScheduler(action)) {
      return _exchangeDecoded(
        action,
        configure: configure,
        requestTimeout: requestTimeout,
        decode: decode,
        clearReply: clearReply,
        updatePresentation: updatePresentation,
      );
    }
    final completion = Completer<T>();
    _businessQueue = _businessQueue.then((_) async {
      try {
        completion.complete(
          await _exchangeDecoded(
            action,
            configure: configure,
            requestTimeout: requestTimeout,
            decode: decode,
            clearReply: clearReply,
            updatePresentation: updatePresentation,
            routeBusiness: true,
            themeSelection: themeSelection,
          ),
        );
      } catch (error, stack) {
        completion.completeError(error, stack);
      }
    });
    return completion.future;
  }

  Future<T> _exchangeDecoded<T>(
    host.Action action, {
    void Function(host.RequestBuilder)? configure,
    Duration requestTimeout = const Duration(seconds: 60),
    required T Function(host.ResponseReader) decode,
    bool clearReply = false,
    bool updatePresentation = true,
    bool routeBusiness = false,
    Duration Function()? remainingBudget,
    ThemePackageSelection? themeSelection,
  }) {
    // Preserve the original fenced-transport diagnosis while EOF cleanup runs.
    if (_failure != null) return Future.error(_failure!);
    if (_closingProcess != null) {
      return Future.error(StateError('Content service is closing'));
    }
    final completion = Completer<T>();
    _queue = _queue.then((_) async {
      Uint8List? receivedBytes;
      Uint8List? qualificationStartupRequest;
      Uint8List? schedulerKey;
      Completer<Uint8List>? pendingReply;
      Never transportTimeout() {
        final error = TimeoutException('内容服务响应超时');
        _fail(error);
        // EOF requests original-owner cleanup; a timer never proves exit.
        unawaited(close().catchError((Object _) {}));
        throw error;
      }

      try {
        if (_failure != null) throw _failure!;
        if (themeSelection != null &&
            (channel is! WorkbenchDeviceThemes ||
                _serviceRoute != null ||
                _serviceAdmissionUncertain)) {
          throw StateError('Theme import requires the local browser workbench');
        }
        remainingBudget?.call();
        // Choose only when this actual pipe slot is reached. A preceding
        // service-start receipt has already updated the observed owner here.
        if (routeBusiness && _serviceAdmissionUncertain) {
          throw StateError(
            'Service admission outcome is unknown; inspect its current status',
          );
        }
        if (routeBusiness && _serviceRoute != null) {
          final service = _serviceRoute!;
          unawaited(
            _throughService(
              action,
              service,
              configure: configure,
              requestTimeout: requestTimeout,
              decode: decode,
              clearReply: clearReply,
              updatePresentation: updatePresentation,
            ).then<void>(
              completion.complete,
              onError: completion.completeError,
            ),
          );
          return;
        }
        late Completer<Uint8List> response;
        String? draftToken;
        await sendHostRequest(
          action,
          configure: (r) {
            configure?.call(r);
            if (channel is WorkbenchDraftDeviceFiles &&
                (action == host.Action.completeEditorDraftImport ||
                    action == host.Action.exportEditorDraftImport)) {
              final selected = r.asReader().selectedPath;
              if (selected != null && selected.isNotEmpty) draftToken = selected;
            }
            if (_isScheduler(action)) {
              final key = r.asReader().ioKey;
              schedulerKey = key == null ? null : Uint8List.fromList(key);
            }
          },
          send: (payload) async {
            if (_qualification != null &&
                !_qualification.openCompleted &&
                action == host.Action.pageVersioned) {
              qualificationStartupRequest = Uint8List.fromList(payload);
            }
            response = _response = pendingReply = Completer<Uint8List>();
            // EOF can fail this response while send/flush is still pending.
            // Observe it immediately to avoid an unhandled asynchronous error;
            // awaiting the same future below still delivers the original error.
            response.future.ignore();
            await (draftToken != null
                    ? (channel as WorkbenchDraftDeviceFiles).sendDraftFile(
                        payload,
                        draftToken!,
                        exporting: action == host.Action.exportEditorDraftImport,
                      )
                    : themeSelection == null
                    ? channel.send(payload)
                    : (channel as WorkbenchDeviceThemes).sendThemePackage(
                        payload,
                        themeSelection,
                      ))
                .timeout(
                  remainingBudget?.call() ?? requestTimeout,
                  onTimeout: transportTimeout,
                );
          },
        );
        final bytes = receivedBytes = await response.future.timeout(
          remainingBudget?.call() ?? requestTimeout,
          onTimeout: transportTimeout,
        );
        remainingBudget?.call();
        final reply = readMessage(
          bytes,
          maxBytes: ServiceRunCodec.responseMaxBytes(action),
        ).getRoot(host.responseFactory);
        if (reply.version != 1 || !_same(reply.digest, contract.hostDigest)) {
          throw const FormatException('内容服务版本不匹配');
        }
        final maskServiceObservation =
            _isScheduler(action) && _serviceRoute != null;
        _checkBusinessReply(
          action,
          reply,
          updatePresentation: updatePresentation && !maskServiceObservation,
        );
        final decoded = decode(reply);
        _observeScheduler(action, reply, expectedTask: schedulerKey);
        if (maskServiceObservation &&
            _serviceRoute == null &&
            updatePresentation) {
          _checkBusinessReply(action, reply, updatePresentation: true);
        }
        if (qualificationStartupRequest != null) {
          _qualification!.recordStartup(qualificationStartupRequest!, bytes);
        }
        completion.complete(decoded);
      } catch (e, stack) {
        if (action == host.Action.serviceRunStart &&
            pendingReply != null &&
            e is! _HostResponseError) {
          _serviceAdmissionUncertain = true;
        }
        if (pendingReply != null && receivedBytes == null) {
          // A failed write/flush cannot prove whether the host accepted this
          // request. Fence the channel so a late reply can never satisfy a
          // different request, including a one-time authentication receipt.
          _fail(StateError('Content service transport outcome is unknown'));
          unawaited(close().catchError((Object _) {}));
        }
        completion.completeError(e, stack);
      } finally {
        if (receivedBytes case final bytes?) {
          if (clearReply) bytes.fillRange(0, bytes.length, 0);
        } else if (pendingReply case final pending?) {
          // A write/flush failure can race a completed reply. Also erase that
          // owned frame when it arrives, without retrying the request.
          unawaited(
            pending.future.then<void>((bytes) {
              if (clearReply) bytes.fillRange(0, bytes.length, 0);
            }, onError: (Object _, StackTrace _) {}),
          );
        }
      }
    });
    return completion.future;
  }

  wire.ResponseReader _payload(Uint8List? bytes) {
    if (bytes == null) throw const FormatException('缺少内容响应');
    final r = readMessage(bytes).getRoot(wire.responseFactory);
    if (r.version != 1 || !_same(r.digest, contract.workbenchDigest)) {
      throw const FormatException('工作台插件版本不匹配');
    }
    return r;
  }

  @override
  Iterable<String> knownContentIds() => _revisions.keys.toList(growable: false);

  @override
  BigInt? knownContentRevision(String id) => _revisions[id];

  @override
  bool? knownContentDeleted(String id) => _knownDeleted[id];

  void _rememberRevision(String id, BigInt revision) {
    final previous = _revisions[id];
    if (previous == null || previous <= revision) {
      _revisions[id] = revision;
    }
  }

  Future<({Idea idea, BigInt revision})> _readCurrent(
    String id, {
    BigInt? minimum,
    BigInt? receiptRevision,
  }) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final current = await _call(
        host.Action.read,
        configure: (r) => r.id = id,
      );
      final revision = current.revisionBigInt;
      final known = _revisions[id];
      if (revision < (minimum ?? BigInt.zero) ||
          (known != null && revision < known)) {
        continue;
      }
      final idea = await _idea(
        current,
        trackRevision: false,
        historicalReceipt:
            receiptRevision != null && revision != receiptRevision,
      );
      final latestKnown = _revisions[id];
      if (latestKnown != null && revision < latestKnown) continue;
      _rememberRevision(id, revision);
      _knownDeleted[id] = idea.contentDeleted;
      return (idea: idea, revision: revision);
    }
    throw StateError('Current content changed during read');
  }

  Future<Idea> _currentAfterCommit(
    String id,
    host.ResponseReader receipt,
  ) async {
    // A receipt can describe an earlier operation. Read the actual card before
    // allowing any result (especially a delete) to replace visible content.
    try {
      return (await _readCurrent(
        id,
        minimum: receipt.revisionBigInt,
        receiptRevision: receipt.revisionBigInt,
      )).idea;
    } catch (error) {
      throw WorkbenchCommittedRefreshFailure(error);
    }
  }

  Future<Idea> _idea(
    host.ResponseReader reply, {
    bool trackRevision = true,
    bool historicalReceipt = false,
  }) async {
    final r = _payload(reply.payload).idea!;
    final id = r.id!;
    final attachments = <IdeaAttachment>[];
    for (final a in r.assets ?? <wire.AssetReader>[]) {
      final key = '$id/${a.id}';
      var item = _assets[key];
      if (_deviceFiles case final files?) {
        if (item == null || !files.hasDevicePreview(item.source)) {
          final exported = await _deviceFileJob(
            (files) => files.exportDeviceFile(
              id,
              a.id!,
              a.name!,
              TextureKind.values.byName(a.kind!),
            ),
          );
          if (exported.bytes != a.bytesBigInt) {
            files.releaseDevicePreview(exported.source);
            throw const FormatException(
              'Attachment length differs from current content',
            );
          }
          item = IdeaAttachment.versioned(
            source: exported.source,
            byteLength: exported.bytes,
            pluginId: a.id!,
          );
          _assets[key] = item;
        }
        attachments.add(item);
        continue;
      }
      if (item != null &&
          item.source.local &&
          !await File(item.source.location).exists()) {
        _assets.remove(key);
        item = null;
      }
      if (item == null) {
        final extension = (a.name ?? '')
            .split('.')
            .last
            .toLowerCase()
            .replaceAll(RegExp('[^a-z0-9]'), '');
        final path = '${cache.path}/${id}_${a.id}.$extension';
        // A fresh host-verified extraction is used for each session. Existing
        // cache names are avoided; user exports are separate platform actions.
        final file = File(
          '$path.${DateTime.now().microsecondsSinceEpoch}.$extension',
        );
        await _call(
          host.Action.exportFile,
          configure: (out) {
            out.id = id;
            out.attachment = a.id;
            out.selectedPath = file.path;
          },
        );
        _sessionPreviewFiles.add(file.path);
        item = IdeaAttachment(
          source: TextureSource(
            location: file.path,
            name: a.name!,
            kind: TextureKind.values.byName(a.kind!),
            local: true,
          ),
          size: a.bytes,
          pluginId: a.id,
        );
        _assets[key] = item;
      }
      attachments.add(item);
    }
    final idea = Idea(
      r.title ?? '',
      r.description ?? '',
      r.category!,
      Idea.icons[r.icon],
      Color(r.color),
      id: id,
      stage: r.stage,
      favorite: r.favorite,
      todos: [...?r.todos].whereType<String>().toList(),
      completed: {...?r.completed}.whereType<String>().toSet(),
      hypothesis: r.hypothesis ?? '',
      conclusion: r.conclusion ?? '',
      attachments: attachments,
      contentRevision: reply.revisionBigInt,
      contentOwner: this,
      contentDeleted: r.deleted,
      historicalReceipt: historicalReceipt,
    );
    if (trackRevision) _rememberRevision(id, reply.revisionBigInt);
    return idea;
  }

  /// A complete, format-aware presentation snapshot. No attachment extraction,
  /// migration or legacy JSON conversion is performed here. The known revision
  /// fence includes mutations completed while the page walk was awaiting I/O.
  Future<List<VersionedContentRecord>> loadVersioned({int pageLimit = 128}) =>
      scanVersionedContent(
        versionedContent,
        pageLimit: pageLimit,
        knownRevisions: () => {
          for (final entry in _revisions.entries) entry.key: entry.value,
        },
      );

  @override
  Future<List<Idea>> loadWorkspaceContent() => _loadWorkspaceContent(this);

  @override
  Future<Idea> workspaceRecord(VersionedContentRecord record) =>
      _workspaceRecord(this, record);

  @override
  Future<Idea> applyWorkspaceTask(
    String operation,
    Idea idea,
    TaskEditCommand command,
  ) => _applyWorkspaceTask(this, operation, idea, command);

  @override
  Future<Idea> applyWorkspaceCard(
    String operation,
    Idea idea,
    CardEditCommand command,
  ) => _applyWorkspaceCard(this, operation, idea, command);
  Future<List<Idea>> load() async {
    final ideas = <String, Idea>{};
    final revisions = <String, BigInt>{};
    var cursor = '';
    do {
      final page = await _call(
        host.Action.page,
        configure: (r) {
          r.cursor = cursor;
          r.limit = 128;
        },
      );
      cursor = page.cursor ?? '';
      for (final id in page.ids ?? <String?>[]) {
        final current = await _readCurrent(id!);
        revisions[id] = current.revision;
        if (!current.idea.contentDeleted) {
          ideas[id] = current.idea;
        }
      }
    } while (cursor.isNotEmpty);
    // Include cards first observed by a concurrent operation after the page
    // walk. Check again after every awaited read, then publish with no await.
    for (var attempt = 0; attempt < 3; attempt++) {
      for (final id in _revisions.keys.toList()) {
        final known = _revisions[id]!;
        final scanned = revisions[id];
        if (scanned != null && scanned >= known) continue;
        final current = await _readCurrent(id);
        revisions[id] = current.revision;
        if (current.idea.contentDeleted) {
          ideas.remove(id);
        } else {
          ideas[id] = current.idea;
        }
      }
      final complete = _revisions.entries.every((entry) {
        final scanned = revisions[entry.key];
        return scanned != null && scanned >= entry.value;
      });
      if (complete) return ideas.values.toList().reversed.toList();
    }
    throw StateError('Content changed during page scan');
  }

  void _writeIdea(
    wire.IdeaBuilder b,
    Idea idea,
    List<IdeaAttachment> attachments, {
    bool includeImportAliases = false,
  }) {
    b.id = idea.id;
    b.title = idea.title;
    var description = idea.description;
    for (var i = 0; i < attachments.length; i++) {
      final old = idea.attachments[i].source;
      final target = 'attachment:${attachments[i].pluginId}';
      final names = {
        old.location,
        old.name,
        Uri.encodeComponent(old.location),
        Uri.encodeComponent(old.name),
        if (includeImportAliases)
          ...?_importAliases['${idea.id}/${attachments[i].pluginId}'],
      }.toList()..sort((a, b) => b.length.compareTo(a.length));
      for (final name in names) {
        description = description.replaceAll(
          RegExp('attachment:${RegExp.escape(name)}(?=[\\s)>]|\u0024)'),
          target,
        );
      }
    }
    b.description = description;
    b.category = idea.category;
    b.stage = idea.stage;
    b.hypothesis = idea.hypothesis;
    b.conclusion = idea.conclusion;
    b.favorite = idea.favorite;
    b.icon = Idea.icons.indexOf(idea.icon).clamp(0, 3);
    b.color = idea.color.toARGB32();
    final todos = b.initTodos(idea.todos.length);
    for (var i = 0; i < idea.todos.length; i++) {
      todos[i] = idea.todos[i];
    }
    final completed = idea.completed.toList();
    final done = b.initCompleted(completed.length);
    for (var i = 0; i < completed.length; i++) {
      done[i] = completed[i];
    }
    final assets = b.initAssets(attachments.length);
    for (var i = 0; i < attachments.length; i++) {
      final a = attachments[i];
      final out = assets[i];
      out.id = a.pluginId!;
      out.name = a.source.name;
      out.kind = a.source.kind.name;
      out.bytes = a.size;
    }
  }

  Future<IdeaAttachment> _importAttachment(
    String target,
    IdeaAttachment a,
  ) async {
    if (a.pluginId != null) return a;
    late final IdeaAttachment item;
    if (_deviceFiles != null) {
      item = await _deviceFileJob((files) => files.importDeviceFile(target, a));
    } else {
      final r = await _call(
        host.Action.importFile,
        configure: (r) {
          r.id = target;
          r.selectedPath = a.source.location;
          r.name = a.source.name;
          r.kind = a.source.kind.name;
        },
      );
      final asset = _payload(r.payload).idea!.assets![0];
      item = IdeaAttachment(
        source: a.source,
        size: asset.bytes,
        pluginId: asset.id,
      );
    }
    _importAliases['$target/${item.pluginId}'] = {
      a.source.location,
      a.source.name,
      Uri.encodeComponent(a.source.location),
      Uri.encodeComponent(a.source.name),
    };
    // Keep aliases as text only; they never own the read cache.
    // A selected editor file is a staging source, not a durable read cache.
    // Materialize confirmed content through _idea's host export instead.
    return item;
  }

  @override
  Future<List<Idea>> refreshEditorContent() => loadWorkspaceContent();

  @override
  Future<WorkbenchEditorSession> openEditor(
    String target, {
    required bool create,
  }) => _openLegacyEditor(target, create: create);

  Future<WorkbenchEditorSession> _openLegacyEditor(
    String target, {
    required bool create,
    BigInt? expectedRevision,
  }) async {
    final revision =
        expectedRevision ??
        (create ? BigInt.zero : _revisions[target] ?? BigInt.zero);
    if (!create && revision == BigInt.zero) throw StateError('请先重新读取要编辑的卡片。');
    final response = await _call(
      host.Action.openCaptureScope,
      configure: (r) {
        r.id = target;
        r.revisionBigInt = revision;
      },
    );
    final scope = response.captureScope ?? '';
    if (scope.isEmpty) throw const FormatException('缺少编辑器会话标识');
    if (expectedRevision != null) {
      try {
        final current = await _readCurrent(target);
        if (_closingProcess != null ||
            current.revision != expectedRevision ||
            current.idea.contentDeleted ||
            current.idea.versioned != null) {
          throw StateError('The editor baseline changed before opening');
        }
      } catch (_) {
        try {
          await _call(
            host.Action.closeCaptureScope,
            configure: (r) => r.captureScope = scope,
          );
        } catch (_) {
          // A failed transport already invalidates this host-owned scope.
        }
        rethrow;
      }
    }
    return _NativeEditorSession(this, target, revision, scope, create);
  }

  Future<host.ResponseReader> _captureUpload(
    String correlation,
    Uint8List value,
    host.Action finish,
  ) async {
    final bytes = Uint8List.fromList(value);
    if (bytes.isEmpty || bytes.length > 4 * 1024 * 1024) {
      throw const FormatException('编辑器记录超过 4 MiB，请减少本次粘贴内容。');
    }
    final begin = await _call(
      host.Action.beginCaptureUpload,
      configure: (r) {
        r.operation = correlation;
        r.totalLength = bytes.length;
        r.sha256 = Uint8List.fromList(sha256.convert(bytes).bytes);
      },
    );
    final token = begin.transfer ?? '';
    if (token.isEmpty) throw const FormatException('缺少编辑器传输标识');
    try {
      for (var offset = 0; offset < bytes.length;) {
        final end = (offset + _partBytes).clamp(0, bytes.length);
        final reply = await _call(
          host.Action.appendCaptureUpload,
          configure: (r) {
            r.transfer = token;
            r.offset = offset;
            r.payload = Uint8List.sublistView(bytes, offset, end);
          },
        );
        if (reply.transfer != token || reply.offset != end) {
          throw const FormatException('编辑器上传确认不匹配');
        }
        offset = end;
      }
      return await _call(finish, configure: (r) => r.transfer = token);
    } catch (_) {
      try {
        await _call(
          host.Action.abortCaptureUpload,
          configure: (r) => r.transfer = token,
        );
      } catch (_) {
        /* Connection failure drops the host's bounded staging buffers. */
      }
      rethrow;
    }
  }

  @override
  Future<Idea> apply(
    PluginAction action,
    Idea idea, {
    String text = '',
    bool flag = false,
    String? operation,
    BigInt? sourceRevision,
  }) async {
    if (idea.contentOwner != null && !identical(idea.contentOwner, this)) {
      throw const FormatException('Content belongs to another workbench');
    }
    if (idea.versioned != null) {
      if (operation != null || sourceRevision != null) {
        throw ArgumentError('Use the versioned content API for a fixed operation');
      }
      return _applyVersionedWorkspaceAction(
        this,
        action,
        idea,
        text: text,
        flag: flag,
      );
    }
    if (!writable) throw StateError('工作台插件不可用，已有内容仍可查看和导出。');
    final attachments = <IdeaAttachment>[];
    if (action == PluginAction.create || action == PluginAction.edit) {
      for (final a in idea.attachments) {
        attachments.add(await _importAttachment(idea.id, a));
      }
    }
    final builder = MessageBuilder();
    final r = builder.initRoot(wire.requestFactory);
    r.version = 1;
    r.digest = Uint8List.fromList(contract.workbenchDigest);
    r.action = wire.Action.values.byName(action.name);
    r.text = text;
    r.flag = flag;
    if (action == PluginAction.create || action == PluginAction.edit) {
      _writeIdea(
        r.initProposed(),
        idea,
        attachments,
        includeImportAliases: true,
      );
    }
    final bytes = builder.serialize();
    if (bytes.length > 65536) {
      throw const FormatException('当前插件消息容量不足，请缩短正文或改为附件。');
    }
    final result = await _call(
      host.Action.mutate,
      configure: (r) {
        r.id = idea.id;
        r.operation =
            operation ?? 'ui-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
        r.revisionBigInt = action == PluginAction.create
            ? BigInt.zero
            : sourceRevision ?? _revisions[idea.id] ?? BigInt.zero;
        r.payload = bytes;
      },
    );
    return _currentAfterCommit(idea.id, result);
  }

  @override
  Future<List<String>> query(
    String section,
    String filter,
    String text,
    String sort, {
    String? operation,
  }) => versionedContent.query(
    section,
    filter,
    text,
    sort,
    operation: operation ?? newQueryOperationId(),
  );
  Future<Uint8List> service(Uint8List bytes) async => (await _call(
    host.Action.service,
    configure: (r) => r.payload = bytes,
  )).payload!;
  Future<Uint8List> capture(Uint8List bytes) async =>
      (await captureResult(bytes)).payload;
  Future<({Uint8List payload, String? ticket})> captureResult(
    Uint8List bytes, {
    String? scope,
    String? parent,
  }) async {
    final reply = await _call(
      host.Action.capture,
      configure: (r) {
        r.payload = bytes;
        r.captureScope = scope ?? '';
        r.captureParent = parent ?? '';
      },
    );
    final payload = reply.payload;
    final ticket = reply.captureTicket;
    if (payload == null ||
        (scope != null && (ticket == null || ticket.isEmpty))) {
      throw const FormatException('内容转换缺少结果或票据');
    }
    return (
      payload: payload,
      ticket: ticket == null || ticket.isEmpty ? null : ticket,
    );
  }

  static const maxPreferencesBytes = 4 * 1024 * 1024;
  BigInt? _fontRevision;
  FontChoice? _fontChoice;
  (String, BigInt, FontChoice)? _pendingFont;
  Future<void> _fontQueue = Future.value();
  FontChoice _readFontReply(host.ResponseReader reply) {
    final value = reply.uiFont;
    if (value == null) throw const FormatException('Missing font preference');
    final font = FontChoice(
      family: value.family ?? '',
      asset: value.asset ?? '',
      name: value.name ?? '',
    );
    font.validate();
    return font;
  }

  Future<FontChoice> readUiFont() async {
    final reply = await _call(host.Action.readUiFont);
    final font = _readFontReply(reply);
    _fontRevision = reply.revisionBigInt;
    _fontChoice = font;
    return font;
  }

  Future<void> _confirmFont((String, BigInt, FontChoice) request) async {
    final reply = await _call(
      host.Action.saveUiFont,
      configure: (r) {
        r.operation = request.$1;
        r.revisionBigInt = request.$2;
        final value = r.initUiFont();
        value.family = request.$3.family;
        value.asset = request.$3.asset;
        value.name = request.$3.name;
      },
    );
    if (_readFontReply(reply) != request.$3 ||
        reply.revisionBigInt != request.$2 + BigInt.one) {
      throw const FormatException('Font receipt mismatch');
    }
    _fontRevision = reply.revisionBigInt;
    _fontChoice = request.$3;
    _pendingFont = null;
  }

  Future<void> saveUiFont(FontChoice font) {
    font.validate();
    final result = _fontQueue.then((_) async {
      if (_fontRevision == null) await readUiFont();
      if (_pendingFont case final pending?) await _confirmFont(pending);
      if (_fontChoice == font) return;
      final request = _pendingFont = (
        newQueryOperationId(),
        _fontRevision!,
        font,
      );
      await _confirmFont(request);
    });
    _fontQueue = result.catchError((Object _) {});
    return result;
  }

  static const _partBytes = 32768;
  BigInt? _uiLocaleRevision;
  String? _uiLocale;
  (String, BigInt, String)? _pendingUiLocale;
  Future<void> _uiLocaleQueue = Future.value();
  Future<String> readUiLocale() async {
    final reply = await _call(host.Action.readUiLocale);
    final locale = utf8.decode(reply.payload ?? []);
    if (!isUiLocale(locale)) {
      throw const FormatException('Unsupported UI locale');
    }
    _uiLocaleRevision = reply.revisionBigInt;
    _uiLocale = locale;
    return locale;
  }

  Future<void> _confirmUiLocale((String, BigInt, String) request) async {
    final reply = await _call(
      host.Action.saveUiLocale,
      configure: (r) {
        r.operation = request.$1;
        r.revisionBigInt = request.$2;
        r.payload = Uint8List.fromList(utf8.encode(request.$3));
      },
    );
    if (utf8.decode(reply.payload ?? []) != request.$3 ||
        reply.revisionBigInt != request.$2 + BigInt.one) {
      throw const FormatException('Language preference receipt mismatch');
    }
    _uiLocale = request.$3;
    _uiLocaleRevision = reply.revisionBigInt;
    _pendingUiLocale = null;
  }

  Future<void> saveUiLocale(String locale) {
    final result = _uiLocaleQueue.then((_) async {
      if (!isUiLocale(locale)) {
        throw const FormatException('Unsupported UI locale');
      }
      if (_uiLocaleRevision == null) await readUiLocale();
      // A later explicit save first confirms the exact earlier operation. It
      // never replaces an uncertain operation's locale or expected revision.
      // There is no timer-based or autonomous retry.
      if (_pendingUiLocale case final request?) {
        await _confirmUiLocale(request);
      }
      if (_uiLocale == locale) return;
      final request = _pendingUiLocale = (
        newQueryOperationId(),
        _uiLocaleRevision!,
        locale,
      );
      await _confirmUiLocale(request);
    });
    _uiLocaleQueue = result.catchError((Object _) {});
    return result;
  }

  Future<void> _preferencesQueue = Future.value();
  Future<T> _preferencesJob<T>(Future<T> Function() job) {
    final result = Completer<T>();
    _preferencesQueue = _preferencesQueue.then((_) async {
      try {
        result.complete(await job());
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  Future<void> _abortPreferences(String token) async {
    try {
      await _call(
        host.Action.abortPreferences,
        configure: (r) => r.transfer = token,
      );
    } catch (_) {
      /* A closed connection drops its bounded staging buffers. */
    }
  }

  bool _preferencesRecoveryLoaded = false;
  SaveRecovery? _preferencesRecovery;
  Future<void> _restorePreferencesProposal() async {
    if (_preferencesRecoveryLoaded) return;
    final response = await _call(host.Action.pendingPreferences);
    final operation = response.preferencesOperation ?? '';
    final bytes = await _downloadPreferences(response);
    if (bytes != null) {
      if (operation.isEmpty) {
        throw const FormatException('Missing recovery operation');
      }
      _pendingPreferences = (operation, bytes);
      // Process exit and journal presence alone do not prove business outcome.
      _preferencesEffect = response.preferencesCommitted
          ? PreferencesEffect.locallyCommitted
          : PreferencesEffect.unknown;
      _preferencesCommitDigest = response.preferencesCommitted
          ? Uint8List.fromList(sha256.convert(bytes).bytes)
          : null;
      _preferencesRecovery = SaveRecovery(
        operation: operation,
        digest: sha256.convert(bytes).toString(),
        committed: response.preferencesCommitted,
        conflict: response.preferencesConflict,
      );
    } else if (operation.isNotEmpty) {
      throw const FormatException('Missing recovery proposal');
    }
    _preferencesRecoveryLoaded = true;
  }

  Future<SaveRecovery?> inspectSaveRecovery() => _preferencesJob(() async {
    _preferencesRecoveryLoaded = false;
    _preferencesRecovery = null;
    await _restorePreferencesProposal();
    return _preferencesRecovery;
  });

  Future<Uint8List?> resolveSaveRecovery(
    SaveRecovery observed, {
    required bool abandon,
  }) => _preferencesJob(() async {
    // Re-read before acting; a dialog is not a lease on the recovery slot.
    _preferencesRecoveryLoaded = false;
    _preferencesRecovery = null;
    await _restorePreferencesProposal();
    final current = _preferencesRecovery;
    if (current == null ||
        current.operation != observed.operation ||
        current.digest != observed.digest) {
      throw StateError('Save recovery changed; inspect again');
    }
    _preferencesFailureEpoch++;
    if (abandon) {
      if (current.committed) {
        throw StateError('Committed settings cannot be abandoned');
      }
      await _call(
        host.Action.abandonPreferences,
        configure: (r) {
          r.operation = current.operation;
          r.sha256 = Uint8List.fromList(
            sha256.convert(_pendingPreferences!.$2).bytes,
          );
        },
      );
      _pendingPreferences = null;
      _preferencesRecovery = null;
      return _readPreferences();
    }
    if (current.conflict) {
      throw StateError('Save recovery base revision conflict');
    }
    final request = _pendingPreferences!;
    final stored = current.committed
        ? await _acknowledgeCommittedPreferences(request)
        : await _sendPreferences(request);
    _preferencesRecovery = null;
    return stored;
  });

  Future<Uint8List?> readPreferences() => _preferencesJob(() async {
    await _restorePreferencesProposal();
    return _readPreferences();
  });
  Future<Uint8List?> _readPreferences() async {
    return _downloadPreferences(await _call(host.Action.readPreferences));
  }

  Future<Uint8List?> _downloadPreferences(host.ResponseReader response) async {
    if (response.totalLength == 0 && (response.payload?.isEmpty ?? true)) {
      return null;
    }
    final token = response.transfer ?? '';
    final total = response.totalLength;
    final digest = response.sha256;
    try {
      if (token.isEmpty ||
          total <= 0 ||
          total > maxPreferencesBytes ||
          digest?.length != 32) {
        throw const FormatException('配置快照无效');
      }
      final result = BytesBuilder(copy: false);
      var offset = 0;
      while (true) {
        final part = response.payload;
        if (response.transfer != token ||
            response.totalLength != total ||
            response.offset != offset ||
            !_same(response.sha256, digest!) ||
            part == null ||
            part.isEmpty ||
            part.length > _partBytes ||
            part.length > total - offset) {
          throw const FormatException('配置片段不匹配');
        }
        result.add(part);
        offset += part.length;
        if (offset == total) break;
        response = await _call(
          host.Action.readPreferencesPart,
          configure: (r) {
            r.transfer = token;
            r.offset = offset;
          },
        );
      }
      final bytes = result.takeBytes();
      if (!_same(sha256.convert(bytes).bytes, digest)) {
        throw const FormatException('配置校验失败');
      }
      return bytes;
    } catch (_) {
      await _abortPreferences(token);
      rethrow;
    }
  }

  (String, Uint8List)? _pendingPreferences;
  PreferencesEffect _preferencesEffect = PreferencesEffect.notSubmitted;
  Uint8List? _preferencesCommitDigest;
  int _preferencesFailureEpoch = 0;
  String? get pendingPreferencesOperation => _pendingPreferences?.$1;

  Future<Uint8List> savePreferences(Uint8List value) {
    // The caller may reuse its buffer while queued: freeze this proposal now.
    final bytes = Uint8List.fromList(value);
    final admittedEpoch = _preferencesFailureEpoch;
    return _preferencesJob(() async {
      try {
        await _restorePreferencesProposal();
        if (admittedEpoch != _preferencesFailureEpoch) {
          throw StateError(
            'An earlier preferences proposal requires explicit reconciliation',
          );
        }
        if (bytes.isEmpty || bytes.length > maxPreferencesBytes) {
          throw const FormatException('配置超过 4 MiB，原设置保留');
        }
        if (_pendingPreferences case final pending?) {
          // Explicit retry reconciles the original fixed proposal before a newer
          // draft may be sent. Aborting staging never proves commit rollback.
          final stored =
              _preferencesEffect == PreferencesEffect.locallyCommitted
              ? await _acknowledgeCommittedPreferences(pending)
              : await _sendPreferences(pending);
          if (_same(pending.$2, bytes)) return stored;
        }
        final request = _pendingPreferences = (
          'prefs-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}',
          bytes,
        );
        _preferencesEffect = PreferencesEffect.notSubmitted;
        _preferencesCommitDigest = null;
        return await _sendPreferences(request);
      } catch (_) {
        // Increment before the serialized job completes, so already queued
        // drafts cannot race ahead of this failed/unknown proposal.
        _preferencesFailureEpoch++;
        rethrow;
      }
    });
  }

  Future<Uint8List> _acknowledgeCommittedPreferences(
    (String, Uint8List) request,
  ) async {
    try {
      final stored = await _readPreferences();
      if (stored == null) {
        throw const FormatException('Committed preferences missing');
      }
      await _call(
        host.Action.acknowledgePreferences,
        configure: (r) {
          r.operation = request.$1;
          // The host may canonicalize the submitted wire. Confirm its receipt
          // digest, not a hash of the caller's noncanonical representation.
          r.sha256 = _preferencesCommitDigest;
        },
      );
      _pendingPreferences = null;
      return stored; // The current snapshot may be newer than the old receipt.
    } catch (error) {
      throw PreferencesSaveFailure(request.$1, _preferencesEffect, error);
    }
  }

  Future<Uint8List> _sendPreferences((String, Uint8List) request) async {
    final bytes = request.$2;
    var token = '';
    try {
      final begin = await _call(
        host.Action.beginPreferences,
        configure: (r) {
          r.operation = request.$1;
          r.totalLength = bytes.length;
          r.sha256 = Uint8List.fromList(sha256.convert(bytes).bytes);
        },
      );
      token = begin.transfer ?? '';
      if (token.isEmpty) throw const FormatException('缺少配置传输标识');
      for (var offset = 0; offset < bytes.length;) {
        final end = (offset + _partBytes).clamp(0, bytes.length);
        final reply = await _call(
          host.Action.appendPreferences,
          configure: (r) {
            r.transfer = token;
            r.offset = offset;
            r.payload = Uint8List.sublistView(bytes, offset, end);
          },
        );
        if (reply.transfer != token || reply.offset != end) {
          throw const FormatException('配置上传确认不匹配');
        }
        offset = end;
      }
      if (_preferencesEffect != PreferencesEffect.locallyCommitted) {
        _preferencesEffect = PreferencesEffect.unknown;
      }
      final committed = await _call(
        host.Action.finishPreferences,
        configure: (r) => r.transfer = token,
      );
      if (committed.totalLength <= 0 ||
          committed.totalLength > maxPreferencesBytes ||
          committed.sha256?.length != 32) {
        throw const FormatException('Invalid preferences commit receipt');
      }
      _preferencesEffect = PreferencesEffect.locallyCommitted;
      _preferencesCommitDigest = Uint8List.fromList(committed.sha256!);
      final stored = await _readPreferences();
      if (stored == null ||
          committed.totalLength != stored.length ||
          !_same(committed.sha256, sha256.convert(stored).bytes)) {
        throw const FormatException('配置提交后快照不匹配，请重新打开工作台确认');
      }
      await _call(
        host.Action.acknowledgePreferences,
        configure: (r) {
          r.operation = request.$1;
          r.sha256 = committed.sha256;
        },
      );
      _pendingPreferences = null;
      return stored;
    } catch (error) {
      if (token.isNotEmpty) await _abortPreferences(token);
      if (error is _HostResponseError &&
          error.code == 120 &&
          _preferencesEffect != PreferencesEffect.locallyCommitted) {
        _preferencesEffect = PreferencesEffect.notSubmitted;
        _pendingPreferences = null;
      }
      throw PreferencesSaveFailure(request.$1, _preferencesEffect, error);
    }
  }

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

class _WorkbenchUiTransport implements PluginUiTransport {
  _WorkbenchUiTransport(this.backend, {this.entry, this.expectedRevision});
  final RustWorkbench backend;
  final PluginLibraryEntry? entry;
  final BigInt? expectedRevision;
  BigInt? _generation;
  Future<PluginUiReply>? _opening;
  Future<void>? _closing;
  bool _closed = false;
  PluginUiReply _reply(host.ResponseReader r) {
    final generation = r.uiGenerationBigInt;
    _generation ??= generation;
    if (_generation != generation) throw const FormatException('表单代次不匹配');
    final failure = switch (r.uiCode) {
      0 => null,
      1 => PluginUiFailureKind.rejected,
      2 => PluginUiFailureKind.plugin,
      3 => PluginUiFailureKind.execution,
      4 => PluginUiFailureKind.unavailable,
      _ => throw const FormatException('未知表单状态'),
    };
    return PluginUiReply(
      view: r.uiView ?? '',
      generation: generation,
      revision: r.revisionBigInt,
      serial: r.uiSerialBigInt,
      documentBytes: failure == null ? r.payload : null,
      failure: failure == null
          ? null
          : PluginUiFailure(
              failure,
              r.uiFailure ?? '',
              hostMessage: switch (failure) {
                PluginUiFailureKind.rejected => PluginUiHostMessage.rejected,
                PluginUiFailureKind.execution => PluginUiHostMessage.execution,
                PluginUiFailureKind.unavailable =>
                  PluginUiHostMessage.unavailable,
                _ => null,
              },
            ),
    );
  }

  @override
  Future<PluginUiReply> open(String seed) {
    if (_closed || _opening != null) throw StateError('表单已打开或关闭');
    return _opening = backend
        ._call(
          entry == null ? host.Action.uiOpen : host.Action.externalUiOpen,
          configure: (r) {
            r.name = seed;
            if (entry != null) {
              backend._externalSelection(r, entry!, expectedRevision!);
            }
          },
        )
        .then(_reply);
  }

  @override
  Future<PluginUiReply> event(Uint8List bytes) async {
    if (_closed || _generation == null) throw StateError('表单不可用');
    return _reply(
      await backend._call(
        entry == null ? host.Action.uiEvent : host.Action.externalUiEvent,
        configure: (r) {
          if (entry != null) r.id = entry!.id;
          r.offsetBigInt = _generation!;
          r.payload = bytes;
        },
      ),
    );
  }

  @override
  Future<void> close() {
    final current = _closing;
    if (current != null) return current;
    late Future<void> observed;
    observed = _close().then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {
        if (identical(_closing, observed)) _closing = null;
        Error.throwWithStackTrace(error, stack);
      },
    );
    return _closing = observed;
  }

  Future<void> _close() async {
    _closed = true;
    try {
      await _opening;
    } catch (_) {
      return;
    }
    if (_generation != null) {
      await backend._call(
        entry == null ? host.Action.uiClose : host.Action.externalUiClose,
        configure: (r) {
          if (entry != null) r.id = entry!.id;
          r.offsetBigInt = _generation!;
        },
      );
    }
  }
}

final class _DraftCaptureTracker {
  final _events = <String>{};
  bool busy = false;
  Object? failure;
  bool get complete => !busy && failure == null;
  int get events => _events.length;
  Future<void> record(String id, Future<void> Function() submit) async {
    if (!complete) throw StateError('Original paste requires reconciliation');
    busy = true;
    try {
      await submit();
      _events.add(id);
    } catch (error) {
      failure = error;
      rethrow;
    } finally {
      busy = false;
    }
  }
}

class _NativeEditorSession
    implements
        WorkbenchEditorSession,
        WorkbenchEditorContinuation,
        WorkbenchEditorCommitSource,
        WorkbenchEditorOperationIdentity,
        WorkbenchEditorDraftCaptureIdentity,
        WorkbenchEditorDraftAssetBinding {
  _NativeEditorSession(
    this.owner,
    this.targetId,
    this.revision,
    this.scope,
    this.create,
  );
  final RustWorkbench owner;
  @override
  final String targetId;
  final BigInt revision;
  final String scope;
  final _draftCapture = _DraftCaptureTracker();
  @override
  ({String scope, int events, bool complete}) get draftCapture => (
    scope: scope,
    events: _draftCapture.events,
    complete: !_closed && _draftCapture.complete,
  );
  final bool create;
  late final _DraftAssetBinding _draftAssets = _DraftAssetBinding(
    owner,
    targetId,
    revision,
    scope,
    commitOperation,
  );
  @override
  Future<void> bindDraftAssets(
    EditorDraftRecord record,
    List<IdeaAttachment> selected,
  ) => _draftAssets.bind(record, selected).then((_) {});
  @override
  BigInt get sourceRevision => revision;
  @override
  late final String commitOperation =
      'editor-${DateTime.now().microsecondsSinceEpoch}-${owner._sequence++}';
  @override
  late final RustStudioPlugin studio = RustStudioPlugin(
    owner,
    captureScope: scope,
  );
  bool _closed = false;
  Future<void>? _closing;
  String? _operation, _fingerprint;
  Idea? _draft;
  EditorFields? _fields;
  final _attachments = <IdeaAttachment>[];
  Uint8List? _pendingBytes;
  Future<Idea>? _inFlight;
  Idea? _confirmed;
  String? _confirmedSnapshot;
  Future<WorkbenchEditorSession>? _continuation;
  bool _continued = false;

  EditorDraftCommitEvidence? _committedEvidence;
  Future<EditorDraftCommitEvidence>? _inspectingCommit;

  @override
  Future<EditorDraftCommitEvidence> inspectCommittedSource() {
    final operation = _operation;
    if (operation == null || _pendingBytes == null) {
      return Future.error(StateError('No original captured save to inspect'));
    }
    final cached = _committedEvidence;
    if (cached != null) return Future.value(cached);
    return _inspectingCommit ??= _inspectCommit(operation).whenComplete(() {
      _inspectingCommit = null;
    });
  }

  Future<EditorDraftCommitEvidence> _inspectCommit(String operation) async {
    final evidence = await owner.inspectEditorCommit(
      id: targetId,
      operation: operation,
    );
    if (operation != _operation ||
        evidence.id != targetId ||
        evidence.operation != operation ||
        evidence.sourceRevision != revision ||
        evidence.committedRevision != revision + BigInt.one) {
      throw const FormatException('Original editor commit proof changed');
    }
    // This historical evidence survives view/capture closure. It grants no
    // fresh permission and never replaces the current presentation baseline.
    return _committedEvidence = evidence;
  }

  @override
  Future<void> recordPaste(PasteInsertion insertion) async {
    if (_closed || _operation != null) throw StateError('此编辑会话已结束或正在等待提交确认。');
    final message = MessageBuilder();
    final upload = message.initRoot(host.pasteUploadFactory);
    upload.scope = scope;
    final event = upload.initEvent();
    event.id = insertion.id;
    event.field = insertion.field;
    event.before = insertion.before;
    event.startUtf16 = insertion.startUtf16;
    event.endUtf16 = insertion.endUtf16;
    event.after = insertion.after;
    final parts = event.initParts(insertion.parts.length);
    for (var i = 0; i < insertion.parts.length; i++) {
      final part = insertion.parts[i];
      parts[i].ticket = part.ticket;
      parts[i].literal = part.literal;
      parts[i].selection = part.selection;
    }
    await _draftCapture.record(
      insertion.id,
      () => owner._captureUpload(
        insertion.id,
        message.serialize(),
        host.Action.finishPaste,
      ),
    );
  }

  @override
  Future<Idea> save(Idea draft, EditorFields fields) {
    if (_closed) return Future.error(StateError('编辑器会话已关闭。'));
    if (_continuation != null) {
      return Future.error(StateError('The successor editor is opening'));
    }
    final fingerprint = jsonEncode([
      draft.toJson(),
      fields.title,
      fields.description,
      fields.hypothesis,
      fields.conclusion,
      fields.todos,
    ]);
    if (_fingerprint != null && _fingerprint != fingerprint) {
      return Future.error(StateError('上次提交尚未确认，请先重试原提交，不能更换其内容。'));
    }
    if (draft.id != targetId) return Future.error(StateError('编辑器目标不匹配。'));
    _fingerprint ??= fingerprint;
    _operation ??= commitOperation;
    _fields ??= fields;
    _draft ??= Idea(
      draft.title,
      draft.description,
      draft.category,
      draft.icon,
      draft.color,
      id: draft.id,
      favorite: draft.favorite,
      time: draft.time,
      stage: draft.stage,
      hypothesis: draft.hypothesis,
      conclusion: draft.conclusion,
      attachments: List.unmodifiable(draft.attachments),
      todos: List.unmodifiable(draft.todos),
      completed: Set.unmodifiable(draft.completed),
    );
    return _inFlight ??= _save().whenComplete(() => _inFlight = null);
  }

  Future<Idea> _save() async {
    final draft = _draft!;
    final fields = _fields!;
    if (_pendingBytes == null) {
      try {
        while (_attachments.length < draft.attachments.length) {
          _attachments.add(
            await owner._importAttachment(
              targetId,
              draft.attachments[_attachments.length],
            ),
          );
        }
        final request = MessageBuilder();
        final r = request.initRoot(wire.requestFactory);
        r.version = 1;
        r.digest = Uint8List.fromList(contract.workbenchDigest);
        r.action = create ? wire.Action.create : wire.Action.edit;
        owner._writeIdea(r.initProposed(), draft, _attachments);
        final payload = request.serialize();
        if (payload.length > 65536) {
          throw const FormatException('当前插件消息容量不足，请缩短正文或改为附件。');
        }
        final message = MessageBuilder();
        final save = message.initRoot(host.capturedSaveFactory);
        save.scope = scope;
        save.operation = _operation;
        save.target = targetId;
        save.revisionBigInt = revision;
        save.payload = payload;
        final snapshot = save.initSnapshot();
        snapshot.title = fields.title;
        snapshot.description = fields.description;
        snapshot.hypothesis = fields.hypothesis;
        snapshot.conclusion = fields.conclusion;
        snapshot.todos = fields.todos;
        final aliases = snapshot.initAliases(_attachments.length);
        for (var i = 0; i < _attachments.length; i++) {
          aliases[i].id = _attachments[i].pluginId;
          aliases[i].location = draft.attachments[i].source.location;
          aliases[i].name = draft.attachments[i].source.name;
        }
        _pendingBytes = message.serialize();
        if (_pendingBytes!.length > 4 * 1024 * 1024) {
          throw const FormatException('编辑器记录超过 4 MiB，请减少本次粘贴内容。');
        }
      } catch (error) {
        _operation = null;
        _fingerprint = null;
        _draft = null;
        _fields = null;
        _pendingBytes = null;
        _attachments.clear();
        throw EditorPreparationException(error);
      }
    }
    final reply = await owner._captureUpload(
      _operation!,
      _pendingBytes!,
      host.Action.finishCapturedSave,
    );
    // Decoding/export can fail after a successful commit. Keep the exact operation and
    // payload so another save asks for its historical receipt, never a new mutation.
    final current = await owner._currentAfterCommit(targetId, reply);
    if (current.id == targetId &&
        identical(current.contentOwner, owner) &&
        current.versioned == null &&
        !current.contentDeleted &&
        !current.historicalReceipt &&
        current.contentRevision == revision + BigInt.one &&
        current.contentRevision == reply.revisionBigInt) {
      _confirmed = current;
      _confirmedSnapshot = jsonEncode(current.toJson());
    } else {
      _confirmed = null;
      _confirmedSnapshot = null;
    }
    return current;
  }

  bool _matchesConfirmed(Idea confirmed) =>
      identical(confirmed, _confirmed) &&
      identical(confirmed.contentOwner, owner) &&
      confirmed.id == targetId &&
      confirmed.contentRevision == revision + BigInt.one &&
      confirmed.versioned == null &&
      !confirmed.contentDeleted &&
      !confirmed.historicalReceipt &&
      jsonEncode(confirmed.toJson()) == _confirmedSnapshot;

  @override
  Future<WorkbenchEditorSession> continueAfterCommit(Idea confirmed) {
    if (_closed || _continued || owner._closingProcess != null) {
      return Future.error(StateError('The editor is no longer current'));
    }
    if (_inFlight != null || !_matchesConfirmed(confirmed)) {
      return Future.error(
        StateError('The original edit is not confirmed at this revision'),
      );
    }
    return _continuation ??= _openSuccessor(confirmed).catchError((
      Object error,
    ) {
      _continuation = null;
      throw error;
    });
  }

  Future<WorkbenchEditorSession> _openSuccessor(Idea confirmed) async {
    final next = await owner._openLegacyEditor(
      targetId,
      create: false,
      expectedRevision: confirmed.contentRevision!,
    );
    if (_closed ||
        owner._closingProcess != null ||
        !_matchesConfirmed(confirmed) ||
        next.targetId != targetId) {
      try {
        await next.close();
      } catch (_) {
        // The old editor stays frozen; the new scope is no longer usable.
      }
      throw StateError('The successor editor is no longer current');
    }
    _continued = true;
    try {
      await close();
    } catch (_) {
      // The successor is valid; the old local session is already closed.
    }
    return next;
  }

  @override
  Future<void> close() {
    if (_closing != null) return _closing!;
    _closed = true;
    return _closing = owner
        ._call(
          host.Action.closeCaptureScope,
          configure: (r) => r.captureScope = scope,
        )
        .then((_) {});
  }
}
