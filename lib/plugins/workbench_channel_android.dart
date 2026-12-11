import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../attachments/attachment.dart';
import '../media/texture_source.dart';
import 'workbench_channel.dart';
import 'workbench_device_files.dart';

final class AndroidWorkbenchChannel
    implements WorkbenchChannel, WorkbenchDeviceFiles, WorkbenchDraftDocuments {
  AndroidWorkbenchChannel._(this.draftCache, this.codexLibrary);

  static const _native = MethodChannel('dev.morrow/android-workbench');
  static const _files = MethodChannel('dev.morrow/files');
  final Directory draftCache;
  final String? codexLibrary;
  final _output = StreamController<List<int>>();
  final _exit = Completer<int>();
  final _selectedFiles = <String>{};
  final _previews = <String>{};
  Future<Directory>? _selection;
  int _fileSequence = 0;
  Future<void>? _closing;

  static Future<bool> exists({required bool qualify}) async =>
      await _native.invokeMethod<bool>('exists', {'qualify': qualify}) == true;

  static Future<AndroidWorkbenchChannel> open({
    required bool create,
    required bool qualify,
  }) async {
    final opened = await _native.invokeMapMethod<String, String?>('start', {
      'create': create,
      'qualify': qualify,
    });
    final cache = opened?['draftCache'], library = opened?['codexLibrary'];
    if (cache == null ||
        !Directory(cache).isAbsolute ||
        (library != null && !Directory(library).isAbsolute)) {
      await _native.invokeMethod<void>('close');
      throw const FormatException('Invalid Android draft cache');
    }
    return AndroidWorkbenchChannel._(Directory(cache), library);
  }

  @override
  Stream<List<int>> get output => _output.stream;

  @override
  Stream<List<int>> get diagnostics => const Stream.empty();

  @override
  Future<int> get exitCode => _exit.future;

  @override
  Future<void> send(Uint8List frame) async {
    if (_closing != null) throw StateError('Android workbench is closed');
    final reply = await _native.invokeMethod<Uint8List>('exchange', frame);
    if (_closing != null) return;
    if (reply == null || reply.isEmpty || reply.length > 256 * 1024) {
      throw const FormatException('Invalid Android workbench reply size');
    }
    final framed = Uint8List(4 + reply.length);
    ByteData.sublistView(framed).setUint32(0, reply.length, Endian.little);
    framed.setRange(4, framed.length, reply);
    _output.add(framed);
  }

  Future<Directory> _openSelection() async {
    final support = await getApplicationSupportDirectory();
    final root = Directory('${support.path}/textures/workbench-selected');
    await root.create(recursive: true);
    return root.createTemp('selection-');
  }

  Future<Directory> _selectionDirectory() async {
    final pending = _selection ??= _openSelection();
    try {
      return await pending;
    } catch (_) {
      if (identical(_selection, pending)) _selection = null;
      rethrow;
    }
  }

  Future<IdeaAttachment> prepareAttachment(XFile file) async {
    return IdeaAttachment.import(
      file,
      store: (selected, kind) => _copySelection(
        selected,
        selected.name.split(RegExp(r'[/\\]')).last,
        kind,
      ),
    );
  }

  Future<TextureSource> _copySelection(
    XFile selected,
    String name,
    TextureKind kind,
  ) async {
    if (_closing != null) throw StateError('Android workbench is closed');
    if (name.trim().isEmpty) {
      throw const FormatException('附件文件名不可用，请重新选择。');
    }
    final directory = await _selectionDirectory();
    final extension = name.split('.').last.toLowerCase();
    final suffix = RegExp(r'^[a-z0-9]{1,16}$').hasMatch(extension)
        ? extension
        : 'bin';
    final path = '${directory.path}/${_fileSequence++}.$suffix';
    try {
      await selected.saveTo(path);
      if (_closing != null) throw StateError('Android workbench is closed');
      _selectedFiles.add(path);
      return TextureSource(location: path, name: name, kind: kind, local: true);
    } catch (_) {
      await _remove(path);
      rethrow;
    }
  }

  Future<IdeaAttachment> copyLegacyAttachment(
    String path,
    IdeaAttachment original,
  ) async => IdeaAttachment(
    source: await _copySelection(
      XFile(path),
      original.source.name,
      original.source.kind,
    ),
    size: original.size,
  );

  Future<void> releaseSelectedAttachment(IdeaAttachment selected) async {
    if (_selectedFiles.remove(selected.source.location)) {
      await _remove(selected.source.location);
    }
  }

  Future<String> inspectLegacyCard(String card, String operation) async {
    if (_closing != null) throw StateError('Android workbench is closed');
    final status = await _native.invokeMethod<String>('inspectLegacyCard', {
      'card': card,
      'operation': operation,
    });
    if (status == 'missing' || status == 'imported' || status == 'conflict') {
      return status!;
    }
    throw const FormatException('Invalid Android legacy import status');
  }

  @override
  Future<bool> saveDraftDocument(String path, {required bool bundle}) async {
    if (_closing != null) throw StateError('Android workbench is closed');
    final saved = await _files.invokeMethod<bool>('exportDraft', {
      'path': path,
      'bundle': bundle,
    });
    return saved == true;
  }

  @override
  Future<IdeaAttachment> importDeviceFile(
    String card,
    IdeaAttachment selected,
  ) async {
    if (!_selectedFiles.contains(selected.source.location)) {
      throw const FormatException(
        'Attachment is not selected in this workbench',
      );
    }
    final asset = await _native.invokeMethod<String>('stageAttachment', {
      'card': card,
      'path': selected.source.location,
      'name': selected.source.name,
      'kind': selected.source.kind.name,
      'bytes': selected.size,
    });
    if (asset == null || asset.isEmpty) {
      throw const FormatException('Missing Android attachment receipt');
    }
    return IdeaAttachment(
      source: selected.source,
      size: selected.size,
      pluginId: asset,
    );
  }

  @override
  Future<DeviceFilePreview> exportDeviceFile(
    String card,
    String asset,
    String name,
    TextureKind kind,
  ) async {
    final receipt = await _native.invokeMapMethod<String, Object>(
      'exportAttachment',
      {'card': card, 'asset': asset, 'name': name},
    );
    final path = receipt?['path'];
    final bytes = receipt?['bytes'];
    final digest = receipt?['sha256'];
    if (path is! String ||
        path.isEmpty ||
        bytes is! int ||
        bytes < 0 ||
        bytes > IdeaAttachment.maxSize ||
        digest is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
      throw const FormatException('Invalid Android attachment export receipt');
    }
    _previews.add(path);
    return DeviceFilePreview(
      TextureSource(location: path, name: name, kind: kind, local: true),
      BigInt.from(bytes),
      digest,
    );
  }

  @override
  bool hasDevicePreview(TextureSource source) =>
      _previews.contains(source.location) && File(source.location).existsSync();

  @override
  void releaseDevicePreview(TextureSource source) {
    if (_previews.remove(source.location)) unawaited(_remove(source.location));
  }

  @override
  void releaseDevicePreviews() {
    for (final path in _previews) {
      unawaited(_remove(path));
    }
    _previews.clear();
  }

  static Future<void> _remove(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // A released preview may already have disappeared from Android's cache.
    }
  }

  @override
  Future<void> closeInput() => _closing ??= _close();

  Future<void> _close() async {
    try {
      await _native.invokeMethod<void>('close');
      for (final path in _selectedFiles) {
        await _remove(path);
      }
      _selectedFiles.clear();
      try {
        await (await _selection)?.delete();
      } on FileSystemException {
        // The selection directory may already be gone.
      }
      _exit.complete(0);
    } catch (_) {
      _exit.complete(1);
      rethrow;
    } finally {
      unawaited(_output.close());
    }
  }
}
