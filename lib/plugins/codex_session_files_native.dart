import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Each turn is independently replaceable; a long conversation never needs a
/// complete rewrite when the next text delta arrives.
class CodexSessionFiles {
  CodexSessionFiles(this.library);
  final String? library;
  late final Future<Directory> _root = _directory();
  Future<Directory> _directory() async {
    final base = library == null
        ? await getApplicationSupportDirectory()
        : Directory(library!);
    return Directory.fromUri(base.uri.resolve('codex-conversations-v1/'))
        .create(recursive: true);
  }

  Future<List<String>> list(String prefix) async {
    final root = await _root;
    return root
        .list(followLinks: false)
        .where((e) => e is File)
        .map((e) => e.uri.pathSegments.last)
        .where((name) => name.startsWith(prefix) && name.endsWith('.json'))
        .map((n) => n.substring(0, n.length - 5))
        .toList();
  }

  Future<File> _file(String key) async {
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(key)) {
      throw const FormatException('Invalid session key');
    }
    return File.fromUri((await _root).uri.resolve('$key.json'));
  }

  Future<void> purge(String id) async {
    if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(id)) {
      throw const FormatException('Invalid conversation id');
    }
    final prefix = 't-$id-';
    final root = await _root;
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      if (name == 's-$id.json' ||
          name == 's-$id.json.writing' ||
          name.startsWith(prefix) &&
              RegExp(r'^[0-9]+\.json(?:\.writing)?$')
                  .hasMatch(name.substring(prefix.length))) {
        await entry.delete();
      }
    }
    final marker = await _file('d-$id');
    if (await marker.exists()) await marker.delete();
  }

  Future<Map<String, dynamic>?> read(String key) async {
    final file = await _file(key);
    if (!await file.exists()) return null;
    return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
  }

  Future<void> write(String key, Map<String, dynamic> value) async {
    final file = await _file(key);
    final temp = File('${file.path}.writing');
    await temp.writeAsString(jsonEncode(value), flush: true);
    await temp.rename(file.path);
  }
}
