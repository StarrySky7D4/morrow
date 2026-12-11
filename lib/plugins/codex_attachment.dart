import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as imaging;
import 'package:xml/xml.dart';

import '../attachments/attachment.dart';
import '../media/texture_repository.dart';
import 'codex_pdf_stub.dart'
    if (dart.library.io) 'codex_pdf_native.dart'
    as pdf;

class CodexAttachmentDocument {
  const CodexAttachmentDocument({this.text = '', this.image, this.pages});
  final String text;
  final String? image;
  final int? pages;
}

const _office = {
  'docx',
  'docm',
  'pptx',
  'pptm',
  'xlsx',
  'xlsm',
  'odt',
  'ods',
  'odp',
};
const _images = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'tif', 'tiff'};

Future<CodexAttachmentDocument> readCodexAttachment(
  IdeaAttachment asset,
  int offset,
  int imageBudget,
) async {
  if (!asset.source.local) {
    throw const FormatException('Only imported card attachments can be read');
  }
  if (asset.byteLength > BigInt.from(IdeaAttachment.maxSize)) {
    throw const FormatException('Attachment exceeds the local import limit');
  }
  if (asset.extension == 'pdf') {
    final page = await pdf.readPage(
      asset.source.location,
      offset,
      expectedBytes: asset.byteLength.toInt(),
    );
    return CodexAttachmentDocument(
      text: page.text,
      pages: page.pages,
      image: await compute(_imageUrl, (page.bytes, imageBudget)),
    );
  }
  if (const {
    'mp4',
    'mov',
    'mkv',
    'webm',
    'mp3',
    'wav',
    'flac',
    'ogg',
    'exe',
    'dll',
    'zip',
    'doc',
    'xls',
    'ppt',
  }.contains(asset.extension)) {
    throw const FormatException(
      'Use text, an image, PDF or an Open XML/ODF document for this attachment',
    );
  }
  final resolved = await TextureRepository.resolve(asset.source);
  try {
    final data = resolved.bytes;
    if (data == null || BigInt.from(data.length) != asset.byteLength) {
      throw const FormatException('Attachment data is unavailable or changed');
    }
    if (_images.contains(asset.extension)) {
      return CodexAttachmentDocument(
        image: await compute(_imageUrl, (data, imageBudget)),
      );
    }
    final content = await compute(_documentText, (data, asset.extension));
    return CodexAttachmentDocument(text: content);
  } finally {
    resolved.release?.call();
  }
}

String _imageUrl((Uint8List, int) input) {
  final (bytes, budget) = input;
  final decoder = imaging.findDecoderForData(bytes);
  final info = decoder?.startDecode(bytes);
  if (info == null || info.width * info.height > 48000000) {
    throw const FormatException(
      'Image dimensions could not be read or exceed the decoder limit',
    );
  }
  final mime = switch (decoder) {
    imaging.PngDecoder() => 'image/png',
    imaging.JpegDecoder() => 'image/jpeg',
    imaging.WebPDecoder() => 'image/webp',
    _ => null,
  };
  if (mime != null &&
      bytes.length <= budget &&
      info.width <= 2048 &&
      info.height <= 2048) {
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }
  var frame = decoder!.decodeFrame(0);
  if (frame == null) throw const FormatException('Could not decode this image');
  var width = frame.width, height = frame.height;
  final scale = (1600 / (width > height ? width : height)).clamp(0.0, 1.0);
  width = (width * scale).round().clamp(1, width);
  height = (height * scale).round().clamp(1, height);
  while (true) {
    final preview = imaging.copyResize(frame, width: width, height: height);
    final encoded = imaging.encodeJpg(preview, quality: 82);
    if (encoded.length <= budget) {
      return 'data:image/jpeg;base64,${base64Encode(encoded)}';
    }
    if (width == 1 && height == 1) {
      throw const FormatException('Image exceeds the connection budget');
    }
    width = (width * .72).floor().clamp(1, width);
    height = (height * .72).floor().clamp(1, height);
  }
}

String _decodeText(Uint8List data) {
  if (data.length >= 2 &&
      ((data[0] == 255 && data[1] == 254) ||
          (data[0] == 254 && data[1] == 255))) {
    if (data.length.isOdd) {
      throw const FormatException('Invalid UTF-16 attachment');
    }
    final view = ByteData.sublistView(data);
    final order = data[0] == 255 ? Endian.little : Endian.big;
    return String.fromCharCodes([
      for (var n = 2; n < data.length; n += 2) view.getUint16(n, order),
    ]);
  }
  final value = utf8.decode(data);
  if (value.contains('\x00')) {
    throw const FormatException('Unsupported binary attachment');
  }
  return value;
}

String _documentText((Uint8List, String) input) {
  final (data, ext) = input;
  if (!_office.contains(ext)) return _decodeText(data);
  final zip = ZipDecoder().decodeBytes(data);
  var remaining = 64 * 1024 * 1024;
  XmlDocument doc(ArchiveFile f) {
    if (f.size < 0 || f.size > remaining) {
      throw const FormatException('Expanded document is too large');
    }
    remaining -= f.size;
    return XmlDocument.parse(_decodeText(f.content));
  }

  Iterable<XmlElement> nodes(XmlNode n, String name) =>
      n.descendants.whereType<XmlElement>().where((e) => e.name.local == name);
  String runs(XmlElement e) => nodes(e, 't').map((n) => n.innerText).join();
  if (ext.startsWith('od')) {
    final f = zip.findFile('content.xml');
    if (f == null) throw const FormatException('Missing OpenDocument content');
    return nodes(doc(f), 'p').map((e) => e.innerText).join('\n');
  }
  if (ext.startsWith('doc')) {
    final f = zip.findFile('word/document.xml');
    if (f == null) throw const FormatException('Missing Word document');
    return nodes(doc(f), 'p').map(runs).join('\n');
  }
  List<ArchiveFile> numbered(RegExp pattern) {
    int index(ArchiveFile f) =>
        int.parse(pattern.firstMatch(f.name)!.group(1)!);
    return zip.files.where((f) => pattern.hasMatch(f.name)).toList()
      ..sort((a, b) => index(a).compareTo(index(b)));
  }

  final result = StringBuffer();
  if (ext.startsWith('ppt')) {
    for (final f in numbered(RegExp(r'^ppt/slides/slide(\d+)\.xml$'))) {
      result.writeln(f.name.split('/').last);
      for (final p in nodes(doc(f), 'p')) {
        result.writeln(runs(p));
      }
    }
  } else {
    final sharedFile = zip.findFile('xl/sharedStrings.xml');
    final strings = sharedFile == null
        ? <String>[]
        : nodes(doc(sharedFile), 'si').map(runs).toList();
    for (final f in numbered(RegExp(r'^xl/worksheets/sheet(\d+)\.xml$'))) {
      result.writeln(f.name.split('/').last);
      for (final row in nodes(doc(f), 'row')) {
        final cells = <String>[];
        for (final c in nodes(row, 'c')) {
          var value = nodes(c, 'v').firstOrNull?.innerText ?? runs(c);
          if (c.getAttribute('t') == 's') {
            final index = int.tryParse(value);
            if (index == null || index < 0 || index >= strings.length) {
              throw const FormatException('Invalid shared string');
            }
            value = strings[index];
          }
          cells.add('${c.getAttribute("r") ?? ""} $value'.trim());
        }
        result.writeln(cells.join('\t'));
      }
    }
  }
  return result.toString();
}
