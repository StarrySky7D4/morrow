import 'dart:convert';

/// Only a completed Responses event can produce a draft. Deltas are display-only.
final class CodexResponseStream {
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
      _ended = true;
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
        if (finalText.trim().isEmpty ||
            (_text.isNotEmpty && preview != finalText)) {
          throw const FormatException(
            'Incomplete or inconsistent response text',
          );
        }
        completed = finalText;
    }
  }

  String finish() {
    if (_line.isNotEmpty || _data.isNotEmpty || completed == null) {
      throw const FormatException(
        'The original response has no confirmed ending',
      );
    }
    return completed!;
  }
}
