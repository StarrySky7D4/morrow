import '../attachments/attachment.dart';

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:morrow_core_client/ui.dart' show UiDocument;

import 'codex_response_stream.dart';
import 'endpoint_control.dart';
import 'io_task_control.dart';
import 'plugin_library.dart';

const codexPluginId = 'org.morrow.codex-assist';
const codexTransportId = 'org.example.morrow.http-forward';
const codexActions = {
  'codex.assist.ask',
  'codex.assist.rewrite',
  'codex.assist.breakdown',
  'codex.assist.summarize',
};

abstract interface class WorkbenchCodexBundle {
  String? bundledCodexPackage(String name);
}

final class CodexCardSource {
  CodexCardSource(
    this.id,
    this.title,
    this.body,
    this.category,
    this.stage,
    this.revision,
    Iterable<(String, bool?)> tasks, {
    this.versioned = false,
    Iterable<IdeaAttachment> attachments = const [],
  }) : tasks = List.unmodifiable(tasks),
       attachments = List.unmodifiable(attachments);
  final String id, title, body, category, stage;
  final BigInt? revision;
  final List<(String, bool?)> tasks;
  final bool versioned;
  final List<IdeaAttachment> attachments;
}

final class CodexProposal {
  const CodexProposal({this.body, this.todos = const []});
  final String? body;
  final List<String> todos;
}

final class CodexCatalog {
  CodexCatalog(this.revision, this.entries);
  final BigInt revision;
  final List<PluginLibraryEntry> entries;
  PluginLibraryEntry? find(String id) =>
      entries.where((e) => e.id == id).firstOrNull;
  bool get cardReady =>
      find(codexPluginId)?.enabled == true &&
      find(codexPluginId)?.available == true &&
      find(codexPluginId)!.handlers
          .any((h) => h.name == 'codex.assist.session');
  bool get ready {
    final assistant = find(codexPluginId), transport = find(codexTransportId);
    return assistant != null &&
        assistant.available &&
        assistant.enabled &&
        transport != null &&
        transport.available &&
        transport.enabled &&
        transport.ioHandlers.contains('morrow.http.forward.v1') &&
        transport.approvedIo.contains('http-request');
  }
}

final class CodexAssist {
  CodexAssist(
    this.plugins,
    this.endpoints,
    this.io, {
    required this.isCurrent,
    required this.bundlePath,
    this.androidBundled = false,
  });
  final ExternalPluginControl plugins;
  final WorkbenchEndpointControl endpoints;
  final WorkbenchIoTaskControl io;
  final bool Function() isCurrent;
  final String? Function(String) bundlePath;
  final bool androidBundled;
  void check() {
    if (!isCurrent()) throw StateError('Card workspace closed');
  }

  Future<CodexCatalog> catalog() async {
    var cursor = '';
    BigInt? revision;
    final entries = <PluginLibraryEntry>[], seen = <String>{};
    do {
      check();
      final page = await plugins.pluginPage(cursor: cursor, revision: revision);
      if (revision != null && revision != page.revision) {
        throw StateError('Plugin catalog changed');
      }
      revision = page.revision;
      entries.addAll(page.entries);
      cursor = page.cursor;
      if (cursor.isNotEmpty && !seen.add(cursor)) {
        throw StateError('Invalid plugin cursor');
      }
    } while (cursor.isNotEmpty);
    return CodexCatalog(revision, entries);
  }

  static bool canUpgrade(String version) =>
      const {'0.1.0', '0.2.0', '0.3.0'}.contains(version);

