part of '../workbench_native.dart';

mixin _WorkbenchContent on _WorkbenchTransport
    implements
        WorkbenchBackend,
        WorkbenchVersionedContent,
        WorkbenchMixedContent,
        WorkbenchContentRevisionSource,
        WorkbenchMutationFailureNeedsRefresh {
  @override
  late final VersionedContentControl versionedContent = NativeVersionedContent(
    _owner,
  );

  final _revisions = <String, BigInt>{};
  final _knownDeleted = <String, bool>{};
  final _assets = <String, IdeaAttachment>{};
  final _workspaceAssetCache = <String, _WorkspaceCachedAsset>{};
  final _sessionPreviewFiles = <String>{};
  final _importAliases = <String, Set<String>>{};

  wire.ResponseReader _payload(Uint8List? bytes) {
    if (bytes == null) throw const FormatException('缺少内容响应');
    final r = RustWorkbench.readMessage(bytes).getRoot(wire.responseFactory);
    if (r.version != 1 ||
        !RustWorkbench._same(r.digest, contract.workbenchDigest)) {
      throw const FormatException('工作台插件版本不匹配');
    }
    return r;
  }

  @override
  Iterable<String> knownContentIds() => _revisions.keys.toList(growable: false);

  @override
  BigInt? knownContentRevision(String id) => _revisions[id];

  @override
  bool? knownContentDeleted(String id) => _knownDeleted[id];

  void _rememberRevision(String id, BigInt revision) {
    final previous = _revisions[id];
    if (previous == null || previous <= revision) {
      _revisions[id] = revision;
    }
  }

  Future<({Idea idea, BigInt revision})> _readCurrent(
    String id, {
    BigInt? minimum,
    BigInt? receiptRevision,
  }) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      final current = await _call(
        host.Action.read,
        configure: (r) => r.id = id,
      );
      final revision = current.revisionBigInt;
      final known = _revisions[id];
      if (revision < (minimum ?? BigInt.zero) ||
          (known != null && revision < known)) {
        continue;
      }
      final idea = await _idea(
        current,
        trackRevision: false,
        historicalReceipt:
            receiptRevision != null && revision != receiptRevision,
      );
      final latestKnown = _revisions[id];
      if (latestKnown != null && revision < latestKnown) continue;
      _rememberRevision(id, revision);
      _knownDeleted[id] = idea.contentDeleted;
      return (idea: idea, revision: revision);
    }
    throw StateError('Current content changed during read');
  }

  Future<Idea> _currentAfterCommit(
    String id,
    host.ResponseReader receipt,
  ) async {
    // A receipt can describe an earlier operation. Read the actual card before
    // allowing any result (especially a delete) to replace visible content.
    try {
      return (await _readCurrent(
        id,
        minimum: receipt.revisionBigInt,
        receiptRevision: receipt.revisionBigInt,
      )).idea;
    } catch (error) {
      throw WorkbenchCommittedRefreshFailure(error);
    }
  }

  Future<Idea> _idea(
    host.ResponseReader reply, {
    bool trackRevision = true,
    bool historicalReceipt = false,
  }) async {
    final r = _payload(reply.payload).idea!;
    final id = r.id!;
    final attachments = <IdeaAttachment>[];
    for (final a in r.assets ?? <wire.AssetReader>[]) {
      final key = '$id/${a.id}';
      var item = _assets[key];
      if (_deviceFiles case final files?) {
        if (item == null || !files.hasDevicePreview(item.source)) {
          final exported = await _deviceFileJob(
            (files) => files.exportDeviceFile(
              id,
              a.id!,
              a.name!,
              TextureKind.values.byName(a.kind!),
            ),
          );
          if (exported.bytes != a.bytesBigInt) {
            files.releaseDevicePreview(exported.source);
            throw const FormatException(
              'Attachment length differs from current content',
            );
          }
          item = IdeaAttachment.versioned(
            source: exported.source,
            byteLength: exported.bytes,
            pluginId: a.id!,
          );
          _assets[key] = item;
        }
        attachments.add(item);
        continue;
      }
      if (item != null &&
          item.source.local &&
          !await File(item.source.location).exists()) {
        _assets.remove(key);
        item = null;
      }
      if (item == null) {
        final extension = (a.name ?? '')
            .split('.')
            .last
            .toLowerCase()
            .replaceAll(RegExp('[^a-z0-9]'), '');
        final path = '${cache.path}/${id}_${a.id}.$extension';
        // A fresh host-verified extraction is used for each session. Existing
        // cache names are avoided; user exports are separate platform actions.
        final file = File(
          '$path.${DateTime.now().microsecondsSinceEpoch}.$extension',
        );
        await _call(
          host.Action.exportFile,
          configure: (out) {
            out.id = id;
            out.attachment = a.id;
            out.selectedPath = file.path;
          },
        );
        _sessionPreviewFiles.add(file.path);
        item = IdeaAttachment(
          source: TextureSource(
            location: file.path,
            name: a.name!,
            kind: TextureKind.values.byName(a.kind!),
            local: true,
          ),
          size: a.bytes,
          pluginId: a.id,
        );
        _assets[key] = item;
      }
      attachments.add(item);
    }
    final idea = Idea(
      r.title ?? '',
      r.description ?? '',
      r.category!,
      Idea.icons[r.icon],
      Color(r.color),
      id: id,
      stage: r.stage,
      favorite: r.favorite,
      todos: [...?r.todos].whereType<String>().toList(),
      completed: {...?r.completed}.whereType<String>().toSet(),
      hypothesis: r.hypothesis ?? '',
      conclusion: r.conclusion ?? '',
      attachments: attachments,
      contentRevision: reply.revisionBigInt,
      contentOwner: _owner,
      contentDeleted: r.deleted,
      historicalReceipt: historicalReceipt,
    );
    if (trackRevision) _rememberRevision(id, reply.revisionBigInt);
    return idea;
  }

  /// A complete, format-aware presentation snapshot. No attachment extraction,
  /// migration or legacy JSON conversion is performed here. The known revision
  /// fence includes mutations completed while the page walk was awaiting I/O.
  Future<List<VersionedContentRecord>> loadVersioned({int pageLimit = 128}) =>
      scanVersionedContent(
        versionedContent,
        pageLimit: pageLimit,
        knownRevisions: () => {
          for (final entry in _revisions.entries) entry.key: entry.value,
        },
      );

  @override
  Future<List<Idea>> loadWorkspaceContent() => _loadWorkspaceContent(_owner);

  @override
  Future<Idea> workspaceRecord(VersionedContentRecord record) =>
      _workspaceRecord(_owner, record);

  @override
  Future<Idea> applyWorkspaceTask(
    String operation,
    Idea idea,
    TaskEditCommand command,
  ) => _applyWorkspaceTask(_owner, operation, idea, command);

  @override
  Future<Idea> applyWorkspaceCard(
    String operation,
    Idea idea,
    CardEditCommand command,
  ) => _applyWorkspaceCard(_owner, operation, idea, command);

  Future<List<Idea>> load() async {
    final ideas = <String, Idea>{};
    final revisions = <String, BigInt>{};
    var cursor = '';
    do {
      final page = await _call(
        host.Action.page,
        configure: (r) {
          r.cursor = cursor;
          r.limit = 128;
        },
      );
      cursor = page.cursor ?? '';
      for (final id in page.ids ?? <String?>[]) {
        final current = await _readCurrent(id!);
        revisions[id] = current.revision;
        if (!current.idea.contentDeleted) {
          ideas[id] = current.idea;
        }
      }
    } while (cursor.isNotEmpty);
    // Include cards first observed by a concurrent operation after the page
    // walk. Check again after every awaited read, then publish with no await.
    for (var attempt = 0; attempt < 3; attempt++) {
      for (final id in _revisions.keys.toList()) {
        final known = _revisions[id]!;
        final scanned = revisions[id];
        if (scanned != null && scanned >= known) continue;
        final current = await _readCurrent(id);
        revisions[id] = current.revision;
        if (current.idea.contentDeleted) {
          ideas.remove(id);
        } else {
          ideas[id] = current.idea;
        }
      }
      final complete = _revisions.entries.every((entry) {
        final scanned = revisions[entry.key];
        return scanned != null && scanned >= entry.value;
      });
      if (complete) return ideas.values.toList().reversed.toList();
    }
    throw StateError('Content changed during page scan');
  }

  void _writeIdea(
    wire.IdeaBuilder b,
    Idea idea,
    List<IdeaAttachment> attachments, {
    bool includeImportAliases = false,
  }) {
    b.id = idea.id;
    b.title = idea.title;
    var description = idea.description;
    for (var i = 0; i < attachments.length; i++) {
      final old = idea.attachments[i].source;
      final target = 'attachment:${attachments[i].pluginId}';
      final names = {
        old.location,
        old.name,
        Uri.encodeComponent(old.location),
        Uri.encodeComponent(old.name),
        if (includeImportAliases)
          ...?_importAliases['${idea.id}/${attachments[i].pluginId}'],
      }.toList()..sort((a, b) => b.length.compareTo(a.length));
      for (final name in names) {
        description = description.replaceAll(
          RegExp('attachment:${RegExp.escape(name)}(?=[\\s)>]|\u0024)'),
          target,
        );
      }
    }
    b.description = description;
    b.category = idea.category;
    b.stage = idea.stage;
    b.hypothesis = idea.hypothesis;
    b.conclusion = idea.conclusion;
    b.favorite = idea.favorite;
    b.icon = Idea.icons.indexOf(idea.icon).clamp(0, 3);
    b.color = idea.color.toARGB32();
    final todos = b.initTodos(idea.todos.length);
    for (var i = 0; i < idea.todos.length; i++) {
      todos[i] = idea.todos[i];
    }
    final completed = idea.completed.toList();
    final done = b.initCompleted(completed.length);
    for (var i = 0; i < completed.length; i++) {
      done[i] = completed[i];
    }
    final assets = b.initAssets(attachments.length);
    for (var i = 0; i < attachments.length; i++) {
      final a = attachments[i];
      final out = assets[i];
      out.id = a.pluginId!;
      out.name = a.source.name;
      out.kind = a.source.kind.name;
      out.bytes = a.size;
    }
  }

  Future<IdeaAttachment> _importAttachment(
    String target,
    IdeaAttachment a,
  ) async {
    if (a.pluginId != null) return a;
    late final IdeaAttachment item;
    if (_deviceFiles != null) {
      item = await _deviceFileJob((files) => files.importDeviceFile(target, a));
    } else {
      final r = await _call(
        host.Action.importFile,
        configure: (r) {
          r.id = target;
          r.selectedPath = a.source.location;
          r.name = a.source.name;
          r.kind = a.source.kind.name;
        },
      );
      final asset = _payload(r.payload).idea!.assets![0];
      item = IdeaAttachment(
        source: a.source,
        size: asset.bytes,
        pluginId: asset.id,
      );
    }
    _importAliases['$target/${item.pluginId}'] = {
      a.source.location,
      a.source.name,
      Uri.encodeComponent(a.source.location),
      Uri.encodeComponent(a.source.name),
    };
    // Keep aliases as text only; they never own the read cache.
    // A selected editor file is a staging source, not a durable read cache.
    // Materialize confirmed content through _idea's host export instead.
    return item;
  }

  @override
  Future<Idea> apply(
    PluginAction action,
    Idea idea, {
    String text = '',
    bool flag = false,
    String? operation,
    BigInt? sourceRevision,
  }) async {
    if (idea.contentOwner != null && !identical(idea.contentOwner, _owner)) {
      throw const FormatException('Content belongs to another workbench');
    }
    if (idea.versioned != null) {
      if (operation != null || sourceRevision != null) {
        throw ArgumentError(
          'Use the versioned content API for a fixed operation',
        );
      }
      return _applyVersionedWorkspaceAction(
        _owner,
        action,
        idea,
        text: text,
        flag: flag,
      );
    }
    if (!writable) throw StateError('工作台插件不可用，已有内容仍可查看和导出。');
    final attachments = <IdeaAttachment>[];
    if (action == PluginAction.create || action == PluginAction.edit) {
      for (final a in idea.attachments) {
        attachments.add(await _importAttachment(idea.id, a));
      }
    }
    final builder = MessageBuilder();
    final r = builder.initRoot(wire.requestFactory);
    r.version = 1;
    r.digest = Uint8List.fromList(contract.workbenchDigest);
    r.action = wire.Action.values.byName(action.name);
    r.text = text;
    r.flag = flag;
    if (action == PluginAction.create || action == PluginAction.edit) {
      _writeIdea(
        r.initProposed(),
        idea,
        attachments,
        includeImportAliases: true,
      );
    }
    final bytes = builder.serialize();
    if (bytes.length > 65536) {
      throw const FormatException('当前插件消息容量不足，请缩短正文或改为附件。');
    }
    final result = await _call(
      host.Action.mutate,
      configure: (r) {
        r.id = idea.id;
        r.operation =
            operation ??
            'ui-${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';
        r.revisionBigInt = action == PluginAction.create
            ? BigInt.zero
            : sourceRevision ?? _revisions[idea.id] ?? BigInt.zero;
        r.payload = bytes;
      },
    );
    return _currentAfterCommit(idea.id, result);
  }

  @override
  Future<List<String>> query(
    String section,
    String filter,
    String text,
    String sort, {
    String? operation,
  }) => versionedContent.query(
    section,
    filter,
    text,
    sort,
    operation: operation ?? newQueryOperationId(),
  );
}
