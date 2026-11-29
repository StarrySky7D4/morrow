import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'codex_assist.dart';
import 'codex_attachment.dart';
import 'codex_read_tool.dart';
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
          if (c.attachments.isNotEmpty)
            [
              for (final a in c.attachments)
                [
                  a.pluginId,
                  a.source.name,
                  a.byteLength.toString(),
                  a.pluginId == null ? a.source.location : null,
                ],
            ],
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
  String? _documentKey;
  CodexAttachmentDocument? _document;
  final _reads = <String, int>{};

  CodexCardSource? _card(int n) {
    if (n < 1 || n > turn.references.length) return null;
    final id = turn.references.keys.elementAt(n - 1);
    final card = source(id), stamp = codexSourceStamp(card);
    if (_stamps.putIfAbsent(id, () => stamp) != stamp) {
      throw StateError('Card changed during this turn');
    }
    if (turn.references.length == 1) turn.sourceStamp = stamp;
    return card;
  }

  Future<CodexReadResult> resolve(
    Object? args, {
    int imageBudget = 950000,
  }) async {
    final ref = args is Map ? args['ref'] : null;
    final offset = args is Map ? args['offset'] : null;
    if (ref is! String || offset is! int || offset < 0) {
      return CodexReadResult(read(args));
    }
    final key = '$ref@$offset';
    _reads[key] = (_reads[key] ?? 0) + 1;
    if (_reads[key]! > 12) throw StateError('Repeated reference read limit');
    final match = RegExp(r'^card:([1-9][0-9]*)/attachment:([1-9][0-9]*)$')
        .firstMatch(ref);
    if (match == null) return CodexReadResult(read(args));
    try {
      final n = int.parse(match[1]!);
      final card = _card(n), a = int.parse(match[2]!) - 1;
      if (card == null || a >= card.attachments.length) {
        return CodexReadResult(
          jsonEncode({'error': 'Attachment is not linked to this turn'}),
        );
      }
      final asset = card.attachments[a];
      final paged = asset.extension == 'pdf';
      final doc = !paged && _documentKey == ref && _document != null
          ? _document!
          : await readCodexAttachment(asset, offset, imageBudget);
      if (!paged) {
        _documentKey = ref;
        _document = doc;
      }
      _card(n);
      if (doc.image != null) {
        if (!paged && offset != 0) {
          return CodexReadResult(
            jsonEncode({'error': 'Image offset must be zero'}),
          );
        }
        return CodexReadResult(
          jsonEncode({
            'ref': ref,
            'name': asset.source.name,
            if (doc.text.isNotEmpty)
              'text': String.fromCharCodes(doc.text.runes.take(2800)),
            if (doc.text.runes.length > 2800) 'text_preview_truncated': true,
            if (paged) 'page': offset + 1,
            if (paged) 'pages': doc.pages,
            'next_offset': paged && offset + 1 < doc.pages! ? offset + 1 : null,
          }),
          image: doc.image,
        );
      }
      return CodexReadResult(_page(ref, doc.text, offset));
    } on FormatException catch (e) {
      // Filesystem paths and parser internals do not belong in a model response.
      final reason = e.message;
      return CodexReadResult(
        jsonEncode({
          'error':
              reason.startsWith('Use text,') ||
                  reason.startsWith('PDF page unavailable')
              ? reason
              : 'Attachment could not be decoded as a supported document',
        }),
      );
    } catch (_) {
      return CodexReadResult(
        jsonEncode({
          'error': 'Attachment is unavailable or changed during this turn',
        }),
      );
    }
  }

  String _page(String ref, String content, int offset) {
    const size = 2400;
    final runes = content.runes.skip(offset).take(size + 1).toList();
    return jsonEncode({
      'ref': ref,
      'text': String.fromCharCodes(runes.take(size)),
      'next_offset': runes.length > size ? offset + size : null,
      'characters': content.runes.length,
    });
  }

  List<Map<String, String>> get links => [
    for (final e in turn.references.entries.indexed)
      {'ref': 'card:${e.$1 + 1}', 'title': e.$2.value},
  ];
  String read(Object? args) {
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
      CodexCardSource? card;
      try {
        card = n == null ? null : _card(n);
      } on StateError {
        return jsonEncode({'error': 'Card changed or unavailable'});
      }
      if (card == null) {
        return jsonEncode({'error': 'Card is not linked to this turn'});
      }
      text = jsonEncode({
        'title': card.title,
        if (card.attachments.isNotEmpty)
          'attachments': [
            for (final a in card.attachments.indexed)
              {
                'ref': '$ref/attachment:${a.$1 + 1}',
                'name': a.$2.source.name,
                'bytes': a.$2.byteLength.toString(),
              },
          ],
        'body': card.body,
        'category': card.category,
        'stage': card.stage,
        'tasks': [
          for (final t in card.tasks) {'text': t.$1, 'completed': t.$2},
        ],
      });
    } else if (ref == 'question') {
      text = turn.question;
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
    return _page(ref, text, offset);
  }
}
