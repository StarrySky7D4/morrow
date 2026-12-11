import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

Future<({int pages, String text, Uint8List bytes})> readPage(
  String path,
  int index, {
  required int expectedBytes,
}) async {
  if (Platform.isAndroid) {
    try {
      final result = await const MethodChannel('dev.morrow/android-workbench')
          .invokeMapMethod<String, Object>('renderAttachmentPdf', {
            'path': path,
            'index': index,
            'bytes': expectedBytes,
          });
      final pages = result?['pages'],
          text = result?['text'],
          image = result?['image'];
      if (pages is! int ||
          pages <= index ||
          text is! String ||
          image is! Uint8List ||
          image.isEmpty) {
        throw const FormatException('PDF page unavailable or unreadable');
      }
      return (pages: pages, text: text, bytes: image);
    } on PlatformException {
      throw const FormatException(
        'PDF page unavailable, encrypted or unreadable',
      );
    }
  }
  final helper = File.fromUri(
    File(Platform.resolvedExecutable).parent.uri
        .resolve('morrow-document-page.exe'),
  );
  return readPageWith(helper, path, index);
}

Future<({int pages, String text, Uint8List bytes})> readPageWith(
  File helper,
  String path,
  int index,
) async {
  if (!Platform.isWindows || !await helper.exists()) {
    throw const FormatException('The Windows PDF reader is unavailable');
  }
  final process = await Process.start(helper.path, [
    File.fromUri(File(path).absolute.uri).path,
    index.toString(),
  ]);
  final output = BytesBuilder(copy: false);
  final buffers = Future.wait([
    process.stdout.forEach(output.add),
    process.stderr.drain<void>(),
  ]);
  try {
    final code = await process.exitCode.timeout(const Duration(seconds: 45));
    await buffers;
    if (code != 0) {
      throw const FormatException(
        'PDF page unavailable, encrypted or unreadable',
      );
    }
    final data = output.takeBytes(), a = dataIndex(data, 0);
    final b = dataIndex(data, a + 1);
    final pages = int.parse(ascii.decode(data.sublist(0, a)));
    final textBytes = int.parse(ascii.decode(data.sublist(a + 1, b)));
    final start = b + 1 + textBytes;
    if (pages <= index || start < b + 1 || start >= data.length) {
      throw const FormatException('Invalid PDF page result');
    }
    return (
      pages: pages,
      text: utf8.decode(data.sublist(b + 1, start)),
      bytes: Uint8List.sublistView(data, start),
    );
  } on TimeoutException {
    process.kill();
    await buffers;
    throw const FormatException('PDF page rendering timed out');
  }
}

int dataIndex(Uint8List bytes, int start) {
  final n = bytes.indexOf(10, start);
  if (n < start || n - start > 12) {
    throw const FormatException('Invalid PDF reader output');
  }
  return n;
}
