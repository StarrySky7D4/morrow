part of 'workbench_native.dart';

/// Private native adapter. Commit envelopes describe the original operation;
/// every successful mutation reads the card again before exposing current state.
/// The original operation committed, but its current card could not be read.
/// Retain this receipt to retry only the exact same operation.
final class VersionedCommittedRefreshFailure
    extends WorkbenchCommittedRefreshFailure {
  const VersionedCommittedRefreshFailure(this.receipt, Object cause)
    : super(cause);
  final VersionedCommitReceipt receipt;
}

final class NativeVersionedContent implements VersionedContentControl {
  NativeVersionedContent(this._owner);
  final RustWorkbench _owner;

  int _decodedPageRecords = 0;
  @visibleForTesting
  int get debugDecodedPageRecords => _decodedPageRecords;

  Future<VersionedContentRecord> _readCurrent(
    String id, {
    BigInt? minimum,
    bool publish = true,
  }) async {
    if (id.isEmpty) throw const FormatException('Missing content ID');
    for (var attempt = 0; attempt < 3; attempt++) {
      final current = await _owner._callDecoded<VersionedContentRecord>(
        host.Action.readVersioned,
        configure: (request) => request.id = id,
        decode: (reply) => VersionedContentCodec.decodeRecord(
          reply.payload ?? Uint8List(0),
          id: id,
          outerRevision: reply.revisionBigInt,
        ),
      );
      final known = _owner._revisions[id];
      if (current.revision < (minimum ?? BigInt.zero) ||
          (known != null && current.revision < known)) {
        continue;
      }
      // No await between the last revision comparison and publication.
      if (publish) _remember(current);
      return current;
    }
    throw StateError('Current versioned content changed during read');
  }

  @override
  Future<VersionedContentRecord> read(String id) => _readCurrent(id);

  void _remember(VersionedContentRecord current) {
    // Another read or edit may have completed while a page suffix was in
    // flight. Never attach an older tombstone to the newer revision.
    final known = _owner._revisions[current.id];
    if (known != null && current.revision < known) return;
    _owner._rememberRevision(current.id, current.revision);
    _owner._knownDeleted[current.id] = current.deleted;
  }

  @override
  Future<VersionedContentPage> page({
    String cursor = '',
    int limit = 128,
  }) async => (await _page(cursor, limit, records: false)).page;

  Future<VersionedScanPage> _page(
    String cursor,
    int limit, {
    required bool records,
  }) async {
    if (limit < 1 || limit > 4096) {
      throw const FormatException('Invalid versioned page limit');
    }
    return _owner._callDecoded<VersionedScanPage>(
      host.Action.pageVersioned,
      configure: (request) {
        request.cursor = cursor;
        request.limit = limit;
        if (records) request.kind = 'morrow.content.page.records.v1';
      },
      decode: (reply) {
        final page = decodeVersionedPageHeader(
          ids: reply.ids,
          cursor: reply.cursor,
          limit: limit,
          records: records,
          revision: reply.revisionBigInt,
          uiCode: reply.uiCode,
        );
        final prefix = records
            ? VersionedContentCodec.decodePagePrefix(
                reply.payload,
                ids: page.ids,
              )
            : const <VersionedContentRecord>[];
        assert(() {
          if (prefix.isNotEmpty) _decodedPageRecords += prefix.length;
          return true;
        }());
        return (page: page, prefix: prefix);
      },
    );
  }

  Future<List<VersionedContentRecord>> _scanWorkspace() => scanVersionedContent(
    this,
    knownRevisions: () => _owner._revisions,
    pages: (
      page: (cursor, limit) => _page(cursor, limit, records: true),
      read: (id) => _readCurrent(id, publish: false),
      publish: (rows) {
        for (final row in rows) {
          _remember(row);
        }
      },
    ),
  );

  @override
  Future<TasksMigrationPlan> planMigration(String id) {
    if (id.isEmpty) throw const FormatException('Missing content ID');
    return _owner._callDecoded<TasksMigrationPlan>(
      host.Action.planTasksMigration,
      configure: (request) => request.id = id,
      decode: (reply) => VersionedContentCodec.decodePlan(
        reply.payload ?? Uint8List(0),
        id: id,
        outerRevision: reply.revisionBigInt,
      ),
    );
  }

  Future<VersionedMutationResult> _commit(
    host.Action action,
    String operation,
    String id,
    BigInt sourceRevision, {
    Uint8List? payload,
  }) async {
    if (operation.isEmpty || id.isEmpty || sourceRevision == BigInt.zero) {
      throw const FormatException('Missing versioned mutation identity');
    }
    late final VersionedCommitReceipt receipt;
    try {
      receipt = await _owner._callDecoded<VersionedCommitReceipt>(
        action,
        configure: (request) {
          request.id = id;
          request.operation = operation;
          request.revisionBigInt = sourceRevision;
          if (payload != null) request.payload = payload;
        },
        decode: (reply) => VersionedContentCodec.decodeCommit(
          reply.payload ?? Uint8List(0),
          id: id,
          operation: operation,
          sourceRevision: sourceRevision,
          outerRevision: reply.revisionBigInt,
        ),
      );
    } on _HostResponseError catch (error) {
      // The host emits this marker only after its fresh lookup confirms
      // Absent for the card and operation in this serialized request.
      if ((action == host.Action.editTasks || action == host.Action.editCard) &&
          error.code == 1001 &&
          error.emptyPayload &&
          error.revision == BigInt.zero) {
        throw VersionedMutationNoCommit(
          id: id,
          operation: operation,
          sourceRevision: sourceRevision,
        );
      }
      rethrow;
    }
    // Fence later reads at the confirmed revision before awaiting refresh.
    _owner._rememberRevision(id, receipt.revision);
    try {
      final current = await _readCurrent(id, minimum: receipt.revision);
      return VersionedMutationResult(receipt: receipt, current: current);
    } catch (error) {
      throw VersionedCommittedRefreshFailure(receipt, error);
    }
  }

  @override
  Future<VersionedMutationResult> migrate(TasksMigrationPlan plan) => _commit(
    host.Action.migrateTasks,
    plan.operation,
    plan.id,
    plan.sourceRevision,
  );

  @override
  Future<VersionedMutationResult> editTasks(
    String operation,
    String id,
    BigInt revision,
    TaskEditCommand command,
  ) => _commit(
    host.Action.editTasks,
    operation,
    id,
    revision,
    payload: VersionedContentCodec.encodeTaskEdit(command),
  );

  @override
  Future<VersionedMutationResult> editCard(
    String operation,
    String id,
    BigInt revision,
    CardEditCommand command,
  ) => _commit(
    host.Action.editCard,
    operation,
    id,
    revision,
    payload: VersionedContentCodec.encodeCardEdit(command),
  );

  @override
  Future<List<String>> query(
    String section,
    String filter,
    String text,
    String sort, {
    required String operation,
  }) async {
    if (operation.isEmpty) {
      throw const FormatException('Missing query operation');
    }
    final payload = VersionedContentCodec.encodeQuery(
      section,
      filter,
      text,
      sort,
    );
    final result = VersionedQueryCollector();
    do {
      await _owner._callDecoded<void>(
        host.Action.queryVersioned,
        configure: (request) {
          request.operation = operation;
          request.payload = payload;
          request.cursor = result.cursor;
          request.limit = result.limit;
        },
        decode: (reply) =>
            result.addPage(reply.ids ?? const <String?>[], reply.cursor ?? ''),
      );
    } while (result.cursor.isNotEmpty);
    return result.finish();
  }
}
