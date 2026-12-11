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
  bool archived = false;
  final models = <String, String>{};
  final references = <String, String>{};
  List<CodexTurn>? turns;
  Map<String, dynamic> meta() => {
    'title': title,
    'provider': provider,
    'archived': archived,
    'models': Map.of(models),
    'draft': draft,
    'action': action,
    'updated': updated,
    'refs': Map.of(references),
  };
  static CodexSession from(String id, Map<String, dynamic> json) {
    final s = CodexSession(id);
    s.title = json['title'] as String;
    s.provider = json['provider'] as String? ?? '';
    s.archived = json['archived'] as bool? ?? false;
    s.models.addAll(
      Map<String, String>.from(json['models'] as Map? ?? const {}),
    );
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
  Iterable<CodexSession> get active => items.where((s) => !s.archived);
  final _removing = <String>{};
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
    final deleted = (await files.list('d-')).map((k) => k.substring(2)).toSet();
    for (final id in deleted) {
      try {
        await files.purge(id);
      } catch (_) {
        _failedWrites.add('d-$id');
      }
    }
    for (final key in await files.list('s-')) {
      if (deleted.contains(key.substring(2))) continue;
      final meta = await files.read(key);
      if (meta != null) restored.add(CodexSession.from(key.substring(2), meta));
    }
    items
      ..clear()
      ..addAll(restored)
      ..sort((a, b) => b.updated.compareTo(a.updated));
    final last = (await files.read('active'))?['id'];
    if (active.isEmpty) {
      await create();
    } else {
      await select(
        active.where((v) => v.id == last).firstOrNull ?? active.first,
      );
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
    if (s.archived || !items.contains(s) || _removing.contains(s.id)) return;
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
    if (_selection != generation ||
        _disposed ||
        s.archived ||
        !items.contains(s) ||
        _removing.contains(s.id)) {
      return;
    }
    current = s;
    changed();
    await _queue('active', {'id': s.id});
  }

  Future<void> meta(CodexSession s) =>
      _removing.contains(s.id) ? Future.value() : _queue('s-${s.id}', s.meta());
  Future<void> saveFace(bool visible) => _queue('face', {'visible': visible});
  Future<void> record(CodexSession s, CodexTurn t) =>
      _removing.contains(s.id) || !items.contains(s)
      ? Future.value()
      : _queue('t-${s.id}-${t.number.toString().padLeft(10, '0')}', t.toJson());
  void modify(CodexSession s, {bool notify = true}) {
    if (!items.contains(s) || _removing.contains(s.id)) return;
    unawaited(meta(s).catchError((Object _) {}));
    if (notify) changed();
  }

  Future<CodexTurn> begin(
    CodexSession s,
    String question,
    String action,
  ) async {
    if (runningId != null ||
        s.archived ||
        _removing.contains(s.id) ||
        !items.contains(s)) {
      throw StateError('conversation unavailable');
    }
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

  Future<void> rename(CodexSession s, String name) async {
    final title = name.trim();
    if (title.isEmpty || !items.contains(s) || _removing.contains(s.id)) return;
    final old = s.title;
    s.title = title;
    try {
      await meta(s);
    } catch (_) {
      if (s.title == title) s.title = old;
      rethrow;
    }
    changed();
  }

  Future<void> _nextActive() async {
    if (active.isEmpty) {
      await create();
    } else {
      await select(active.first);
    }
  }

  Future<void> archive(CodexSession s, bool value) async {
    if (!items.contains(s) || s.archived == value || _removing.contains(s.id)) {
      return;
    }
    if (runningId == s.id) throw StateError('conversation still running');
    s.archived = value;
    try {
      await meta(s);
    } catch (_) {
      s.archived = !value;
      rethrow;
    }
    if (value && current == s) {
      await _nextActive();
    } else {
      changed();
    }
  }

  Future<void> remove(CodexSession s) async {
    if (runningId == s.id) throw StateError('conversation still running');
    if (!items.contains(s) || !_removing.add(s.id)) return;
    try {
      // The marker follows all pending writes and makes a partial purge resumable.
      await _queue('d-${s.id}', const {'deleted': true});
    } catch (_) {
      _removing.remove(s.id);
      rethrow;
    }
    items.remove(s);
    if (current == s) {
      current = null;
      changed();
      await _nextActive();
    } else {
      changed();
    }
    await files.purge(s.id);
    _removing.remove(s.id);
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
