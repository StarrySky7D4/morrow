import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'codex_assist.dart';
import 'codex_connection.dart';
import 'codex_login.dart';
import 'codex_read_tool.dart';
import 'codex_reference.dart';
import 'codex_sessions.dart';
import 'endpoint_control.dart';

/// One explicit send may service read-only reference calls. A failed HTTP
/// request is never replayed; only a confirmed tool request opens another round.
class CodexConversationRun {
  CodexConversationRun(this.assist, this.catalog, this.config, this.endpoint);
  final CodexAssist assist;
  final CodexCatalog catalog;
  final CodexConnection config;
  final StoredEndpoint? endpoint;
  Future<void> Function()? _stop;
  bool stopped = false;
  Future<void> cancel() async {
    stopped = true;
    await _stop?.call();
  }

  void check() {
    if (stopped) throw StateError('cancelled');
    assist.check();
  }

  Future<String> run(
    CodexSessions book,
    CodexSession s,
    CodexTurn t,
    CodexReferenceReader reader,
    void Function(String) preview,
  ) async {
    check();
    await assist.requireBundled(catalog, withTransport: !config.subscription);
    final history = book.recent(s, t);
    final payload = {
      'action': t.action,
      'question': t.question,
      'references': reader.links,
      'turn_number': t.number,
      'recent_turns': history,
      if (t.number > 1) 'history_index': 'history',
    };
    final composed = await assist.invoke(
      catalog,
      'codex.assist.session',
      Uint8List.fromList(utf8.encode(jsonEncode(payload))),
    );
    final plan = jsonDecode(utf8.decode(composed)) as Map;
    final instructions = plan['instructions'] as String,
        input = jsonEncode(plan['input']);
    final useTool = reader.links.isNotEmpty || t.number > 1;
    String read(Object? args) {
      check();
      return reader.read(args);
    }

    check();
    if (config.subscription) {
      final login = CodexLogin();
      _stop = login.cancel;
      return login.run(
        instructions,
        input,
        preview,
        read: useTool ? read : null,
      );
    }
    final address = CodexAddress.parse(config.url, config.api);
    final e = endpoint;
    if (e == null || e.policy.origin != address.origin) {
      throw StateError('connection changed');
    }
    final chat = address.api == CodexApi.chat;
    final function = {
      'name': morrowReadName,
      'description': morrowReadDescription,
      'parameters': morrowReadSchema,
    };
    final messages = <Map<String, dynamic>>[
      if (chat) {'role': 'system', 'content': instructions},
      {'role': 'user', 'content': input},
    ];
    var prefix = '';
    while (true) {
      check();
      final body = {
        'model': config.model,
        'stream': true,
        if (chat)
          'messages': messages
        else ...{
          'store': false,
          'instructions': instructions,
          'input': messages,
          if (useTool) 'include': ['reasoning.encrypted_content'],
        },
        if (useTool)
          'tools': [
            if (chat)
              {'type': 'function', 'function': function}
            else
              {'type': 'function', ...function},
          ],
      };
      final request = CodexRequest(assist.io);
      _stop = request.cancel;
      final round = await request.runRound(
        catalog,
        e,
        Uint8List.fromList(utf8.encode(jsonEncode(body))),
        (value) {
          if (!stopped && value.isNotEmpty) preview(prefix + value);
        },
        target: address.target,
        chat: chat,
        allowReads: useTool,
      );
      check();
      if (round.calls.isEmpty) return prefix + round.text;
      if (round.text.isNotEmpty) prefix += '${round.text}\n\n';
      messages.addAll(round.replay);
      for (final call in round.calls) {
        if (call.name != morrowReadName) {
          throw const FormatException('Unexpected requested tool');
        }
        final result = read(jsonDecode(call.arguments));
        messages.add(
          chat
              ? {'role': 'tool', 'tool_call_id': call.id, 'content': result}
              : {
                  'type': 'function_call_output',
                  'call_id': call.id,
                  'output': result,
                },
        );
      }
    }
  }
}