  /// The user enables the card or approves the API connection before installing.
  Future<CodexCatalog> enableBundled({bool withTransport = true}) async {
    if (androidBundled) {
      final state = await catalog();
      await requireBundled(state, withTransport: withTransport);
      return state;
    }
    for (final spec in [
      (codexPluginId, 'codex-assist'),
      if (withTransport) (codexTransportId, 'http-forward'),
    ]) {
      final path = bundlePath(spec.$2);
      if (path == null) throw StateError('Windows plugin bundle unavailable');
      check();
      final bundled = await plugins.inspectPlugin(path);
      final expected = bundled.entries.single;
      if (expected.id != spec.$1 ||
          expected.declared.isNotEmpty ||
          (spec.$1 == codexPluginId && expected.declaredIo.isNotEmpty) ||
          expected.declaredIo.any(
            (v) => v != 'http-request' && v != 'credential-use',
          )) {
        throw StateError('Unexpected bundled plugin declaration');
      }
      var state = await catalog();
      var installed = state.find(spec.$1);
      if (installed == null ||
          (spec.$1 == codexPluginId &&
              canUpgrade(installed.version) &&
              expected.version == '0.4.0')) {
        check();
        await plugins.importPlugin(path, expected.digest, state.revision);
        state = await catalog();
        installed = state.find(spec.$1);
      }
      if (installed == null || !listEquals(installed.digest, expected.digest)) {
        throw StateError('Installed package differs from the bundled version');
      }
      if (spec.$1 == codexTransportId &&
          !installed.approvedIo.toSet().containsAll(expected.declaredIo)) {
        check();
        await plugins.configureExternalIo(
          installed,
          state.revision,
          expected.declaredIo,
        );
        state = await catalog();
        installed = state.find(spec.$1)!;
      }
      if (!installed.enabled) {
        check();
        await plugins.configureExternal(
          installed,
          state.revision,
          const [],
          true,
        );
      }
    }
    return catalog();
  }

  Future<void> requireBundled(
    CodexCatalog state, {
    bool withTransport = true,
  }) async {
    if (androidBundled) {
      check();
      final card = state.find(codexPluginId);
      final transport = state.find(codexTransportId);
      if (!state.cardReady ||
          card?.builtin != true ||
          card!.declared.isNotEmpty ||
          card.declaredIo.isNotEmpty ||
          withTransport &&
              (!state.ready ||
                  transport?.builtin != true ||
                  transport!.declared.isNotEmpty ||
                  !transport.approvedIo.contains('credential-use'))) {
        throw StateError('Android bundled Codex unavailable');
      }
      return;
    }
    for (final spec in [
      (codexPluginId, 'codex-assist'),
      if (withTransport) (codexTransportId, 'http-forward'),
    ]) {
      check();
      final path = bundlePath(spec.$2);
      if (path == null) throw StateError('Bundled package unavailable');
      final expected = (await plugins.inspectPlugin(path)).entries.single;
      final actual = state.find(spec.$1);
      if (expected.id != spec.$1 ||
          actual == null ||
          !listEquals(actual.digest, expected.digest)) {
        throw StateError('Installed package identity changed');
      }
    }
  }

  Future<List<StoredEndpoint>> choices(CodexCatalog state) async {
    final transport = state.find(codexTransportId);
    if (transport == null) return [];
    final result = <StoredEndpoint>[];
    Uint8List? after, snapshot;
    final seen = <String>{};
    do {
      check();
      final page = await endpoints.endpointPage(
        after: after,
        snapshot: snapshot,
      );
      if (snapshot != null && !listEquals(snapshot, page.snapshot)) {
        throw StateError('Endpoints changed');
      }
      snapshot = page.snapshot;
      for (final e in page.entries) {
        if (!e.disabled &&
            e.expiresMs > BigInt.from(DateTime.now().millisecondsSinceEpoch) &&
            e.policy.packageId == codexTransportId &&
            listEquals(e.policy.packageDigest, transport.digest) &&
            e.policy.methods.contains('POST') &&
            (e.policy.credentialReference.isEmpty ||
                transport.approvedIo.contains('credential-use'))) {
          result.add(e);
        }
      }
      after = page.next;
      if (after != null && !seen.add(base64Encode(after))) {
        throw StateError('Invalid endpoint cursor');
      }
    } while (after != null);
    return result;
  }

