part of '../workbench_native.dart';

mixin _WorkbenchEditor on _WorkbenchTransport
    implements
        WorkbenchVersionedEditorSupport,
        WorkbenchEditorRecovery,
        WorkbenchEditorCommitInspection,
        WorkbenchEditorSupport {
  @override
  Future<VersionedEditorSession> openVersionedEditor(
    String id, {
    BigInt? expectedRevision,
  }) =>
      openNativeVersionedEditor(_owner, id, expectedRevision: expectedRevision);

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
      _owner._inspectEditorRecoveries(id: id);
  @override
  Future<VersionedMutationResult> resumeEditorRecovery(
    EditorRecovery observed,
  ) => _owner._resumeEditorRecovery(observed);
  @override
  Future<void> acknowledgeEditorRecovery(EditorRecovery observed) =>
      _owner._acknowledgeEditorRecovery(observed);
  @override
  Future<void> abandonEditorRecovery(EditorRecovery observed) =>
      _owner._abandonEditorRecovery(observed);

  @override
  Future<List<Idea>> refreshEditorContent() => _owner.loadWorkspaceContent();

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
        (create ? BigInt.zero : _owner._revisions[target] ?? BigInt.zero);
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
        final current = await _owner._readCurrent(target);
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
    return _NativeEditorSession(_owner, target, revision, scope, create);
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
        final end = (offset + RustWorkbench._partBytes).clamp(0, bytes.length);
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
    return _continuation ??= _openSuccessor(confirmed)
        .catchError((Object error) {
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
