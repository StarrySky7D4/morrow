import 'dart:async';

import 'codex_read_tool.dart';

class CodexLogin {
  bool get sent => false;
  Future<void> cancel() async {}
  Future<List<CodexModelOption>> models() =>
      Future.error(StateError('codex_missing'));
  Future<String> run(
    String instructions,
    String input,
    void Function(String) preview, {
    String model = '',
    FutureOr<CodexReadResult> Function(Object? arguments)? read,
  }) => Future.error(StateError('codex_missing'));
}
