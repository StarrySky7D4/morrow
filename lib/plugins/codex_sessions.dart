import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../pending_ui_writes.dart';
import 'codex_session_files.dart';

enum CodexTurnStatus { sending, complete, stopped, interrupted, failed }

class CodexTurn {
  CodexTurn(this.number, this.question, this.action, Map<String, String> refs)
    : references = Map.unmodifiable(refs);
  final int number;
  final String question, action;
  final Map<String, String> references;
  String answer = '', notice = '', sourceStamp = '';
  CodexTurnStatus status = CodexTurnStatus.sending;
  Map<String, dynamic> toJson() => {
    'n': number,
    'question': question,
    'action': action,
    'refs': references,
    'answer': answer,
    'status': status.name,
    'notice': notice,
    'sourceStamp': sourceStamp,
  };
  static CodexTurn from(Map<String, dynamic> j) {
    final t = CodexTurn(
      j['n'] as int,
      j['question'] as String,
      j['action'] as String,
      Map<String, String>.from(j['refs'] as Map),
    );
    t.answer = j['answer'] as String;
    t.notice = j['notice'] as String;
    t.sourceStamp = j['sourceStamp'] as String;
    t.status = CodexTurnStatus.values.byName(j['status'] as String);
    if (t.status == CodexTurnStatus.sending) {
      t.status = CodexTurnStatus.interrupted;
    }
    return t;
  }
}

class CodexSession {
  CodexSession(this.id);
  final String id;
  String title = '', draft = '', action = 'codex.assist.ask', provider = '';
  int updated = DateTime.now().microsecondsSinceEpoch;
  final references = <String, String>{};
  List<CodexTurn>? turns;
  Map<String, dynamic> meta() => {
    'title': title,
    'provider': provider,
    'draft': draft,
    'action': action,
    'updated': updated,
    'refs': Map.of(references),
  };
  static CodexSession from(String id, Map<String, dynamic> json) {
    final s = CodexSession(id);
    s.title = json['title'] as String;
    s.provider = json['provider'] as String? ?? '';
    s.draft = json['draft'] as String;
    s.action = json['action'] as String;
    s.updated = json['updated'] as int;
    s.references.addAll(Map<String, String>.from(json['refs'] as Map));
    return s;
  }
}

class CodexSessions extends ChangeNotifier {
  CodexSessions(String? library) : files = CodexSessionFiles(library);
  final CodexSessionFiles files;
  final items = <CodexSession>[];
  CodexSession? current;
  String? runningId;
  final _failedWrites = <String>{};
  bool get saveFailed => _failedWrites.isNotEmpty;
  bool _disposed = false;
  Future<void>? _loading;
  Future<void> _tail = Future.value();
  int _selection = 0;
  Future<void> Function()? stopRunning;
  void changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _queue(String key, Map<String, dynamic> snapshot) {
    final next = _tail.then((_) => files.write(key, snapshot));
    _tail = next.then<void>(
      (_) {
        if (_failedWrites.remove(key)) changed();
      },
      onError: (Object e, StackTrace st) {
        _failedWrites.add(key);
        changed();
      },
    );
    return pendingUiWrites.track(next);
  }

  Future<void> ready() => current != null
      ? Future.value()
      : _loading ??= _load().whenComplete(() => _loading = null);
  Future<void> _load() async {
    final restored = <CodexSession>[];
    for (final key in await files.list('s-')) {
      final meta = await files.read(key);
      if (meta != null) restored.add(CodexSession.from(key.substring(2), meta));
    }
    items
      ..clear()
      ..addAll(restored)
      ..sort((a, b) => b.updated.compareTo(a.updated));
    final last = (await files.read('active'))?['id'];
    if (items.isEmpty) {
      await create();
    } else {
      await select(items.where((v) => v.id == last).firstOrNull ?? items.first);
    }
  }

  Future<CodexSession> create() async {
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final s = CodexSession(id)..turns = [];
    await meta(s);
    items.insert(0, s);
    await select(s);
    return s;
  }

  Future<void> select(CodexSession s) async {
    final generation = ++_selection;
    if (s.turns == null) {
      final keys = await files.list('t-${s.id}-')
        ..sort();
      final turns = <CodexTurn>[];
      for (final k in keys) {
        final v = await files.read(k);
        if (v != null) turns.add(CodexTurn.from(v));
      }
      s.turns ??= turns;
    }
    if (_selection != generation || _disposed) return;
    current = s;
    changed();
    await _queue('active', {'id': s.id});
  }

  Future<void> meta(CodexSession s) => _queue('s-${s.id}', s.meta());
  Future<void> record(CodexSession s, CodexTurn t) =>
      _queue('t-${s.id}-${t.number.toString().padLeft(10, '0')}', t.toJson());
  void modify(CodexSession s, {bool notify = true}) {
    unawaited(meta(s).catchError((Object _) {}));
    if (notify) changed();
  }

  Future<CodexTurn> begin(
    CodexSession s,
    String question,
    String action,
  ) async {
    if (runningId != null) throw StateError('turn already running');
    runningId = s.id;
    final t = CodexTurn(
      (s.turns!.lastOrNull?.number ?? 0) + 1,
      question,
      action,
      s.references,
    );
    s.turns!.add(t);
    s.updated = DateTime.now().microsecondsSinceEpoch;
    if (s.title.isEmpty) {
      s.title = String.fromCharCodes(question.runes.take(42));
    }
    s.draft = '';
    s.action = 'codex.assist.ask';
    try {
      await record(s, t);
      await meta(s);
    } catch (_) {
      t.status = CodexTurnStatus.failed;
      runningId = null;
      s.draft = question;
      changed();
      rethrow;
    }
    changed();
    return t;
  }

  void attach(CodexSession s, String id, String title) {
    if (s.references.containsKey(id)) return;
    if (s.references.length >= 16) throw StateError('reference limit');
    s.references[id] = title;
    modify(s);
  }

  List<Map<String, Object>> recent(CodexSession s, CodexTurn current) {
    final newest = <Map<String, Object>>[];
    int bytes = 0;
    for (final turn in s.turns!.reversed) {
      if (turn.number >= current.number ||
          turn.status != CodexTurnStatus.complete) {
        continue;
      }
      final row = <String, Object>{
        'turn': turn.number,
        'question': turn.question,
        'answer': turn.answer,
      };
      final size = utf8.encode(jsonEncode(row)).length;
      if (bytes + size > 16000) break;
      newest.add(row);
      bytes += size;
    }
    return newest.reversed.toList();
  }

  @override
  void dispose() {
    _disposed = true;
    final stop = stopRunning;
    if (stop != null) unawaited(stop().catchError((Object _) {}));
    super.dispose();
  }
}