  Future<Uint8List> invoke(
    CodexCatalog state,
    String handler,
    Uint8List input,
  ) {
    check();
    final e = state.find(codexPluginId)!;
    final h = e.handlers.singleWhere((v) => v.name == handler);
    if (!e.enabled || !e.available || input.length > h.maxInputBytes) {
      throw StateError('Plugin input exceeds its declaration');
    }
    return plugins.transformExternal(e, state.revision, h, input);
  }

  Future<UiDocument> card(CodexCatalog state, bool zh) async =>
      UiDocument.decode(
        await invoke(
          state,
          'codex.assist.card',
          Uint8List.fromList(utf8.encode(zh ? 'zh' : 'en')),
        ),
      );

  static (Uint8List, bool) contextBytes(
    String action,
    String model,
    String instruction,
    List<CodexCardSource> selected, {
    String format = 'responses',
    String? previousAnswer,
  }) {
    if (!codexActions.contains(action) ||
        selected.isEmpty ||
        selected.length > 16 ||
        ((action == 'codex.assist.rewrite' ||
                action == 'codex.assist.breakdown') &&
            selected.length != 1) ||
        selected.map((v) => v.id).toSet().length != selected.length) {
      throw const FormatException('Invalid card selection');
    }
    if (model.trim().isEmpty ||
        utf8.encode(model.trim()).length > 128 ||
        utf8.encode(instruction).length > 4096 ||
        (action == 'codex.assist.ask' && instruction.trim().isEmpty) ||
        !const {'responses', 'chat'}.contains(format)) {
      throw const FormatException('Invalid model or instructions');
    }
    var truncated = false;
    for (var limit = 65536; limit >= 64; limit ~/= 2) {
      String clip(String value) {
        if (value.length <= limit || value.runes.length <= limit) return value;
        truncated = true;
        return String.fromCharCodes(value.runes.take(limit));
      }

      final cards = [
        for (final c in selected)
          {
            'id': c.id,
            'revision': c.revision?.toString(),
            'title': clip(c.title),
            'body': clip(c.body),
            'category': c.category,
            'stage': c.stage,
            'todos': [
              for (final t in c.tasks.take(min(64, limit ~/ 4)))
                {'text': clip(t.$1), 'completed': t.$2},
            ],
          },
      ];
      if (selected.any((c) => c.tasks.length > min(64, limit ~/ 4))) {
        truncated = true;
      }
      final json = jsonEncode({
        'model': model.trim(),
        'instruction': instruction,
        'format': format,
        if (previousAnswer != null) 'previous_answer': clip(previousAnswer),
        'cards': cards,
      });
      final bytes = utf8.encode(json);
      // The Responses message contains the context as a JSON string inside its envelope.
      if (bytes.length <= 65536 &&
          utf8.encode(jsonEncode(json)).length < 64512) {
        return (Uint8List.fromList(bytes), truncated);
      }
    }
    throw const FormatException('Selected card metadata exceeds 64 KiB');
  }

  Future<CodexProposal> proposal(
    CodexCatalog state,
    String action,
    String text,
  ) async {
    final large =
        action != 'codex.assist.breakdown' && utf8.encode(text).length > 8192;
    if (text.trim().isEmpty || text.contains('\u0000')) {
      throw const FormatException('Invalid proposed text');
    }
    final input = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'action': action,
          if (large) 'text_ref': 'full_reply' else 'text': text,
        }),
      ),
    );
    final decoded = jsonDecode(
      utf8.decode(await invoke(state, 'codex.assist.proposal', input)),
    );
    if (decoded is! Map || decoded.length != 1) {
      throw const FormatException('Invalid draft proposal');
    }
    if (action == 'codex.assist.breakdown') {
      final tasks = List<String>.from(decoded['todos'] as List);
      if (tasks.isEmpty ||
          tasks.length > 64 ||
          tasks.any((t) => t.trim().isEmpty || utf8.encode(t).length > 512)) {
        throw const FormatException('Invalid proposed tasks');
      }
      return CodexProposal(todos: List.unmodifiable(tasks));
    }
    if (large && decoded['body_ref'] == 'full_reply') {
      return CodexProposal(body: text.trim());
    }
    final body = decoded['body'] as String;
    if (body.trim().isEmpty || utf8.encode(body).length > 32768) {
      throw const FormatException('Invalid proposed text');
    }
    return CodexProposal(body: body);
  }
}

