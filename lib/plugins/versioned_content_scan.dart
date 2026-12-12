import 'dart:convert';

import 'versioned_content.dart';

/// Collects one frozen V2 query in delivery order. Only a terminal page makes
/// the result available. A malformed reply invalidates the entire collection.
final class VersionedQueryCollector {
  final _ids = <String>{};
  final _seenCursors = <String>{};
  String _cursor = '';
  bool _complete = false;
  bool _failed = false;
  int _encodedBytes = 2; // QueryResult.schema_version = 2.

  String get cursor => _cursor;
  int get limit => _cursor.isEmpty ? 128 : 4096;

  void addPage(Iterable<String?> page, String nextCursor) {
    if (_complete || _failed) throw StateError('Query collection is closed');
    _failed = true;
    var count = 0;
    for (final id in page) {
      if (++count > limit) {
        throw const FormatException('Query page exceeds limit');
      }
      if (id == null || id.isEmpty || id.length > 256) {
        throw const FormatException('Invalid query ID');
      }
      final bytes = utf8.encode(id).length;
      if (bytes > 256) throw const FormatException('Invalid query ID');
      // Each protobuf field 2 uses one tag byte and a varint UTF-8 length.
      _encodedBytes += 1 + (bytes < 128 ? 1 : 2) + bytes;
      if (_encodedBytes > 4 * 1024 * 1024 ||
          _ids.length >= 100000 ||
          !_ids.add(id)) {
        throw const FormatException('Repeated or oversized query result');
      }
    }
    if (nextCursor.isNotEmpty) {
      if (count == 0) {
        throw const FormatException('Empty nonterminal query page');
      }
      // Match the host's cursor_offset budget before retaining the token.
      if (nextCursor.length > 80 || utf8.encode(nextCursor).length > 80) {
        throw const FormatException('Invalid query cursor');
      }
      if (!_seenCursors.add(nextCursor)) {
        throw const FormatException('Repeated query cursor');
      }
    }
    _cursor = nextCursor;
    _complete = nextCursor.isEmpty;
    _failed = false;
  }

  List<String> finish() {
    if (!_complete) throw StateError('Incomplete query result');
    return List<String>.unmodifiable(_ids);
  }
}

/// Reads the entire typed content library without creating migration or edit intents.
///
/// [knownRevisions] is a synchronous snapshot of revisions observed by another
/// path in the same session. It is checked once more without an await before the
/// result is published, so a concurrent new or updated card is not omitted.
Future<List<VersionedContentRecord>> scanVersionedContent(
  VersionedContentControl content, {
  Map<String, BigInt> Function()? knownRevisions,
  int pageLimit = 128,
}) async {
  if (pageLimit < 1 || pageLimit > 4096) {
    throw const FormatException('Invalid versioned scan page limit');
  }
  final maxU64 = (BigInt.one << 64) - BigInt.one;
  final records = <String, VersionedContentRecord>{};
  final seenIds = <String>{};
  final seenCursors = <String>{''};
  var cursor = '';

  void validateRevision(BigInt revision) {
    if (revision <= BigInt.zero || revision > maxU64) {
      throw const FormatException('Invalid versioned content revision');
    }
  }

  Future<void> readInto(String id) async {
    final record = await content.read(id);
    if (record.id != id) {
      throw const FormatException('Versioned read returned a different ID');
    }
    if (record.formatVersion != 1 && record.formatVersion != 2) {
      throw const FormatException('Unsupported versioned content format');
    }
    validateRevision(record.revision);
    final previous = records[id];
    if (previous != null && record.revision < previous.revision) {
      throw StateError('Versioned content revision went backwards');
    }
    records[id] = record;
  }

  while (true) {
    final page = await content.page(cursor: cursor, limit: pageLimit);
    if (page.ids.length > pageLimit) {
      throw const FormatException('Versioned page exceeds requested limit');
    }
    for (final id in page.ids) {
      if (id.isEmpty || !seenIds.add(id)) {
        throw const FormatException('Duplicate or empty versioned page ID');
      }
      await readInto(id);
    }
    if (page.nextCursor.isEmpty) break;
    if (!seenCursors.add(page.nextCursor)) {
      throw StateError('Versioned page cursor cycle');
    }
    cursor = page.nextCursor;
  }

  Map<String, BigInt> knownNow() {
    final values = Map<String, BigInt>.of(knownRevisions!());
    for (final entry in values.entries) {
      if (entry.key.isEmpty) {
        throw const FormatException('Empty known versioned content ID');
      }
      validateRevision(entry.value);
    }
    return values;
  }

  if (knownRevisions != null) {
    for (var attempt = 0; attempt < 3; attempt++) {
      final known = knownNow();
      for (final entry in known.entries) {
        final scanned = records[entry.key];
        if (scanned != null && scanned.revision >= entry.value) continue;
        await readInto(entry.key);
      }
      // The provider is synchronous. Nothing can interleave between this
      // comparison and returning the immutable snapshot.
      final latest = knownNow();
      if (latest.entries.every((entry) {
        final scanned = records[entry.key];
        return scanned != null && scanned.revision >= entry.value;
      })) {
        return List<VersionedContentRecord>.unmodifiable(records.values);
      }
    }
    throw StateError('Versioned content changed during page scan');
  }
  return List<VersionedContentRecord>.unmodifiable(records.values);
}
