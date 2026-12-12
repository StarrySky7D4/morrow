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

typedef VersionedScanPage = ({
  VersionedContentPage page,
  List<VersionedContentRecord> prefix,
});

/// Opt-in workspace reader. Neither read publishes versions or tombstones.
/// `publish` receives a complete page only after IDs, cursor, prefix and
/// all missing rows have been checked. The normal single-read API stays live
/// for the final revision fence.
typedef VersionedScanPages = ({
  Future<VersionedScanPage> Function(String cursor, int limit) page,
  Future<VersionedContentRecord> Function(String id) read,
  void Function(List<VersionedContentRecord> rows) publish,
});

/// Both the old and new desktop hosts explicitly write the ID list and
/// physical cursor, including on the empty terminal page. A missing pointer
/// must never turn a truncated scan into a successful empty page.
VersionedContentPage decodeVersionedPageHeader({
  required Iterable<String?>? ids,
  required String? cursor,
  required int limit,
  required bool records,
  required BigInt revision,
  required int uiCode,
}) {
  if (records &&
      (ids == null ||
          cursor == null ||
          revision != BigInt.zero ||
          uiCode != 0)) {
    throw const FormatException('Invalid versioned scan page header');
  }
  final seen = <String>{};
  for (final id in ids ?? const <String?>[]) {
    if (id == null || id.isEmpty || !seen.add(id)) {
      throw const FormatException('Invalid versioned page ID');
    }
    if (seen.length > limit) {
      throw const FormatException('Versioned page exceeds limit');
    }
  }
  return VersionedContentPage(ids: seen.toList(), nextCursor: cursor ?? '');
}

List<int> _identityBytes(String id) {
  if (id.isEmpty || id.length > 256) {
    throw const FormatException('Invalid workspace scan identity');
  }
  final bytes = utf8.encode(id);
  if (bytes.length > 256 ||
      id.runes.any(
        (c) =>
            c < 32 ||
            (c >= 127 && c <= 159) ||
            c == 47 ||
            c == 92 ||
            c == 58 ||
            (c >= 0xd800 && c <= 0xdfff),
      )) {
    throw const FormatException('Invalid workspace scan identity');
  }
  return bytes;
}

int _compareBytes(List<int> a, List<int> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return a.length.compareTo(b.length);
}

void _checkPhysicalPage(VersionedContentPage page, String cursor) {
  if (page.ids.length > 128 ||
      (page.ids.isNotEmpty && page.nextCursor.isEmpty)) {
    throw const FormatException('Invalid workspace scan boundary');
  }
  if (page.nextCursor.isEmpty) return;
  // SQLite orders physical IDs by UTF-8 bytes, not Dart UTF-16 code units.
  // Non-idea rows may advance the cursor beyond the last visible ID.
  var previous = cursor.isEmpty ? const <int>[] : utf8.encode(cursor);
  for (final id in page.ids) {
    final current = _identityBytes(id);
    if (_compareBytes(previous, current) >= 0) {
      throw const FormatException('Invalid workspace ID order');
    }
    previous = current;
  }
  final comparison = _compareBytes(previous, _identityBytes(page.nextCursor));
  if (comparison > 0 || (comparison == 0 && page.ids.isEmpty)) {
    throw const FormatException('Invalid workspace scan cursor');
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
  VersionedScanPages? pages,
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

  void retain(String id, VersionedContentRecord record) {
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
    final batch = pages == null ? null : await pages.page(cursor, pageLimit);
    final page =
        batch?.page ?? await content.page(cursor: cursor, limit: pageLimit);
    final prefix = batch?.prefix ?? const <VersionedContentRecord>[];
    if (page.ids.length > pageLimit) {
      throw const FormatException('Versioned page exceeds requested limit');
    }
    if (prefix.length > page.ids.length || prefix.length > 128) {
      throw const FormatException('Versioned page prefix exceeds limit');
    }
    if (batch != null) _checkPhysicalPage(page, cursor);
    if (page.nextCursor.isNotEmpty && !seenCursors.add(page.nextCursor)) {
      throw StateError('Versioned page cursor cycle');
    }
    for (final id in page.ids) {
      if (id.isEmpty || !seenIds.add(id)) {
        throw const FormatException('Duplicate or empty versioned page ID');
      }
    }
    for (var i = 0; i < prefix.length; i++) {
      retain(page.ids[i], prefix[i]);
    }
    for (var i = prefix.length; i < page.ids.length; i++) {
      final id = page.ids[i];
      retain(id, await (pages == null ? content.read(id) : pages.read(id)));
    }
    pages?.publish([for (final id in page.ids) records[id]!]);
    // A page can contain only non-idea cards and still advance the cursor.
    if (page.nextCursor.isEmpty) break;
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
        retain(entry.key, await content.read(entry.key));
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
