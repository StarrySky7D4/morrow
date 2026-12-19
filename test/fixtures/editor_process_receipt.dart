import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Read only the completed receipt from the requested earlier test process.
/// File I/O needs the real event loop when a widget test uses a fake clock.
Future<Map<String, dynamic>> readEditorPhase(
  WidgetTester tester,
  Directory directory,
  String phase,
) async {
  final file = File('${directory.path}/$phase.json');
  final text = await tester.runAsync<String?>(() async {
    if (!await file.exists()) return null;
    return file.readAsString();
  });
  if (text == null) {
    throw StateError('Missing editor receipt for $phase');
  }
  final receipt = jsonDecode(text);
  if (receipt is! Map<String, dynamic> ||
      receipt['phase'] != phase ||
      receipt['complete'] != true ||
      receipt['pid'] is! int ||
      (receipt['pid'] as int) <= 0 ||
      receipt['pid'] == pid) {
    throw FormatException('Invalid editor receipt for $phase');
  }
  return receipt;
}
