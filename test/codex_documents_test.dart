import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:morrow_studio/attachments/attachment.dart';
import 'package:morrow_studio/media/texture_source.dart';
import 'package:morrow_studio/plugins/codex_assist.dart';
import 'package:morrow_studio/plugins/codex_pdf_native.dart' as pdf;
import 'package:morrow_studio/plugins/codex_reference.dart';
import 'package:morrow_studio/plugins/codex_sessions.dart';

import 'external_plugin_native_test.dart' show removeTestDirectory;

Uint8List office(Map<String, String> xml) {
  final zip = Archive();
  for (final e in xml.entries) {
    zip.addFile(ArchiveFile.bytes(e.key, utf8.encode(e.value)));
  }
  return ZipEncoder().encodeBytes(zip);
}

Uint8List samplePdf() {
  final out = StringBuffer('%PDF-1.4\n');
  final marks = <int>[0];
  void obj(String data) {
    marks.add(out.length);
    out.write('${marks.length - 1} 0 obj\n$data\nendobj\n');
  }

  obj('<< /Type /Catalog /Pages 2 0 R >>');
  obj('<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>');
  for (final no in [5, 6]) {
    obj(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 600 350] /Contents $no 0 R /Resources << /Font << /F1 7 0 R >> >> >>',
    );
  }
  for (final word in ['OAK RIDGE', 'MORROW GREEN LANTERN']) {
    final s = 'BT /F1 28 Tf 45 170 Td ($word) Tj ET\n';
    obj('<< /Length ${s.length} >>\nstream\n${s}endstream');
  }
  obj('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
  final start = out.length;
  out.write('xref\n0 ${marks.length}\n0000000000 65535 f \n');
  for (final mark in marks.skip(1)) {
    out.write('${mark.toString().padLeft(10, "0")} 00000 n \n');
  }
  out.write(
    'trailer\n<< /Size ${marks.length} /Root 1 0 R >>\nstartxref\n$start\n%%EOF',
  );
  return ascii.encode(out.toString());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('attached text, Office, ODF and images are retrieved only through the linked card', () async {
    final root = await Directory.systemTemp.createTemp(
      'morrow-external-reader-fixture-',
    );
    try {
      final assets = <IdeaAttachment>[];
      Future<void> add(String name, List<int> data) async {
        final f = File.fromUri(root.uri.resolve(name));
        await f.writeAsBytes(data);
        assets.add(
          IdeaAttachment(
            source: TextureSource(
              location: f.path,
              name: name,
              kind: TextureKind.file,
              local: true,
            ),
            size: data.length,
          ),
        );
      }

      final big = '${'林😀' * 2100} END-TEXT';
      await add('memo.md', utf8.encode(big));
      await add(
        'word.docx',
        office({
          'word/document.xml': '<document><p><r><t>WORD</t></r><r><t>-SECRET</t></r></p></document>',
        }),
      );
      await add(
        'table.xlsx',
        office({
          'xl/sharedStrings.xml': '<sst><si><t>CELL-CUE</t></si></sst>',
          'xl/worksheets/sheet1.xml':
              '<worksheet><row><c r="C2" t="s"><v>0</v></c></row></worksheet>',
        }),
      );
      await add(
        'slides.pptx',
        office({
          'ppt/slides/slide2.xml': '<sld><p><t>SLIDE-TWO</t></p></sld>',
          'ppt/slides/slide1.xml': '<sld><p><t>SLIDE-ONE</t></p></sld>',
        }),
      );
      await add(
        'brief.odt',
        office({'content.xml': '<document><p>ODF-NOTE</p></document>'}),
      );
      final drawing = image.Image(width: 32, height: 24);
      image.fill(drawing, color: image.ColorRgb8(10, 230, 30));
      await add('map.png', image.encodePng(drawing));
      await add('wide.txt', [255, 254, 0x57, 0, 0xCF, 0x7A]);
      final b = CodexSessions(root.path);
      await b.ready();
      final s = b.current!;
      b.attach(s, 'a', 'Reference');
      final q = '${'a😀' * 51000} END-QUESTION';
      final turn = await b.begin(s, q, 'codex.assist.ask');
      var title = 'Reference';
      final reader = CodexReferenceReader(s, turn, (id) {
        expect(id, 'a');
        return CodexCardSource(
          id,
          title,
          'Body',
          'note',
          '',
          BigInt.one,
          [],
          attachments: assets,
        );
      });
      expect(jsonEncode(reader.links), isNot(contains('memo.md')));
      final card = reader.read({'ref': 'card:1', 'offset': 0});
      expect(card, contains('card:1/attachment:6'));
      expect(card, isNot(contains(root.path.replaceAll(r'\', r'\\'))));
      Future<String> readText(int i, [int offset = 0]) async =>
          jsonDecode(
                (await reader.resolve({
                  'ref': 'card:1/attachment:$i',
                  'offset': offset,
                })).text,
              )['text']
              as String;
      expect(await readText(1, 4200), ' END-TEXT');
      expect(await readText(2), 'WORD-SECRET');
      expect(await readText(3), contains('C2 CELL-CUE'));
      expect(await readText(4), contains('SLIDE-ONE\nslide2.xml\nSLIDE-TWO'));
      expect(await readText(5), 'ODF-NOTE');
      expect(await readText(7), startsWith('W'));
      final pic = await reader.resolve({
        'ref': 'card:1/attachment:6',
        'offset': 0,
      });
      expect(pic.image, startsWith('data:image/png;base64,'));
      expect(
        image
            .decodePng(base64Decode(pic.image!.split(',').last))!
            .getPixel(1, 1)
            .g,
        230,
      );
      expect(
        reader.read({'ref': 'question', 'offset': 102000}),
        contains('END-QUESTION'),
      );
      expect(
        (await reader.resolve({'ref': 'card:2/attachment:1', 'offset': 0}))
            .text,
        contains('error'),
      );
      expect(
        (await reader.resolve({
          'ref': 'card:1/attachment:../secret',
          'offset': 0,
        })).text,
        contains('error'),
      );
      title = 'Changed';
      expect(
        (await reader.resolve({'ref': 'card:1/attachment:1', 'offset': 0}))
            .text,
        contains('error'),
      );
      b.dispose();
    } finally {
      await removeTestDirectory(root);
    }
  });
  test(
    'Windows PDF reader opens both pages and returns actual page pixels',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'morrow-external-pdf-fixture-',
      );
      try {
        final file = File.fromUri(root.uri.resolve('trail.pdf'));
        await file.writeAsBytes(samplePdf());
        final helper = File(Platform.environment['MORROW_TEST_PDF_HELPER']!);
        final first = await pdf.readPageWith(helper, file.path, 0),
            second = await pdf.readPageWith(helper, file.path, 1);
        expect(first.pages, 2);
        expect(second.pages, 2);
        expect(image.decodePng(first.bytes)!.width, greaterThan(800));
        expect(first.bytes, isNot(orderedEquals(second.bytes)));
        await expectLater(
          pdf.readPageWith(helper, file.path, 2),
          throwsFormatException,
        );
      } finally {
        await removeTestDirectory(root);
      }
    },
    skip:
        !Platform.isWindows ||
        Platform.environment['MORROW_TEST_PDF_HELPER'] == null,
  );
}
