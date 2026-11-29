class CodexLogin {
  bool get sent => false;
  Future<void> cancel() async {}
  Future<String> run(
    String instructions,
    String input,
    void Function(String) preview, {
    String Function(Object? arguments)? read,
  }) => Future.error(StateError('codex_missing'));
}
