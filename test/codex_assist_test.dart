import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:morrow_studio/plugins/codex_assist.dart';
import 'package:morrow_studio/plugins/codex_connection.dart';
import 'package:morrow_studio/plugins/codex_response_stream.dart';

String event(Map<String, Object?> value) =>
    'data: ${jsonEncode(value)}\r\n\r\n';
String delta(String text) =>
    event({'type': 'response.output_text.delta', 'delta': text});
String terminal(String text) => event({
  'type': 'response.completed',
  'response': {
    'id': 'resp-local',
    'status': 'completed',
    'output': [
      {
        'type': 'message',
        'role': 'assistant',
        'content': [
          {'type': 'output_text', 'text': text},
        ],
      },
    ],
  },
});

void main() {
  test(
    'connection preserves provider prefixes and rejects ambiguous addresses',
    () {
      final base = CodexAddress.parse(
        'https://example.test/api/openai/v1/',
        CodexApi.chat,
      );
      expect(base.origin, 'https://example.test');
      expect(base.target, '/api/openai/v1/chat/completions');
      final exact = CodexAddress.parse(
        'http://127.0.0.1:11434/v1/responses',
        CodexApi.chat,
      );
      expect(exact.profile, 2);
      expect(exact.api, CodexApi.responses);
      for (final bad in [
        'https://user@site.test/v1',
        'http://online.test/v1',
        'https://x.test/a/../b',
        'https://x.test/v1?k=a',
        'https://x.test//host',
        'https://x.test/v1#secret',
      ]) {
        expect(
          () => CodexAddress.parse(bad, CodexApi.chat),
          throwsFormatException,
        );
      }
    },
  );
  test('Chat Completions confirms visible text and rejects partial or failed streams', () {
    String chunk(String id, Map delta, String? finish) => event({
      'id': id,
      'choices': [
        {'index': 0, 'delta': delta, 'finish_reason': finish},
      ],
    });
    final body =
        chunk('one', {
          'role': 'assistant',
          'reasoning_content': 'private reasoning',
        }, null) +
        chunk('one', {'content': '你好😀'}, null);
    final stop = chunk('one', {}, 'stop');
    final stream = CodexResponseStream(chat: true);
    for (final byte in utf8.encode(
      '$body$stop${event({'id': 'one', 'choices': [], 'usage': {}})}data: [DONE]\n\n',
    )) {
      stream.add([byte]);
    }
    expect(stream.finish(), '你好😀');
    for (final broken in [
      body,
      '${body}data: [DONE]\n\n',
      body + chunk('other', {}, 'stop'),
      body + chunk('one', {}, 'length'),
      body + chunk('one', {'tool_calls': []}, 'stop'),
    ]) {
      expect(() {
        final s = CodexResponseStream(chat: true);
        s.add(utf8.encode(broken));
        s.finish();
      }, throwsFormatException);
    }
  });
  test('SSE handles split UTF-8, CRLF and exact terminal confirmation', () {
    final stream = CodexResponseStream();
    for (final b in utf8.encode(
      '${delta('一😀')}${terminal('一😀')}data: [DONE]\n\n',
    )) {
      stream.add([b]);
    }
    expect(stream.preview, '一😀');
    expect(stream.finish(), '一😀');
  });
  test('a broken, failed, or inconsistent stream yields no draft', () {
    for (final value in [
      delta('partial'),
      delta('a') + terminal('b'),
      delta('x') + event({'type': 'response.incomplete'}),
      'data: [DONE]\n\n',
      terminal('ok').trimRight(),
      terminal('ok') + delta('late'),
    ]) {
      expect(() {
        final s = CodexResponseStream();
        s.add(utf8.encode(value));
        s.finish();
      }, throwsFormatException);
    }
  });
  test('only selected data fits in a bounded Unicode snapshot', () {
    CodexCardSource card(String id, String text) =>
        CodexCardSource(id, 'title', text, '实验', '待验证', BigInt.one, []);
    final source = card('selected', '😀' * 70000);
    final (input, shortened) = CodexAssist.contextBytes(
      'codex.assist.rewrite',
      'local',
      '',
      [source],
    );
    expect(shortened, isTrue);
    expect(input.length, lessThanOrEqualTo(65536));
    final data = jsonDecode(utf8.decode(input));
    expect(data['cards'].single['id'], 'selected');
    expect(data['cards'].single['body'], isNot(contains('\uFFFD')));
    expect(
      () => CodexAssist.contextBytes('codex.assist.rewrite', 'local', '', [
        source,
        card('other', 'private'),
      ]),
      throwsFormatException,
    );
  });
}
