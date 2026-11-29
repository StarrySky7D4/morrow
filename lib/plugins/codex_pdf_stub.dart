import 'dart:typed_data';

Future<({int pages, String text, Uint8List bytes})> readPage(
  String path,
  int index,
) => throw UnsupportedError('PDF reader requires Windows');
