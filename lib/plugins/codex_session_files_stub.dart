class CodexSessionFiles {
  CodexSessionFiles(String? library);
  Future<void> purge(String id) =>
      throw UnsupportedError('Native card sessions required');
  Future<List<String>> list(String prefix) async => [];
  Future<Map<String, dynamic>?> read(String key) =>
      throw UnsupportedError('Native card sessions required');
  Future<void> write(String key, Map<String, dynamic> value) =>
      throw UnsupportedError('Native card sessions required');
}
