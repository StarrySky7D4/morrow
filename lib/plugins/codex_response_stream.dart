import 'dart:convert';

final class CodexToolCall {
  const CodexToolCall(this.id, this.name, this.arguments);
  final String id, name, arguments;
}

final class CodexRound {
  const CodexRound(this.text, this.calls, this.replay);
  final String text;
  final List<CodexToolCall> calls;
  final List<Map<String, dynamic>> replay;
}

/// Drafts require a completed Responses message or a normal chat stop.
final class CodexResponseStream {
  CodexResponseStream({this.chat = false, this.allowReads = false});
  final bool chat, allowReads;
  final _calls = <CodexToolCall>[];
  final _replay = <Map<String, dynamic>>[];
  final _chatTools = <int, Map<String, String>>{};
  final _reasoning = StringBuffer();
  final _line = <int>[];
  final _data = <String>[];
  final _text = StringBuffer();
  String? _id, _event, completed;
  bool _afterCr = false, _ended = false;
  int _bytes = 0;
  String get preview => _text.toString();

  void add(List<int> bytes) {
    _bytes += bytes.length;
    if (_bytes > 65536) throw const FormatException('Response exceeds 64 KiB');
    for (final byte in bytes) {
      if (_afterCr && byte == 10) {
        _afterCr = false;
        continue;
      }
      _afterCr = byte == 13;
      if (byte == 10 || byte == 13) {
        _acceptLine(utf8.decode(_line));
        _line.clear();
      } else {
        _line.add(byte);
      }
    }
  }

  void _acceptLine(String line) {
    if (line.isEmpty) {
      if (_data.isNotEmpty) _dispatch(_data.join('\n'));
      _data.clear();
      _event = null;
      return;
    }
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    if (field == 'data') _data.add(value);
    if (field == 'event') _event = value;
  }

  void _dispatch(String data) {
    if (data == '[DONE]') {
      if (_ended || (chat && completed == null)) {
        throw const FormatException('Missing completed response');
      }
      _ended = true;
      return;
    }
    if (chat && !_ended) {
      _chatChunk(jsonDecode(data));
      return;
    }
    if (_ended || completed != null) {
      throw const FormatException('Unexpected event after completion');
    }
    final value = jsonDecode(data);
    if (value is! Map ||
        value['type'] is! String ||
        (_event != null && _event != 'message' && _event != value['type'])) {
      throw const FormatException('Invalid Responses event');
    }
    final response = value['response'];
    if (response is Map && response['id'] is String) {
      final id = response['id'] as String;
      if (_id != null && _id != id) {
        throw const FormatException('Response identity changed');
      }
      _id = id;
    }
    switch (value['type']) {
      case 'response.output_text.delta':
        final delta = value['delta'];
        if (delta is! String) throw const FormatException('Invalid text delta');
        _text.write(delta);
      case 'response.failed':
      case 'response.incomplete':
      case 'error':
        throw const FormatException('Model response did not complete');
      case 'response.completed':
        if (response is! Map ||
            response['status'] != 'completed' ||
            response['output'] is! List) {
          throw const FormatException('Missing completed response');
        }
        final parts = <String>[];
        if (allowReads) {
          for (final value in response['output'] as List) {
            if (value is! Map<String, dynamic>) {
              throw const FormatException('Invalid output item');
            }
            if (value['type'] == 'function_call') {
              _addCall(value['call_id'], value['name'], value['arguments']);
            }
            if (const {
              'message',
              'function_call',
              'reasoning',
            }.contains(value['type'])) {
              _replay.add(value);
            }
          }
        }
        for (final item in response['output'] as List) {
          if (item is! Map ||
              item['type'] != 'message' ||
              item['role'] != 'assistant') {
            continue;
          }
          if (item['content'] is! List) {
            throw const FormatException('Invalid assistant content');
          }
          for (final part in item['content'] as List) {
            if (part is Map &&
                part['type'] == 'output_text' &&
                part['text'] is String) {
              parts.add(part['text'] as String);
            }
          }
        }
        final finalText = parts.join();
        if ((finalText.trim().isEmpty && _calls.isEmpty) ||
            (_text.isNotEmpty && preview != finalText)) {
          throw const FormatException(
            'Incomplete or inconsistent response text',
          );
        }
        completed = finalText;
    }
  }

