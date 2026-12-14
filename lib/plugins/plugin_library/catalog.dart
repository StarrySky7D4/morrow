part of '../plugin_library.dart';

// One bounded catalog snapshot per backend, not an authorization cache.
class _CatalogSnapshot {
  _CatalogSnapshot(this.revision, this.firstPage, this.entries);
  final BigInt revision;
  final String firstPage;
  final List<PluginLibraryEntry> entries;
}

var _catalogs = Expando<_CatalogSnapshot>('plugin directory snapshots');

void clearPluginCatalogSnapshots() {
  _catalogs = Expando<_CatalogSnapshot>('plugin directory snapshots');
}

final _releases = Expando<Set<_ObservedTransport>>('pending plugin releases');

String _pageFingerprint(PluginLibraryPage page) => jsonEncode([
  page.cursor,
  for (final e in page.entries)
    [
      e.id,
      e.name,
      e.version,
      e.digest,
      e.enabled,
      e.builtin,
      e.available,
      e.declared,
      e.approved,
      e.dependencies,
      e.issue,
      e.declaredIo,
      e.approvedIo,
      e.ioHandlers,
      e.mutationSupported,
      e.contentTaskSupported,
      e.directorySupported,
      e.fsWatchSupported,
      e.fsWatchApproved,
      e.fsWatchHandlers,
      e.fsWatchLimits?.frames,
      e.fsWatchLimits?.wireBytes.toString(),
      e.fsWatchLimits?.windowMs,
      e.blobUploadSupported,
      e.blobUploadApproved,
      e.blobUploadHandlers,
      [
        for (final p in e.blobPlanners) [p.handler, p.uploadHandler],
      ],
      e.blobUploadMaxBytes?.toString(),
      e.channelSupported,
      e.channelHandlers,
      e.channelKinds.map((k) => k.name).toList(),
      e.channelBudget?.maxChannels,
      e.channelBudget?.maxFrameBytes,
      e.channelBudget?.maxBytes.toString(),
      e.channelBudget?.maxMessages.toString(),
      e.channelBudget?.maxRequests.toString(),
      e.channelBudget?.maxDurationMs.toString(),
      e.mutationBudget?.maxJobBytes.toString(),
      e.mutationBudget?.maxBytes.toString(),
      for (final h in e.handlers)
        [h.name, h.inputType, h.outputType, h.maxInputBytes, h.maxOutputBytes],
    ],
]);

extension _LibraryCatalog on _PluginLibraryState {
  Future<void> _loadPages(
    ExternalPluginControl backend,
    int epoch, {
    bool reuseCatalog = false,
  }) async {
    var cursor = '';
    var firstPage = '';
    BigInt? revision;
    final entries = <PluginLibraryEntry>[];
    final cursors = <String>{};
    final ids = <String>{};
    do {
      if (!cursors.add(cursor) || cursors.length > 4096) {
        throw const FormatException('插件分页未能结束');
      }
      final page = await backend.pluginPage(cursor: cursor, revision: revision);
      if (!_current(backend, epoch)) return;
      if (cursor.isEmpty) {
        firstPage = _pageFingerprint(page);
        final cached = reuseCatalog ? _catalogs[backend] : null;
        if (cached != null &&
            cached.revision == page.revision &&
            cached.firstPage == firstPage) {
          // Recheck the live catalog revision before exposing this snapshot.
          // All actions still pass revision/digest to the host for authorization.
          entries.addAll(cached.entries);
          revision = page.revision;
          break;
        }
      }
      revision ??= page.revision;
      if (page.revision != revision) throw const FormatException('插件列表已变化');
      for (final entry in page.entries) {
        if (!ids.add(entry.id)) throw const FormatException('插件列表包含重复条目');
        entries.add(entry);
      }
      cursor = page.cursor;
    } while (cursor.isNotEmpty);
    if (!_current(backend, epoch)) return;
    // Do not retain an unbounded directory or large strings between visits.
    final bytes = entries.fold<int>(
      0,
      (total, e) =>
          total +
          utf8
              .encode(
                _pageFingerprint(
                  PluginLibraryPage(
                    revision: revision!,
                    entries: [e],
                    cursor: '',
                  ),
                ),
              )
              .length,
    );
    _catalogs[backend] = entries.length <= 256 && bytes <= 2 * 1024 * 1024
        ? _CatalogSnapshot(revision, firstPage, List.unmodifiable(entries))
        : null;
    _updateView(() {
      _entries = entries;
      _revision = revision;
      _confirmed = true;
      _clearTool();
      _approvals.clear();
      _ioApprovals.clear();
      for (final entry in entries) {
        _approvals[entry.id] = entry.approved.toSet();
        _ioApprovals[entry.id] = entry.approvedIo.toSet();
      }
      _preview = null;
      _candidatePath = null;
      _candidateTheme = null;
    });
  }
}
