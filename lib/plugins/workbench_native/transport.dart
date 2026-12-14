part of '../workbench_native.dart';

/// All workbench capabilities share one channel, reply slot and request order.
abstract class _WorkbenchTransport {
  _WorkbenchTransport(
    this.channel,
    this._cache,
    this._nativeProcess,
    this._qualification,
  );

  RustWorkbench get _owner;

  final WorkbenchChannel channel;
  final Directory? _cache;
  final Process? _nativeProcess;
  final _QualificationSelection? _qualification;

  Process get process =>
      _nativeProcess ??
      (throw StateError('This workbench has no native process'));
  Directory get cache =>
      _cache ??
      (throw UnsupportedError('Device preview adapter is not connected'));

  final _buffer = WorkbenchFrameBuffer();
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

  void _fail(Object error) {
    _failure ??= error;
    _owner._agentSessions?.dispose();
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
      int consumed;
      try {
        consumed = _buffer.append(bytes, 0, cap, '内容服务消息过大');
      } on FormatException catch (error) {
        _fail(error);
        return;
      }
      if (consumed != bytes.length ||
          (_response == null && _buffer.isNotEmpty)) {
        _fail(const FormatException('内容服务响应顺序错误'));
        return;
      }
      final reply = _buffer.take();
      if (reply == null) return;
      final pending = _response!;
      _response = null;
      pending.complete(reply.bytes);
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
        unawaited(_owner.close().catchError((Object _) {}));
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
            _owner
                ._throughService(
                  action,
                  service,
                  configure: configure,
                  requestTimeout: requestTimeout,
                  decode: decode,
                  clearReply: clearReply,
                  updatePresentation: updatePresentation,
                )
                .then<void>(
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
              if (selected != null && selected.isNotEmpty) {
                draftToken = selected;
              }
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
                        exporting:
                            action == host.Action.exportEditorDraftImport,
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
        final reply = RustWorkbench.readMessage(
          bytes,
          maxBytes: ServiceRunCodec.responseMaxBytes(action),
        ).getRoot(host.responseFactory);
        if (reply.version != 1 ||
            !RustWorkbench._same(reply.digest, contract.hostDigest)) {
          throw const FormatException('内容服务版本不匹配');
        }
        final maskServiceObservation =
            _isScheduler(action) && _serviceRoute != null;
        _owner._checkBusinessReply(
          action,
          reply,
          updatePresentation: updatePresentation && !maskServiceObservation,
        );
        final decoded = decode(reply);
        _owner._observeScheduler(action, reply, expectedTask: schedulerKey);
        if (maskServiceObservation &&
            _serviceRoute == null &&
            updatePresentation) {
          _owner._checkBusinessReply(action, reply, updatePresentation: true);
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
          unawaited(_owner.close().catchError((Object _) {}));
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
}
