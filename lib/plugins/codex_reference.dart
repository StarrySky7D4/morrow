import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'codex_assist.dart';
import 'codex_sessions.dart';

String codexSourceStamp(CodexCardSource c) => sha256
    .convert(
      utf8.encode(
        jsonEncode([
          c.id,
          c.title,
          c.body,
          c.revision?.toString(),
          c.category,
          c.stage,
          for (final task in c.tasks) [task.$1, task.$2],
        ]),
      ),
    )
    .toString();

class CodexReferenceReader {
  CodexReferenceReader(this.session, this.turn, this.source);
  final CodexSession session;
  final CodexTurn turn;
  final CodexCardSource Function(String id) source;
  final _stamps = <String, String>{};
  int _calls = 0;
  List<Map<String, String>> get links => [
    for (final e in turn.references.entries.indexed)
      {'ref': 'card:${e.$1 + 1}', 'title': e.$2.value},
  ];
  String read(Object? args) {
    if (++_calls > 64) throw StateError('reference read limit');
    if (args is! Map || args['ref'] is! String || args['offset'] is! int) {
      return jsonEncode({'error': 'Invalid read arguments'});
    }
    final ref = args['ref'] as String, offset = args['offset'] as int;
    if (offset < 0) return jsonEncode({'error': 'Invalid offset'});
    if (ref == 'history') {
      final past = session.turns!
          .where(
            (t) =>
                t.number < turn.number && t.status == CodexTurnStatus.complete,
          )
          .toList();
      final rows = past
          .skip(offset)
          .take(24)
          .map(
            (t) => {
              'turn': t.number,
              'question': String.fromCharCodes(t.question.runes.take(120)),
            },
          )
          .toList();
      return jsonEncode({
        'questions': rows,
        'next_offset': offset + rows.length < past.length
            ? offset + rows.length
            : null,
      });
    }
    String text;
    if (ref.startsWith('card:')) {
      final n = int.tryParse(ref.substring(5));
      if (n == null || n < 1 || n > turn.references.length) {
        return jsonEncode({'error': 'Card is not linked to this turn'});
      }
      final id = turn.references.keys.elementAt(n - 1);
      CodexCardSource card;
      try {
        card = source(id);
      } on StateError {
        return jsonEncode({'error': 'Card is no longer available'});
      }
      final stamp = codexSourceStamp(card);
      if (_stamps.putIfAbsent(id, () => stamp) != stamp) {
        return jsonEncode({'error': 'Card changed during this turn'});
      }
      if (turn.references.length == 1) turn.sourceStamp = stamp;
      text = jsonEncode({
        'title': card.title,
        'body': card.body,
        'category': card.category,
        'stage': card.stage,
        'tasks': [
          for (final t in card.tasks) {'text': t.$1, 'completed': t.$2},
        ],
      });
    } else if (ref.startsWith('turn:')) {
      final n = int.tryParse(ref.substring(5));
      final previous = session.turns!
          .where(
            (t) =>
                t.number == n &&
                t.number < turn.number &&
                t.status == CodexTurnStatus.complete,
          )
          .firstOrNull;
      if (previous == null) {
        return jsonEncode({'error': 'Turn is not available'});
      }
      text = jsonEncode({
        'question': previous.question,
        'answer': previous.answer,
      });
    } else {
      return jsonEncode({'error': 'Unknown reference'});
    }
    final runes = text.runes.skip(offset).take(2401).toList();
    return jsonEncode({
      'ref': ref,
      'text': String.fromCharCodes(runes.take(2400)),
      'next_offset': runes.length > 2400 ? offset + 2400 : null,
    });
  }
}
