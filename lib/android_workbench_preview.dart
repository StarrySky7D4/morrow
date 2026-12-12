import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'android_legacy_card_import.dart';
import 'attachments/attachment.dart';
import 'main.dart' show Idea, MorrowApp;
import 'media/texture_source.dart';
import 'plugins/codex_assist.dart';
import 'plugins/codex_connection.dart' show CodexAddress, CodexApi;
import 'plugins/credential_manager.dart' show StoredCredential;
import 'plugins/editor_recovery.dart';
import 'plugins/editor_session.dart';
import 'plugins/endpoint_control.dart';
import 'plugins/io_task_control.dart';
import 'plugins/studio_storage.dart';
import 'plugins/versioned_content.dart';
import 'plugins/workbench_channel_android.dart';
import 'plugins/workbench_backend.dart';
import 'plugins/workbench_native.dart';

class AndroidWorkbenchPreview extends StatefulWidget {
  const AndroidWorkbenchPreview({super.key, required this.qualify});

  final bool qualify;

  @override
  State<AndroidWorkbenchPreview> createState() =>
      _AndroidWorkbenchPreviewState();
}

class _AndroidWorkbenchPreviewState extends State<AndroidWorkbenchPreview> {
  RustWorkbench? _host;
  RustStudioStorage? _storage;
  Object? _failure;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open({bool create = false}) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    RustWorkbench? opened;
    try {
      final exists = await AndroidWorkbenchChannel.exists(
        qualify: widget.qualify,
      );
      if (!exists && !create && !widget.qualify) return;
      final channel = await AndroidWorkbenchChannel.open(
        create: !exists && (create || widget.qualify),
        qualify: widget.qualify,
      );
      opened = await RustWorkbench.connect(channel, cache: channel.draftCache);
      if (widget.qualify) {
        await _verifySettingsReadOnly(opened);
        await _verifyCardWrites(opened);
        await _verifyAttachment(opened, channel);
        await _verifyVersionedEditor(opened);
        await _verifyLegacyImport(opened, channel);
        final catalog = await _verifyCodexTransforms(opened);
        await _verifyCredentials(opened);
        await _verifyEndpoints(opened, catalog);
        await _verifyHttp(opened, catalog);
        final lyrics = await opened.studio.parseLyrics('[00:01.25]Android');
        if (lyrics.length != 1 ||
            lyrics.single.time != const Duration(milliseconds: 1250) ||
            lyrics.single.text != 'Android') {
          throw StateError('Android isolated studio lyric validation failed');
        }
        debugPrint('Morrow Android isolated studio lyrics verified.');
        debugPrint(
          'Morrow Android audited card writes ${exists ? 'reopened' : 'created'} and verified.',
        );
      }
      final storage = await RustStudioStorage.open(opened);
      if (!mounted) return;
      _host = opened;
      _storage = storage;
      opened = null;
    } catch (error) {
      _failure = error;
      debugPrint('Morrow Android workbench: $error');
    } finally {
      if (opened != null) await _close(opened);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCredentials(RustWorkbench host) async {
    final page = await host.credentialPage();
    final secondRevision = BigInt.from(2);
    final active = page.entries.where((entry) => !entry.disabled);
    final ready = active.where((entry) => entry.revision == secondRevision);
    final pending = active.where((entry) => entry.revision == BigInt.one);
    Future<StoredCredential> save(String value, {StoredCredential? expected}) {
      return host.saveCredential(
        reference: expected?.reference ?? Uint8List(0),
        expectedRevision: expected?.revision ?? BigInt.zero,
        headerName: 'Authorization',
        headerValue: 'Bearer morrow-android-credential-qualification-$value',
        lifetimeDays: 7,
      );
    }

    if (ready.isEmpty) {
      final first = pending.isEmpty ? await save('original') : pending.single;
      final replaced = await save('replaced', expected: first);
      if (replaced.revision != secondRevision ||
          !listEquals(replaced.reference, first.reference)) {
        throw StateError('Android credential replacement changed its identity');
      }
      var staleRejected = false;
      try {
        await save('stale', expected: first);
      } catch (error) {
        if (!error.toString().contains('credential changed')) rethrow;
        staleRejected = true;
      }
      if (!staleRejected) {
        throw StateError('Android accepted a stale credential replacement');
      }
    }
    if (!page.entries.any((entry) => entry.disabled)) {
      final disposable = ready.isNotEmpty && pending.isNotEmpty
          ? pending.single
          : await save('disposable');
      await host.disableCredential(disposable);
    }
    final saved = await host.credentialPage();
    if (saved.next != null ||
        saved.entries.length != 2 ||
        !saved.entries.every((entry) => entry.revision == secondRevision) ||
        saved.entries.where((entry) => entry.disabled).length != 1) {
      throw StateError('Android credential metadata failed validation');
    }
    debugPrint('Morrow Android protected credential lifecycle verified.');
  }

  Future<void> _verifyEndpoints(
    RustWorkbench host,
    CodexCatalog catalog,
  ) async {
    final transport = catalog.find(codexTransportId);
    if (transport == null ||
        !transport.builtin ||
        !transport.enabled ||
        !transport.ioHandlers.contains('morrow.http.forward.v1') ||
        !transport.declaredIo.contains('credential-use') ||
        !catalog.ready) {
      throw StateError('Android endpoint catalog differs from the contract');
    }
    final credentials = (await host.credentialPage()).entries;
    final active = credentials.singleWhere((entry) => !entry.disabled);
    final disabled = credentials.singleWhere((entry) => entry.disabled);
    final public = CodexAddress.parse(
      'https://qualification.morrow.invalid/v1/responses',
      CodexApi.responses,
    );
    final local = CodexAddress.parse('http://127.0.0.1:43218', CodexApi.chat);

    Future<StoredEndpoint> approve(
      CodexAddress address, {
      Uint8List? credential,
      Uint8List? digest,
      BigInt? revision,
    }) => host.saveEndpoint(
      reference: Uint8List(0),
      expectedRevision: BigInt.zero,
      registryRevision: revision ?? catalog.revision,
      lifetimeDays: 1,
      policy: EndpointPolicy(
        packageId: transport.id,
        packageDigest: digest ?? transport.digest,
        origin: address.origin,
        profile: address.profile,
        methods: const ['GET', 'POST'],
        credentialReference: credential ?? Uint8List(0),
        rootCertificate: Uint8List(0),
        maxRequestBytes: 65536,
        maxResponseBytes: 65536,
        maxHeaderBytes: 16384,
        maxConcurrent: 1,
        timeoutMs: 30000,
        maxFrameBytes: 131072,
      ),
    );

    Future<void> reject(Future<StoredEndpoint> attempt, String reason) async {
      try {
        await attempt;
      } catch (error) {
        if (error.toString().contains(reason)) return;
        rethrow;
      }
      throw StateError('Android endpoint qualification accepted $reason');
    }

    final original = await _qualificationEndpoints(host);
    if (!original.any((entry) => entry.policy.origin == public.origin)) {
      await reject(
        approve(public, revision: catalog.revision - BigInt.one),
        'plugin registry changed',
      );
      final wrongDigest = Uint8List.fromList(transport.digest);
      wrongDigest[0] ^= 1;
      await reject(
        approve(public, digest: wrongDigest),
        'plugin digest changed',
      );
      await reject(
        approve(public, credential: disabled.reference),
        'disabled outbound authority',
      );
      await approve(public, credential: active.reference);
    }
    final localEntry = original
        .where((entry) => entry.policy.origin == local.origin)
        .firstOrNull;
    if (localEntry == null || !localEntry.disabled) {
      await host.disableEndpoint(localEntry ?? await approve(local));
    }
    final saved = await _qualificationEndpoints(host);
    final bound = saved.singleWhere(
      (entry) => entry.policy.origin == public.origin,
    );
    final revoked = saved.singleWhere(
      (entry) => entry.policy.origin == local.origin,
    );
    if (bound.disabled ||
        bound.revision != BigInt.one ||
        !listEquals(bound.policy.credentialReference, active.reference) ||
        !listEquals(bound.policy.packageDigest, transport.digest) ||
        !revoked.disabled ||
        revoked.revision != BigInt.from(2)) {
      throw StateError('Android endpoint approval persistence failed');
    }
    debugPrint('Morrow Android endpoint approval lifecycle verified.');
  }

  Future<List<StoredEndpoint>> _qualificationEndpoints(
    RustWorkbench host,
  ) async {
    final entries = <StoredEndpoint>[];
    Uint8List? after, snapshot;
    do {
      final page = await host.endpointPage(after: after, snapshot: snapshot);
      entries.addAll(page.entries);
      after = page.next;
      snapshot = page.snapshot;
    } while (after != null);
    return entries;
  }

  Future<void> _verifyHttp(RustWorkbench host, CodexCatalog catalog) async {
    const origin = 'http://127.0.0.1:43219';
    const first = 'data: first\n\n';
    const last = 'data: done\n\n';
    final transport = catalog.find(codexTransportId)!;
    final credential = (await host.credentialPage()).entries.singleWhere(
      (entry) => !entry.disabled,
    );
    final existing = (await _qualificationEndpoints(host))
        .where((entry) => entry.policy.origin == origin)
        .firstOrNull;
    final endpoint =
        existing ??
        await host.saveEndpoint(
          reference: Uint8List(0),
          expectedRevision: BigInt.zero,
          registryRevision: catalog.revision,
          lifetimeDays: 1,
          policy: EndpointPolicy(
            packageId: transport.id,
            packageDigest: transport.digest,
            origin: origin,
            profile: 2,
            methods: const ['POST'],
            credentialReference: credential.reference,
            rootCertificate: Uint8List(0),
            maxRequestBytes: 65536,
            maxResponseBytes: 65536,
            maxHeaderBytes: 16384,
            maxConcurrent: 1,
            timeoutMs: 5000,
            maxFrameBytes: 131072,
          ),
        );
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 43219);
    final finish = Completer<void>();
    var hits = 0;
    server.listen((request) async {
      hits++;
      final body = await utf8.decoder.bind(request).join();
      if (request.method != 'POST' ||
          !const {
            '/v1/responses',
            '/limit',
            '/deadline',
          }.contains(request.uri.path) ||
          body != '{"model":"morrow-fixture"}' ||
          request.headers.value(HttpHeaders.authorizationHeader) !=
              'Bearer morrow-android-credential-qualification-replaced') {
        request.response.statusCode = HttpStatus.badRequest;
        await request.response.close();
        return;
      }
      final response = request.response;
      // Leave this request open until the client deadline, then close it with
      // the fixture server. The host must not infer that the POST was undone.
      if (request.uri.path == '/deadline') return;
      response.headers.contentType = ContentType('text', 'event-stream');
      response.bufferOutput = false;
      if (request.uri.path == '/limit') {
        try {
          response.add(Uint8List(endpoint.policy.maxResponseBytes + 1));
          await response.close();
        } on SocketException {
          // The client can close as soon as the size limit is exceeded.
        }
        return;
      }
      response.write(first);
      await response.flush();
      await finish.future;
      response.write(last);
      await response.close();
    });
    try {
      final random = Random.secure();
      HttpTaskRequest attempt(String path, int timeoutMs) => HttpTaskRequest(
        submission: Uint8List.fromList(
          List.generate(32, (_) => random.nextInt(256)),
        ),
        endpoint: endpoint.reference,
        endpointRevision: endpoint.revision,
        packageDigest: transport.digest,
        registryRevision: catalog.revision,
        method: 'POST',
        target: path,
        headers: [
          HttpTaskHeader(
            name: 'accept',
            value: Uint8List.fromList(utf8.encode('text/event-stream')),
          ),
        ],
        body: Uint8List.fromList(utf8.encode('{"model":"morrow-fixture"}')),
        timeoutMs: timeoutMs,
      );
      final request = attempt('/v1/responses', 5000);
      final started = await host.startHttp(request);
      final key = started.key!;
      final deadline = Stopwatch()..start();
      final preview = BytesBuilder();
      while (preview.length < first.length &&
          deadline.elapsed < const Duration(seconds: 4)) {
        final (phase, bytes) = await host.pollHttpStream(key, preview.length);
        preview.add(bytes);
        if (phase.exit != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      if (utf8.decode(preview.takeBytes()) != first) {
        throw StateError('Android HTTP did not deliver a live SSE preview');
      }
      finish.complete();
      while ((await host.pollIo(key)).exit == null &&
          deadline.elapsed < const Duration(seconds: 6)) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      final read = await host.readIo(key);
      final result = read.result;
      final outcome = result?.http;
      if (read.snapshot.exit == null ||
          result?.unknown != false ||
          outcome?.status != IoHttpStatus.completed ||
          outcome?.httpStatus != HttpStatus.ok ||
          utf8.decode(outcome!.body) != first + last ||
          hits != 1) {
        throw StateError(
          'Android HTTP request or streamed reply verification failed',
        );
      }
      await host.acknowledgeIo(key);
      var replayRejected = false;
      try {
        await host.startHttp(request);
      } catch (error) {
        if (!error.toString().contains('repeated Android HTTP submission')) {
          rethrow;
        }
        replayRejected = true;
      }
      if (!replayRejected || hits != 1) {
        throw StateError('Android HTTP replay was not rejected');
      }
      debugPrint('Morrow Android authorized HTTP and live SSE verified.');
      for (final (path, timeout, expected) in [
        ('/limit', 5000, IoExecutionFault.limits),
        ('/deadline', 1000, IoExecutionFault.deadline),
      ]) {
        final previousHits = hits;
        final attemptRequest = attempt(path, timeout);
        final task = await host.startHttp(attemptRequest);
        final taskKey = task.key!;
        final timer = Stopwatch()..start();
        while ((await host.pollIo(taskKey)).exit == null &&
            timer.elapsed < const Duration(seconds: 7)) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        final reply = await host.readIo(taskKey);
        final failed = reply.result;
        if (reply.snapshot.exit == null ||
            !listEquals(reply.snapshot.submission, attemptRequest.submission) ||
            !listEquals(reply.snapshot.key, taskKey) ||
            failed == null ||
            !failed.unknown ||
            failed.cancelled ||
            failed.executionFault != expected ||
            failed.http != null ||
            hits != previousHits + 1) {
          throw StateError('Android HTTP fault verification failed for $path');
        }
        await host.acknowledgeIo(taskKey);
      }
      debugPrint(
        'Morrow Android HTTP limits and deadline verified with unknown delivery.',
      );
    } finally {
      if (!finish.isCompleted) finish.complete();
      await server.close(force: true);
    }
  }

  Future<CodexCatalog> _verifyCodexTransforms(RustWorkbench host) async {
    final assist = CodexAssist(
      host,
      host,
      host,
      isCurrent: () => true,
      bundlePath: (_) => null,
    );
    final catalog = await assist.catalog();
    final entry = catalog.find(codexPluginId);
    if (entry == null ||
        entry.version != '0.4.0' ||
        !entry.builtin ||
        entry.declared.isNotEmpty ||
        entry.declaredIo.isNotEmpty ||
        !catalog.cardReady) {
      throw StateError(
        'Android bundled Codex catalog differs from the contract',
      );
    }
    final card = await assist.card(catalog, true);
    if (card.nodes.where((node) => codexActions.contains(node.action)).length !=
        codexActions.length) {
      throw StateError('Android bundled Codex card actions differ');
    }

    Uint8List encode(Object value) =>
        Uint8List.fromList(utf8.encode(jsonEncode(value)));
    final question = '模拟器问题😀' * 2500;
    const references = [
      {'title': '版本化卡片', 'ref': 'card:1'},
    ];
    final sessionInput = encode({
      'action': 'codex.assist.ask',
      'question': question,
      'references': references,
      'turn_number': 2,
    });
    final session = jsonDecode(
      utf8.decode(
        await assist.invoke(catalog, 'codex.assist.session', sessionInput),
      ),
    ) as Map;
    final sessionContext = session['input'] as Map;
    if (sessionContext['question'] != question ||
        (sessionContext['references'] as List).single['ref'] != 'card:1' ||
        sessionContext['turn_number'] != 2 ||
        !(session['instructions'] as String).contains('morrow_read')) {
      throw StateError('Android Codex session lost question or reference data');
    }

    final source = CodexCardSource(
      'android-codex-card',
      '版本化卡片',
      '原正文',
      '实验',
      '待验证',
      BigInt.from(2),
      const [('保留任务', true)],
      versioned: true,
    );
    for (final action in codexActions) {
      final (input, _) = CodexAssist.contextBytes(
        action,
        'android-fixture-model',
        '只核对选中卡片',
        [source],
      );
      final request = jsonDecode(
        utf8.decode(await assist.invoke(catalog, action, input)),
      ) as Map;
      final context = jsonDecode(request['input'] as String) as Map;
      final selected = (context['selected_cards'] as List).single as Map;
      if (request['model'] != 'android-fixture-model' ||
          request['stream'] != true ||
          request['store'] != false ||
          selected['revision'] != '2' ||
          (selected['todos'] as List).single['completed'] != true) {
        throw StateError(
          'Android Codex request lost its model or card revision',
        );
      }
    }
    final proposed = await assist.proposal(
      catalog,
      'codex.assist.breakdown',
      '- 保留附件\n- 检查已完成任务',
    );
    if (!listEquals(proposed.todos, ['保留附件', '检查已完成任务'])) {
      throw StateError('Android Codex proposal changed the task text');
    }

    final handler = entry.handlers.singleWhere(
      (h) => h.name == 'codex.assist.session',
    );
    try {
      await host.transformExternal(
        entry,
        catalog.revision + BigInt.one,
        handler,
        sessionInput,
      );
      throw StateError('Android Codex accepted a stale catalog revision');
    } catch (error) {
      if (!error.toString().contains(
        'Android bundled Codex selection changed',
      )) {
        rethrow;
      }
    }
    debugPrint('Morrow Android isolated Codex card transforms verified.');
    return catalog;
  }

  Future<void> _verifySettingsReadOnly(RustWorkbench host) async {
    final current = await host.readUiLocale();
    try {
      await host.saveUiLocale(current == 'en' ? 'system' : 'en');
    } catch (error) {
      if (error.toString().contains('Android 工作台暂不支持此操作。') &&
          await host.readUiLocale() == current) {
        return;
      }
      rethrow;
    }
    throw StateError('Android workbench accepted a write during qualification');
  }

  Future<void> _verifyCardWrites(RustWorkbench host) async {
    const id = 'android-workbench-write-v1';
    const create = 'android-workbench-write-v1-create';
    const edit = 'android-workbench-write-v1-edit';
    const title = 'Android 卡片写入验证';
    const editedTitle = 'Android 卡片编辑已封存';
    Idea fixture(String name) => Idea(
      name,
      '通过隔离插件计算并由可信宿主提交。',
      '灵感',
      Idea.icons.first,
      const Color(0xff2563eb),
      id: id,
    );
    final existing = (await host.loadWorkspaceContent())
        .where((idea) => idea.id == id)
        .firstOrNull;
    if (existing == null || existing.contentRevision == BigInt.one) {
      for (var attempt = 0; attempt < 2; attempt++) {
        final created = await host.apply(
          PluginAction.create,
          fixture(title),
          operation: create,
        );
        if (created.contentRevision != BigInt.one || created.title != title) {
          throw StateError('Android create receipt did not match');
        }
      }
      for (var attempt = 0; attempt < 2; attempt++) {
        final edited = await host.apply(
          PluginAction.edit,
          fixture(editedTitle),
          operation: edit,
          sourceRevision: BigInt.one,
        );
        if (edited.contentRevision != BigInt.two ||
            edited.title != editedTitle) {
          throw StateError('Android edit receipt did not match');
        }
      }
    }
    try {
      await host.apply(
        PluginAction.edit,
        fixture('stale'),
        operation: '$edit-stale',
        sourceRevision: BigInt.one,
      );
      throw StateError('Android accepted a stale edit');
    } catch (error) {
      if (!error.toString().contains('revision conflict')) rethrow;
    }
    final saved = (await host.loadWorkspaceContent()).singleWhere(
      (idea) => idea.id == id,
    );
    if (saved.contentRevision != BigInt.two || saved.title != editedTitle) {
      throw StateError('Android stored edit did not match');
    }
  }

  Future<void> _verifyAttachment(
    RustWorkbench host,
    AndroidWorkbenchChannel channel,
  ) async {
    const id = 'android-workbench-attachment-v2';
    const name = 'android-attachment.txt';
    final bytes = Uint8List.fromList(
      utf8.encode('Morrow Android attachment fixture\n'),
    );
    var saved = (await host.loadWorkspaceContent())
        .where((idea) => idea.id == id)
        .firstOrNull;
    if (saved == null) {
      final selected = await channel.prepareAttachment(
        XFile.fromData(bytes, path: name),
      );
      saved = await host.apply(
        PluginAction.create,
        Idea(
          'Android 附件保存与重开',
          '合成文本附件',
          '灵感',
          Idea.icons.first,
          const Color(0xff2563eb),
          id: id,
          attachments: [selected],
        ),
        operation: '$id-create',
      );
    }
    final attachment = saved.attachments.single;
    if (attachment.source.name != name ||
        attachment.size != bytes.length ||
        !listEquals(
          await XFile(attachment.source.location).readAsBytes(),
          bytes,
        )) {
      throw StateError(
        'Android attachment bytes did not survive audited storage',
      );
    }
    debugPrint('Morrow Android audited attachment bytes verified.');
  }

  Future<void> _verifyVersionedEditor(RustWorkbench host) async {
    const id = 'android-workbench-versioned-editor';
    const title = 'Android 版本化编辑已封存';
    const task = '重复任务';
    final content = host.versionedContent;
    final page = await host.loadWorkspaceContent();
    if (!page.any((card) => card.id == id)) {
      await host.apply(
        PluginAction.create,
        Idea(
          'Android 任务升级验证',
          '初稿',
          '灵感',
          Idea.icons.first,
          const Color(0xff2563eb),
          id: id,
          todos: const [task, task],
          completed: const {task},
        ),
        operation: '$id-create',
      );
    }
    var current = await content.read(id);
    if (current.formatVersion == 1) {
      final plan = await content.planMigration(id);
      current = (await content.migrate(plan)).current;
      if (!(await content.migrate(plan)).receipt.repeated) {
        throw StateError('Android task upgrade retry lost its receipt');
      }
    }
    final taskIds = current.tasks.map((item) => item.id).toList();
    if (current.origin?.sourceRevision != BigInt.one ||
        taskIds.toSet().length != 2 ||
        current.tasks.any((item) => item.text != task)) {
      throw StateError('Android task upgrade did not preserve the baseline');
    }
    if (current.revision == BigInt.two) {
      if (current.ambiguousCount != 2) {
        throw StateError('Android upgrade lost an ambiguous task');
      }
      final editor = await host.openVersionedEditor(id);
      try {
        final paste = await editor.studio.capture('html', '<b>Android</b>');
        await editor.recordPaste(
          PasteInsertion(
            id: '$id-paste',
            field: 'description',
            before: current.description,
            startUtf16: 0,
            endUtf16: current.description.length,
            parts: [PastePart.ticket(paste.ticket!)],
            after: paste.markdown,
          ),
        );
        final saved = await editor.save(
          CardEditFields(
            title: title,
            description: paste.markdown,
            hypothesis: current.hypothesis,
            conclusion: current.conclusion,
            icon: current.icon,
            color: current.color,
            assets: current.assets,
          ),
          EditorFields(
            title: title,
            description: paste.markdown,
            hypothesis: current.hypothesis,
            conclusion: current.conclusion,
            todos: '',
          ),
        );
        current = saved.current;
        await (editor as VersionedEditorAcknowledgement).acknowledgePresented(
          saved.receipt,
        );
      } finally {
        await editor.close();
      }
    }
    if (current.revision == BigInt.from(3)) {
      current = (await content.editTasks(
        '$id-task',
        id,
        current.revision,
        TaskEditCommand.setCompletion(taskIds.first, true),
      )).current;
    }
    if (current.revision != BigInt.from(4) ||
        current.title != title ||
        current.description != '**Android**' ||
        !listEquals(current.tasks.map((task) => task.id).toList(), taskIds) ||
        current.tasks.first.completion != VersionedTaskCompletion.complete ||
        current.tasks.last.completion !=
            VersionedTaskCompletion.legacyAmbiguous ||
        (await host.inspectEditorRecoveries(id: id)).isNotEmpty) {
      throw StateError('Android versioned editor evidence does not match');
    }
    debugPrint('Morrow Android versioned editor and TaskId upgrade verified.');
  }

  Future<void> _verifyLegacyImport(
    RustWorkbench host,
    AndroidWorkbenchChannel channel,
  ) async {
    const first = 'android-legacy-import-first';
    const second = 'android-legacy-import-second';
    const blocked = 'android-legacy-import-blocked';
    const title = 'Android 旧卡片复制验证';
    const edited = 'Android 已复制卡片保留后续编辑';
    const bytes = 'Morrow Android legacy attachment';
    const name = 'legacy-import-qualification.txt';
    final support = await getApplicationSupportDirectory();
    final file = File('${support.path}/textures/$name');
    await file.parent.create(recursive: true);
    if (!await file.exists()) await file.writeAsString(bytes, flush: true);
    final attached = IdeaAttachment(
      source: TextureSource(
        location: file.path,
        name: name,
        kind: TextureKind.file,
        local: true,
      ),
      size: bytes.length,
    );
    Idea fixture(String id, {String label = title}) => Idea(
      label,
      id == first ? '[原附件](attachment:${Uri.encodeComponent(file.path)})' : '',
      '灵感',
      Idea.icons.first,
      const Color(0xff2563eb),
      id: id,
      favorite: id == first,
      todos: const ['重复任务', '重复任务'],
      completed: const {'重复任务'},
      attachments: id == first ? [attached] : [],
    );
    final importer = AndroidLegacyCardImport(host, channel);
    Future<int> copy(List<Idea> cards) => importer.copySnapshot({
      'version': 1,
      'ideas': cards.map((card) => card.toJson()).toList(),
    });
    final original = fixture(first);
    final next = fixture(second);
    final before = await host.loadWorkspaceContent();
    final firstCopy = await copy([original]);
    final resumed = await copy([original, next]);
    if (firstCopy != (before.any((card) => card.id == first) ? 0 : 1) ||
        resumed != (before.any((card) => card.id == second) ? 0 : 1)) {
      throw StateError('Android legacy import did not resume from receipts');
    }
    final card = (await host.loadWorkspaceContent()).singleWhere(
      (c) => c.id == first,
    );
    final asset = card.attachments.single;
    if (asset.source.name != name ||
        !card.description.contains('attachment:${asset.pluginId}') ||
        !card.favorite ||
        card.todos.length != 2 ||
        card.completed.single != '重复任务' ||
        await File(asset.source.location).readAsString() != bytes ||
        await file.readAsString() != bytes) {
      throw StateError('Android legacy card or attachment did not match');
    }
    if (card.title == title) {
      card.title = edited;
      await host.apply(PluginAction.edit, card, operation: '$first-edit');
    }
    if (await copy([original, next]) != 0 ||
        (await host.versionedContent.read(first)).title != edited) {
      throw StateError('An Android legacy import retry changed a copied card');
    }
    try {
      await copy([fixture(blocked), fixture(first, label: '来源更改')]);
      throw StateError('An Android legacy import accepted a conflict');
    } on FormatException catch (error) {
      if (!error.message.contains('already has a different copy')) rethrow;
    }
    if ((await host.loadWorkspaceContent()).any((card) => card.id == blocked)) {
      throw StateError(
        'Android legacy import did not preflight its collisions',
      );
    }
    debugPrint('Morrow Android legacy card copy and retry verified.');
  }

  Future<void> _close(RustWorkbench host) async {
    try {
      final drafts = await host.prepareEditorDraftClose();
      await host.finishEditorDraftClose(drafts);
      await host.close();
    } catch (error) {
      debugPrint('Morrow Android workbench shutdown: $error');
    }
  }

  @override
  void dispose() {
    if (_host case final host?) unawaited(_close(host));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_host case final host?) {
      final channel = host.channel as AndroidWorkbenchChannel;
      return MorrowApp(
        storage: _storage,
        workbench: host,
        initialWarning: host.maintenanceWarning,
        pluginManagementAvailable: false,
        androidWorkbenchPreview: true,
        androidCodexDirectory: channel.codexLibrary,
        cardAttachmentImport: channel.prepareAttachment,
        onImportLegacyCards: AndroidLegacyCardImport(
          host,
          channel,
        ).copyStoredCards,
      );
    }
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: _busy
              ? const CircularProgressIndicator()
              : _failure == null
              ? FilledButton(
                  onPressed: () => _open(create: true),
                  child: const Text('创建 Android 工作台'),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Android 工作台无法打开，请保留原资料库。'),
                    TextButton(onPressed: _open, child: const Text('重试')),
                  ],
                ),
        ),
      ),
    );
  }
}
