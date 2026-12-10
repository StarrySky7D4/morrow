import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:morrow_core_client/morrow_core_client.dart';
import 'package:morrow_core_client/native_bridge.dart';

import 'main.dart' as application;

Future<void> main(List<String> arguments) async {
  if (!Platform.isAndroid) {
    throw UnsupportedError('The bundled Rust core preview requires Android.');
  }

  final bridge = NativeCoreBridge('libmorrow_core.so');
  final request = RenameCommand(
    operationId: 'android-core-probe',
    cardId: 'android-core-probe-card',
    expectedRevision: BigInt.parse('9007199254740993'),
    title: 'Android 核心加载检查',
  );
  final response = RenameCommand.decode(bridge.roundTrip(request.encode()));
  if (response.operationId != request.operationId ||
      response.cardId != request.cardId ||
      response.expectedRevision != request.expectedRevision ||
      response.title != request.title ||
      bridge.liveBuffers != 0) {
    throw StateError('The bundled Android Rust core ABI check failed.');
  }
  debugPrint('Morrow Android bundled Rust core ABI verified.');

  await application.main(arguments);
}
