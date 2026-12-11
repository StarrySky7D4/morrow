import 'dart:typed_data';

Future<({int pages, String text, Uint8List bytes})> readPage(
  String path,
  int index, {
  required int expectedBytes,
}) => throw UnsupportedError('PDF reader is unavailable on this platform');
