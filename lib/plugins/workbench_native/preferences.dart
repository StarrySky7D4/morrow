part of '../workbench_native.dart';

mixin _WorkbenchPreferences on _WorkbenchTransport {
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
          total > RustWorkbench.maxPreferencesBytes ||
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
            !RustWorkbench._same(response.sha256, digest!) ||
            part == null ||
            part.isEmpty ||
            part.length > RustWorkbench._partBytes ||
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
      if (!RustWorkbench._same(sha256.convert(bytes).bytes, digest)) {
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
        if (bytes.isEmpty || bytes.length > RustWorkbench.maxPreferencesBytes) {
          throw const FormatException('配置超过 4 MiB，原设置保留');
        }
        if (_pendingPreferences case final pending?) {
          // Explicit retry reconciles the original fixed proposal before a newer
          // draft may be sent. Aborting staging never proves commit rollback.
          final stored =
              _preferencesEffect == PreferencesEffect.locallyCommitted
              ? await _acknowledgeCommittedPreferences(pending)
              : await _sendPreferences(pending);
          if (RustWorkbench._same(pending.$2, bytes)) return stored;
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
        final end = (offset + RustWorkbench._partBytes).clamp(0, bytes.length);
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
          committed.totalLength > RustWorkbench.maxPreferencesBytes ||
          committed.sha256?.length != 32) {
        throw const FormatException('Invalid preferences commit receipt');
      }
      _preferencesEffect = PreferencesEffect.locallyCommitted;
      _preferencesCommitDigest = Uint8List.fromList(committed.sha256!);
      final stored = await _readPreferences();
      if (stored == null ||
          committed.totalLength != stored.length ||
          !RustWorkbench._same(
            committed.sha256,
            sha256.convert(stored).bytes,
          )) {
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
}
