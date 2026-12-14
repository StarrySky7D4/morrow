part of '../workbench_native.dart';

mixin _WorkbenchAgents on _WorkbenchTransport
    implements AgentWrapperControl, WorkbenchAgentSessionSupport {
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
    if (_qualification != null && _owner._qualificationControl == null) {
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
          : () => _owner._qualificationControl!._remainingBusiness(),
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
        unawaited(_owner.close().catchError((Object _) {}));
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
          unawaited(_owner.close().catchError((Object _) {}));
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
        unawaited(_owner.close().catchError((Object _) {}));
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
          unawaited(_owner.close().catchError((Object _) {}));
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
}