/// The host knows why it stopped waiting, not whether the provider ran the request.
enum CodexTransferFailure implements Exception { limit, deadline }

final class CodexRequest {
  CodexRequest(this.io);
  final WorkbenchIoTaskControl io;
  Uint8List? _key;
  bool _cancelled = false, _cancelSent = false, _sent = false;
  bool get sent => _sent;
  Future<void> cancel() async {
    _cancelled = true;
    final k = _key;
    if (k != null && !_cancelSent) {
      _cancelSent = true;
      await io.cancelIo(k);
    }
  }

  Future<String> run(
    CodexCatalog state,
    StoredEndpoint endpoint,
    Uint8List body,
    void Function(String) onPreview, {
    String target = '/v1/responses',
    bool chat = false,
  }) async => (await runRound(
    state,
    endpoint,
    body,
    onPreview,
    target: target,
    chat: chat,
  )).text;

  Future<CodexRound> runRound(
    CodexCatalog state,
    StoredEndpoint endpoint,
    Uint8List body,
    void Function(String) onPreview, {
    required String target,
    required bool chat,
    bool allowReads = false,
  }) async {
    final preview = CodexResponseStream(chat: chat, allowReads: allowReads);
    final bytes = await _exchange(
      state,
      endpoint,
      body,
      target: target,
      method: 'POST',
      accept: 'text/event-stream',
      onBytes: (data) {
        preview.add(data);
        onPreview(preview.preview);
      },
    );
    final result = CodexResponseStream(chat: chat, allowReads: allowReads)
      ..add(bytes);
    onPreview(result.preview);
    return result.finishRound();
  }

  Future<List<String>> modelList(
    CodexCatalog state,
    StoredEndpoint endpoint,
    String target,
  ) async {
    if (!endpoint.policy.methods.contains('GET')) {
      throw StateError('Model list unavailable for this connection');
    }
    final bytes = await _exchange(
      state,
      endpoint,
      Uint8List(0),
      target: target,
      method: 'GET',
      accept: 'application/json',
    );
    final parsed = jsonDecode(utf8.decode(bytes));
    if (parsed is! Map || parsed['data'] is! List) {
      throw const FormatException('Invalid model list');
    }
    final ids = <String>{};
    for (final row in parsed['data'] as List) {
      final id = row is Map ? row['id'] : null;
      if (id is String &&
          id.isNotEmpty &&
          id.length <= 128 &&
          !id.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
        ids.add(id);
      }
    }
    return ids.toList();
  }