  void _chatChunk(Object? data) {
    if (data is! Map || data['error'] != null || data['choices'] is! List) {
      throw const FormatException('Invalid Chat Completions chunk');
    }
    final id = data['id'];
    if (id is! String || id.isEmpty || (_id != null && id != _id)) {
      throw const FormatException('Response identity changed');
    }
    _id = id;
    final choices = data['choices'] as List;
    if (choices.isEmpty && data['usage'] is Map) return;
    if (completed != null || choices.length != 1 || choices.first is! Map) {
      throw const FormatException('Unexpected chat choice');
    }
    final choice = choices.first as Map;
    final delta = choice['delta'];
    if (choice['index'] != 0 ||
        delta is! Map ||
        (delta['role'] != null && delta['role'] != 'assistant') ||
        (!allowReads && delta['tool_calls'] != null) ||
        delta['function_call'] != null) {
      throw const FormatException('Expected an assistant text response');
    }
    if (allowReads && delta['reasoning_content'] is String) {
      _reasoning.write(delta['reasoning_content']);
    }
    if (allowReads && delta['tool_calls'] != null) {
      if (delta['tool_calls'] is! List) {
        throw const FormatException('Invalid tool call');
      }
      for (final item in delta['tool_calls'] as List) {
        if (item is! Map ||
            item['index'] is! int ||
            item['index'] < 0 ||
            item['index'] > 63) {
          throw const FormatException('Invalid tool index');
        }
        final entry = _chatTools.putIfAbsent(
          item['index'] as int,
          () => {'id': '', 'name': '', 'arguments': ''},
        );
        if (item['id'] is String && (item['id'] as String).isNotEmpty) {
          if (entry['id']!.isNotEmpty && entry['id'] != item['id']) {
            throw const FormatException('Tool identity changed');
          }
          entry['id'] = item['id'];
        }
        final fn = item['function'];
        if (fn is Map) {
          for (final k in ['name', 'arguments']) {
            if (fn[k] is String) entry[k] = entry[k]! + (fn[k] as String);
          }
        }
      }
    }
    final content = delta['content'];
    if (content != null) {
      if (content is! String) throw const FormatException('Expected text');
      _text.write(content);
    }
    final finish = choice['finish_reason'];
    if (finish != null) {
      if (finish == 'tool_calls' && allowReads && _chatTools.isNotEmpty) {
        final functions = <Map>[];
        for (final index in _chatTools.keys.toList()..sort()) {
          final f = _chatTools[index]!;
          _addCall(f['id'], f['name'], f['arguments']);
          functions.add({
            'id': f['id'],
            'type': 'function',
            'function': {'name': f['name'], 'arguments': f['arguments']},
          });
        }
        _replay.add({
          'role': 'assistant',
          'content': preview.isEmpty ? null : preview,
          'tool_calls': functions,
          if (_reasoning.isNotEmpty) 'reasoning_content': _reasoning.toString(),
        });
        completed = preview;
        return;
      }
      if (finish != 'stop' || preview.trim().isEmpty || _chatTools.isNotEmpty) {
        throw const FormatException(
          'The model stopped without a complete answer',
        );
      }
      completed = preview;
    }
  }

  void _addCall(Object? id, Object? name, Object? arguments) {
    if (id is! String ||
        id.isEmpty ||
        name is! String ||
        arguments is! String ||
        _calls.any((v) => v.id == id)) {
      throw const FormatException('Invalid completed tool call');
    }
    _calls.add(CodexToolCall(id, name, arguments));
  }

  CodexRound finishRound() => CodexRound(finish(), _calls, _replay);

  String finish() {
    if (_line.isNotEmpty || _data.isNotEmpty || completed == null) {
      throw const FormatException(
        'The original response has no confirmed ending',
      );
    }
    return completed!;
  }
}
