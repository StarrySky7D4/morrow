part of '../plugin_library.dart';

// Controller.close intentionally hides transport errors. Preserve the underlying
// Future here so explicit library actions can report failure before changing policy.
class _ObservedTransport implements PluginUiTransport {
  _ObservedTransport(this.delegate);
  final PluginUiTransport delegate;
  Future<void>? _closing;
  bool _closeFailed = false;
  @override
  Future<PluginUiReply> open(String seed) => delegate.open(seed);
  @override
  Future<PluginUiReply> event(Uint8List bytes) => delegate.event(bytes);
  @override
  Future<void> close() =>
      _closing ??= Future<void>.sync(delegate.close)
          .catchError((Object error, StackTrace stack) {
            _closeFailed = true;
            Error.throwWithStackTrace(error, stack);
          });
  Future<void> closeOrRetry() => _closeFailed ? retryClose() : close();
  Future<void> retryClose() {
    _closing = null;
    _closeFailed = false;
    return close();
  }
}

extension _PluginTools on _PluginLibraryState {
  bool _standardUi(PluginLibraryEntry entry) =>
      !entry.channelSupported &&
      entry.handlers.any(
        (h) =>
            h.name == 'ui.form' &&
            h.inputType == 'text.utf8' &&
            h.outputType == 'morrow.ui.document.v1' &&
            h.maxInputBytes >= 32 &&
            h.maxOutputBytes == 65536,
      ) &&
      entry.handlers.any(
        (h) =>
            h.name == 'ui.edit' &&
            h.inputType == 'morrow.ui.event.v1' &&
            h.outputType == 'morrow.ui.document.v1' &&
            h.maxInputBytes >= 65536 &&
            h.maxOutputBytes == 65536,
      );
  List<PluginTransformHandler> _transforms(PluginLibraryEntry entry) =>
      (entry.channelSupported || entry.blobUploadSupported)
      ? []
      : entry.handlers.where((h) => !h.isUiHandler).toList();
  Future<void> _openForm(PluginLibraryEntry entry) => _guard((
    backend,
    epoch,
  ) async {
    await _drainReleases(backend);
    if (!_current(backend, epoch)) return;
    final revision = _revision!;
    await _closeForm(epoch);
    if (!_current(backend, epoch)) return;
    final transport = _ObservedTransport(
      backend.createExternalPluginUi(entry, revision),
    );
    final controller = PluginUiController(transport);
    _updateView(() {
      _transport = transport;
      _controller = controller;
      _formId = entry.id;
    });
    await controller.open('');
    if (_current(backend, epoch) && controller.failure != null) {
      final failure = controller.failure!;
      _updateView(() => _message = (l) => pluginUiFailureMessage(l, failure));
    }
  }, (l) => l.pluginsViewFailed);
  void _clearTool() {
    _toolId = null;
    _handler = null;
    _fileBytes = null;
    _fileName = null;
    _result = null;
  }

  void _selectTool(PluginLibraryEntry entry) {
    _updateView(() {
      _clearTool();
      _toolId = entry.id;
      _handler = _transforms(entry).first;
      _text.clear();
    });
  }

  Future<void> _pickInput() => _guard((backend, epoch) async {
    final handler = _handler;
    if (handler == null) return;
    final file = await openFile();
    if (file == null || !_current(backend, epoch)) return;
    final limit = handler.maxInputBytes.clamp(0, 65536).toInt();
    if (await file.length() > limit) {
      if (_current(backend, epoch)) {
        _updateView(() => _message = (l) => l.pluginsFileLimit(limit));
      }
      return;
    }
    final builder = BytesBuilder();
    await for (final chunk in file.openRead(0, limit + 1)) {
      if (builder.length + chunk.length > limit) {
        throw const FormatException('文件超出限制');
      }
      builder.add(chunk);
    }
    if (_current(backend, epoch)) {
      _updateView(() {
        _fileBytes = builder.takeBytes();
        _fileName = file.name;
        _result = null;
      });
    }
  }, (l) => l.pluginsInputFailed);
  Future<void> _transform(PluginLibraryEntry entry) =>
      _guard((backend, epoch) async {
        final handler = _handler;
        final revision = _revision;
        if (handler == null || revision == null) return;
        final input = _fileBytes ?? Uint8List.fromList(utf8.encode(_text.text));
        if (input.length > handler.maxInputBytes || input.length > 65536) {
          _updateView(() => _message = (l) => l.pluginsInputTooLong);
          return;
        }
        _updateView(() => _result = null);
        final bytes = await backend.transformExternal(
          entry,
          revision,
          handler,
          Uint8List.fromList(input),
        );
        if (!_current(backend, epoch)) return;
        if (bytes.length > handler.maxOutputBytes || bytes.length > 65536) {
          throw const FormatException('输出超出限制');
        }
        // Only the host's framing is localized; plugin output bytes/text stay original.
        String Function(AppLocalizations) preview;
        try {
          final text = utf8.decode(bytes);
          if (text.runes.any(
            (value) => value < 32 && value != 9 && value != 10 && value != 13,
          )) {
            throw const FormatException('non-text result');
          }
          final shown = String.fromCharCodes(text.runes.take(4096));
          preview = (l) => text.isEmpty
              ? l.pluginsEmptyResult
              : text.runes.length > 4096
              ? '$shown\n${l.pluginsPreviewTruncated}'
              : shown;
        } on FormatException {
          final hex = bytes
              .take(64)
              .map((b) => b.toRadixString(16).padLeft(2, '0'))
              .join(' ');
          preview = (l) =>
              l.pluginsBinaryPreview('$hex${bytes.length > 64 ? ' …' : ''}');
        }
        _updateView(
          () => _result = (l) => l.pluginsResultBytes(bytes.length, preview(l)),
        );
      }, (l) => l.pluginsTransformUnknown);
}
