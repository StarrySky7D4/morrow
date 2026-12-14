part of '../workbench_native.dart';

mixin _WorkbenchDrafts on _WorkbenchTransport
    implements
        WorkbenchEditorDraftSupport,
        WorkbenchEditorDraftRuntime,
        WorkbenchEditorDraftRecovery,
        WorkbenchEditorDraftDocumentExport,
        WorkbenchEditorDraftResumeSupport,
        WorkbenchEditorDraftMaintenance,
        WorkbenchEditorDraftHandoffSupport,
        WorkbenchEditorDraftHandoffProposalSupport,
        WorkbenchEditorDraftImportSupport {
  @override
  late final EditorDraftControl editorDrafts = NativeEditorDraftControl(_owner);

  @override
  late final EditorDraftHandoffControl editorDraftHandoffs =
      NativeEditorDraftHandoffControl(_owner);

  @override
  late final EditorDraftHandoffProposalControl editorDraftHandoffProposals =
      NativeEditorDraftHandoffProposalControl(_owner);

  @override
  late final EditorDraftImportControl editorDraftImports =
      NativeEditorDraftImportControl(_owner);

  final _draftInputFiles = <String>{};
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
    if (!original.mayStartResume(_owner.knownContentRevision(key.$1))) {
      return null;
    }
    return (
      inspectOnly: false,
      run: () async {
        if (!identical(_draftResumes[key], attempt) ||
            attempt?._started == true) {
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
        !original.mayStartResume(_owner.knownContentRevision(key.$1))) {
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
      () => _NativeDraftResumeAttempt(_owner, record),
    );
    if (attempt.original.generation != record.generation ||
        !RustWorkbench._same(
          attempt.original.requestSha256,
          record.requestSha256,
        )) {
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
          !RustWorkbench._same(
            retained.original.requestSha256,
            record.requestSha256,
          )) {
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
      _inspectEditorDraft(_owner, original);
  @override
  Future<String> exportEditorDraft(
    EditorDraftReview review,
    String selectedDirectory,
  ) => _exportEditorDraft(_owner, review, selectedDirectory);

  @override
  bool get supportsDraftDocumentExport => channel is WorkbenchDraftDocuments;

  @override
  Future<bool> exportDraftDocument(
    EditorDraftReview review, {
    required bool Function() isCurrent,
  }) => _exportDraftDocument(_owner, review, isCurrent);

  @override
  Future<bool> exportDraftHistoryDocument(
    EditorDraftRecord record, {
    required bool Function() isCurrent,
  }) => _exportDraftHistoryDocument(_owner, record, isCurrent);

  @override
  EditorDraftCommitAttempt beginEditorDraftCommit(
    EditorDraftOwner owner,
    Idea template,
  ) {
    return owner.beginCommit(template, editorDraftCommitServices(owner));
  }

  EditorDraftCommitServices editorDraftCommitServices(EditorDraftOwner owner) {
    if (!_draftOwners.contains(owner) || !_owner.writable) {
      throw StateError('Original draft owner is unavailable');
    }
    return EditorDraftCommitServices(
      drafts: editorDrafts,
      proposals: editorDraftHandoffProposals,
      imports: editorDraftImports,
      readSource: _owner.versionedContent.read,
      retain: _draftOwners.add,
      presentSource: _owner.workspaceRecord,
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
          return _owner._openLegacyEditor(
            confirmed.id,
            create: false,
            expectedRevision: confirmed.contentRevision,
          );
        }
        final current = await _owner.versionedContent.read(confirmed.id);
        if (current.revision != confirmed.contentRevision ||
            current.deleted ||
            current.formatVersion != 2) {
          throw StateError('Successor baseline changed');
        }
        final presented = await _owner.workspaceRecord(current);
        final native = await _owner.openVersionedEditor(
          confirmed.id,
          expectedRevision: current.revision,
        );
        return VersionedWorkbenchEditorAdapter(
          native,
          presented.versioned!,
          _owner.workspaceRecord,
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
  }) => _createEditorDraftOwner(_owner, editor, initial, attachments, create);

  @override
  Future<IdeaAttachment> importEditorDraftFile(
    EditorDraftOwner owner, {
    required String path,
    required String name,
    required String kind,
  }) => _importEditorDraftFile(_owner, owner, path, name, kind);

  @override
  Future<IdeaAttachment> importEditorDraftSource(
    EditorDraftOwner owner, {
    required XFile source,
    required String kind,
  }) => _importEditorDraftSource(_owner, owner, source, kind);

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
}
