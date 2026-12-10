import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'workbench_channel.dart';

final class AndroidWorkbenchChannel implements WorkbenchChannel {
  AndroidWorkbenchChannel._();

  static const _native = MethodChannel('dev.morrow/android-workbench');
  final _output = StreamController<List<int>>();
  final _exit = Completer<int>();
  Future<void>? _closing;

  static Future<bool> exists({required bool qualify}) async =>
      await _native.invokeMethod<bool>('exists', {'qualify': qualify}) == true;

  static Future<AndroidWorkbenchChannel> open({
    required bool create,
    required bool qualify,
  }) async {
    await _native.invokeMethod<void>('start', {
      'create': create,
      'qualify': qualify,
    });
    return AndroidWorkbenchChannel._();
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

  @override
  Future<void> closeInput() => _closing ??= _close();

  Future<void> _close() async {
    try {
      await _native.invokeMethod<void>('close');
      _exit.complete(0);
    } catch (_) {
      _exit.complete(1);
      rethrow;
    } finally {
      unawaited(_output.close());
    }
  }
}
