import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:morrow_core_client/morrow_core_client.dart';
import 'package:morrow_core_client/native_bridge.dart';

import 'android_workbench_preview.dart';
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

  if (const bool.fromEnvironment('MORROW_ANDROID_WORKBENCH')) {
    runApp(
      const AndroidWorkbenchPreview(
        qualify: bool.fromEnvironment('MORROW_ANDROID_AUDIT_QUALIFICATION'),
      ),
    );
    return;
  }

  if (const bool.fromEnvironment('MORROW_ANDROID_AUDIT_QUALIFICATION')) {
    WidgetsFlutterBinding.ensureInitialized();
    final status = await const MethodChannel('dev.morrow/android-audit')
        .invokeMethod<int>('qualify', {'create': true});
    switch (status) {
      case 2:
        debugPrint('Morrow Android audit qualification committed and sealed.');
      case 3:
        debugPrint('Morrow Android audit qualification reopened and verified.');
      default:
        throw StateError('Unexpected Android audit qualification result.');
    }
  }

  await application.main(arguments);
}