  Future<Uint8List> _exchange(
    CodexCatalog state,
    StoredEndpoint endpoint,
    Uint8List body, {
    required String target,
    required String method,
    required String accept,
    void Function(Uint8List)? onBytes,
  }) async {
    if (_sent || _cancelled) throw StateError('This request has already ended');
    if (body.length > endpoint.policy.maxRequestBytes) {
      throw const FormatException(
        'Request exceeds the approved endpoint budget',
      );
    }
    final random = Random.secure();
    final identity = Uint8List.fromList(
      List.generate(32, (_) => random.nextInt(256)),
    );
    final request = HttpTaskRequest(
      submission: identity,
      endpoint: endpoint.reference,
      endpointRevision: endpoint.revision,
      packageDigest: state.find(codexTransportId)!.digest,
      registryRevision: state.revision,
      method: method,
      target: target,
      headers: [
        for (final h in [
          if (method == 'POST') ('Content-Type', 'application/json'),
          ('Accept', accept),
        ])
          HttpTaskHeader(
            name: h.$1,
            value: Uint8List.fromList(ascii.encode(h.$2)),
          ),
      ],
      body: body,
      timeoutMs: min(30000, endpoint.policy.timeoutMs),
    );
    HttpTaskValidation.validateRequest(request);
    _sent = true;
    IoTaskSnapshot s;
    try {
      s = await io.startHttp(request);
    } catch (_) {
      // Observe once by the original identity. A lost reply never causes another POST.
      s = await io.ioStatus();
      if (s.key == null || !listEquals(s.submission, identity)) rethrow;
    }
    if (s.key == null || !listEquals(s.submission, identity)) {
      throw StateError('Unconfirmed request identity');
    }
    final key = _key = s.key!;
    var offset = 0;
    final deadline = Stopwatch()..start();
    bool readTerminal = false;
    try {
      while (s.delivery != IoDeliveryPhase.ready) {
        if (_cancelled) await cancel();
        if (deadline.elapsedMilliseconds > request.timeoutMs + 5000 ||
            s.delivery == IoDeliveryPhase.unavailable ||
            s.delivery == IoDeliveryPhase.consumed) {
          throw StateError('Unconfirmed request outcome');
        }
        await Future<void>.delayed(const Duration(milliseconds: 80));
        if (io case WorkbenchHttpStreamPreview streaming when onBytes != null) {
          final observation = await streaming.pollHttpStream(key, offset);
          s = observation.$1;
          if (observation.$2.isNotEmpty) {
            offset += observation.$2.length;
            onBytes(observation.$2);
          }
        } else {
          s = await io.pollIo(key);
        }
        if (!listEquals(s.key, key) || !listEquals(s.submission, identity)) {
          throw StateError('Original task changed');
        }
      }
      final read = await io.readIo(key);
      final result = read.result;
      readTerminal = result != null;
      if (!listEquals(read.snapshot.key, key) ||
          !listEquals(read.snapshot.submission, identity) ||
          result == null ||
          _cancelled ||
          result.cancelled) {
        throw StateError('Unconfirmed request outcome');
      }
      if (result.unknown && result.http == null) {
        if (result.executionFault == IoExecutionFault.limits) {
          throw CodexTransferFailure.limit;
        }
        if (result.executionFault == IoExecutionFault.deadline) {
          throw CodexTransferFailure.deadline;
        }
      }
      if (result.unknown ||
          result.exitCode != 0 ||
          result.executionFault != IoExecutionFault.none ||
          result.http?.status != IoHttpStatus.completed) {
        throw StateError('Unconfirmed request outcome');
      }
      final http = result.http!;
      if (http.httpStatus < 200 || http.httpStatus >= 300) {
        throw StateError('HTTP ${http.httpStatus}');
      }
      if (!http.headers.any(
        (h) =>
            h.name.toLowerCase() == 'content-type' &&
            ascii
                    .decode(h.value, allowInvalid: true)
                    .split(';')
                    .first
                    .trim()
                    .toLowerCase() ==
                accept,
      )) {
        throw FormatException('Expected $accept');
      }
      return http.body;
    } finally {
      // Reclaim only an observed, exited owner. The ordinary IO history retains Unknown.
      try {
        var current = await io.pollIo(key);
        if (current.exit == null) {
          if (!readTerminal) await cancel();
          final cleanup = Stopwatch()..start();
          while (current.exit == null &&
              cleanup.elapsed < const Duration(seconds: 3)) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
            current = await io.pollIo(key);
          }
        }
        if (current.exit != null && current.delivery == IoDeliveryPhase.ready) {
          await io.readIo(key);
        }
        if (current.exit != null) await io.acknowledgeIo(key);
      } finally {
        _key = null;
      }
    }
  }
}
