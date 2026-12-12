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
    final payload = <String, dynamic>{
      'action': t.action,
      'question': t.question,
      'references': reader.links,
      'turn_number': t.number,
      'recent_turns': history,
      if (t.number > 1) 'history_index': 'history',
    };
    // The guest transform and approved HTTP endpoint use bounded messages.
    // Keep the original in the turn and expose it by Unicode offset when needed.
    final inlineBudget = config.subscription
        ? 48000
        : (endpoint?.policy.maxRequestBytes ?? 65536) ~/ 3;
    final paged = utf8.encode(jsonEncode(payload)).length > inlineBudget;
    if (paged) {
      final chars = t.question.runes;
      final head = String.fromCharCodes(chars.take(900));
      final length = chars.length;
      final tail = length > 1800
          ? String.fromCharCodes(chars.skip(length - 900))
          : '';
      payload['question'] = tail.isEmpty ? t.question : '$head\n[…]\n$tail';
      payload['question_ref'] = 'question';
      payload['question_characters'] = chars.length;
      payload['recent_turns'] = const [];
    }
    final composed = await assist.invoke(
      catalog,
      'codex.assist.session',
      Uint8List.fromList(utf8.encode(jsonEncode(payload))),
    );
    final plan = jsonDecode(utf8.decode(composed)) as Map;
    final prompt = Map<String, dynamic>.from(plan['input'] as Map);
    // The local client has no 64-KiB HTTP envelope. Give ordinary long
    // questions to the model verbatim; very large ones remain pageable.
    if (paged &&
        config.subscription &&
        utf8.encode(t.question).length <= 256 * 1024) {
      prompt['question'] = t.question;
      prompt.remove('question_ref');
      prompt.remove('question_characters');
    }
    final instructions = plan['instructions'] as String,
        input = jsonEncode(prompt);
    final useTool =
        reader.links.isNotEmpty ||
        t.number > 1 ||
        prompt.containsKey('question_ref');
    Future<CodexReadResult> read(Object? args, {int? imageBudget}) async {
      check();
      final result = await reader.resolve(
        args,
        imageBudget: imageBudget ?? (config.subscription ? 950000 : 14000),
      );
      check();
      return result;
    }

    final model =
        s.models[config.modelKey] ?? (config.subscription ? '' : config.model);

    check();
    if (config.subscription) {
      final login = CodexLogin();
      _stop = login.cancel;
      return login.run(
        instructions,
        input,
        preview,
        model: model,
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
    final rounds = <List<Map<String, dynamic>>>[];
    bool omitted = false;
    var prefix = '';
    while (true) {
      check();
      Uint8List encodeRequest() {
        final transcript = [
          ...messages,
          if (omitted)
            {
              'role': 'user',
              'content': 'Earlier reference lookups in this turn are available again through morrow_read.',
            },
          for (final group in rounds) ...group,
        ];
        final body = {
          'model': model,
          'stream': true,
          if (chat && config.disableThinking) 'reasoning_effort': 'none',
          if (chat)
            'messages': transcript
          else ...{
            'store': false,
            'instructions': instructions,
            'input': transcript,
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
        return Uint8List.fromList(utf8.encode(jsonEncode(body)));
      }

      var encoded = encodeRequest();
      while (encoded.length > e.policy.maxRequestBytes && rounds.length > 1) {
        rounds.removeAt(0);
        omitted = true;
        encoded = encodeRequest();
      }
      final request = CodexRequest(assist.io);
      _stop = request.cancel;
      final round = await request.runRound(
        catalog,
        e,
        encoded,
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
      final group = [...round.replay];
      final images = <Map<String, dynamic>>[];
      for (final call in round.calls) {
        if (call.name != morrowReadName) {
          throw const FormatException('Unexpected requested tool');
        }
        final result = await read(
          jsonDecode(call.arguments),
          imageBudget: (14000 ~/ round.calls.length).clamp(800, 14000),
        );
        group.add(
          chat
              ? {
                  'role': 'tool',
                  'tool_call_id': call.id,
                  'content': result.text,
                }
              : {
                  'type': 'function_call_output',
                  'call_id': call.id,
                  'output': result.image == null
                      ? result.text
                      : [
                          {'type': 'input_text', 'text': result.text},
                          {'type': 'input_image', 'image_url': result.image},
                        ],
                },
        );
        if (chat && result.image != null) {
          images.add({
            'role': 'user',
            'content': [
              {
                'type': 'text',
                'text':
                    'Image returned for the preceding attachment lookup: ${call.arguments}',
              },
              {
                'type': 'image_url',
                'image_url': {'url': result.image},
              },
            ],
          });
        }
      }
      group.addAll(images);
      rounds.add(group);
    }
  }
}
