import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:docnalar/core/files/file_gateway.dart';
import 'package:docnalar/features/document/data/document_opener.dart';
import 'package:docnalar/features/document/domain/document_source.dart';
import 'package:docnalar/features/tools/data/document_compressor.dart';
import 'package:docnalar/features/tools/data/pdf_to_word_converter.dart';
import 'package:docnalar/features/tools/domain/compression_plan.dart';
import 'package:docnalar/features/tools/domain/text_layout.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

/// Camera-like picture: smooth shading with sensor noise, barely packed.
img.Image photo(int width, int height, {int seed = 1}) {
  final random = Random(seed);
  final picture = img.Image(width: width, height: height);
  for (final p in picture) {
    final base = 90 + 110 * p.x / width + 30 * sin(p.y / 60);
    final n = random.nextInt(16);
    p.setRgb((base + n).clamp(0, 255), (base * .9 + n).clamp(0, 255),
        (base * .8 + n).clamp(0, 255));
  }
  return picture;
}

/// Word laid out with a fixed character width.
List<PlacedChar> word(String s, double x, double y, {double size = 10}) => [
      for (var i = 0; i < s.length; i++)
        PlacedChar(s[i], x + i * size * .5, y, x + (i + 1) * size * .5, y + size),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(pdfrxInitialize);
  const opener = DocumentOpener();
  const compressor = DocumentCompressor();

  group('compress', () {
    test('a photo of tens of MB fits in 300 KB', () async {
      final original =
          img.encodePng(photo(3000, 4000), level: 0); // about 36 MB
      expect(original.length, greaterThan(30 * 1024 * 1024));
      final source = await opener.open(original);
      final result = await compressor.compress(source,
          original: original, isPdf: false, targetBytes: 300 * 1024);
      expect(result.reachedTarget, isTrue);
      expect(result.bytes.length, lessThanOrEqualTo(300 * 1024));
      expect(img.decodeJpg(result.bytes)!.height, greaterThanOrEqualTo(1000));
    });

    test('a scanned PDF of several MB fits in 500 KB with all its pages',
        () async {
      final pdf = pw.Document();
      for (var i = 0; i < 5; i++) {
        final jpeg = img.encodeJpg(photo(1700, 2400, seed: i), quality: 98);
        pdf.addPage(pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(pw.MemoryImage(jpeg))));
      }
      final original = await pdf.save();
      expect(original.length, greaterThan(3 * 1024 * 1024));
      final source = await opener.open(original);
      final result = await compressor.compress(source,
          original: original, isPdf: true, targetBytes: 500 * 1024);
      expect(result.bytes.length, lessThanOrEqualTo(500 * 1024));
      final reopened = await PdfDocument.openData(result.bytes);
      expect(reopened.pages, hasLength(5));
      await reopened.dispose();
      await source.dispose();
    });

    test('an impossible target gives the smallest readable file, and says so',
        () async {
      final original = img.encodePng(photo(1500, 2000), level: 0);
      final source = await opener.open(original);
      final result = await compressor.compress(source,
          original: original, isPdf: false, targetBytes: 5 * 1024);
      expect(result.reachedTarget, isFalse);
      expect(result.bytes.length, lessThan(original.length));
    });

    test('a small file is returned untouched', () async {
      final original = img.encodePng(photo(60, 60));
      final result = await compressor.compress(await opener.open(original),
          original: original, isPdf: false, targetBytes: 200 * 1024);
      expect(result.unchanged, isTrue);
      expect(result.bytes, same(original));
    });

    test('samples cover the first and last page', () {
      expect(samplePages(3), [0, 1, 2]);
      expect(samplePages(200), [0, 66, 133, 199]);
    });
  });

  group('layout', () {
    test('wrapped lines become one paragraph, a gap starts another', () {
      final layout = layoutPage([
        ...word('Kalimat pertama yang panjang doku-', 50, 100),
        ...word('men berlanjut sampai selesai.', 50, 112),
        ...word('Paragraf kedua.', 50, 150),
      ], 300);
      expect(layout.blocks.map((b) => b.text), [
        'Kalimat pertama yang panjang dokumen berlanjut sampai selesai.',
        'Paragraf kedua.',
      ]);
    });

    test('titles, columns and list items are kept apart', () {
      final layout = layoutPage([
        ...word('JUDUL', 125, 40, size: 20),
        ...word('Baris isi biasa sepanjang halaman ini', 50, 100),
        ...word('1. Butir pertama yang cukup panjang ya', 50, 112),
        ...word('2. Butir kedua', 50, 124),
        ...word('Nama', 50, 160),
        ...word('Budi', 150, 160),
      ], 300);
      expect(layout.blocks, hasLength(5));
      expect(layout.blocks.first.isHeading, isTrue);
      expect(layout.blocks.first.align, BlockAlign.center);
      expect(layout.blocks[1].isHeading, isFalse);
      expect(layout.blocks.last.text, 'Nama\tBudi');
    });
  });

  group('PDF to Word', () {
    test('text stays editable and a scan becomes a picture', () async {
      final pdf = pw.Document()
        ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Surat Keterangan', style: const pw.TextStyle(fontSize: 24)),
                pw.SizedBox(height: 20),
                pw.Text(
                    'Dokumen ini menerangkan bahwa data A & B <benar> adanya. ' *
                        4,
                    style: const pw.TextStyle(fontSize: 12)),
              ]),
        ))
        ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) =>
              pw.Image(pw.MemoryImage(img.encodeJpg(photo(400, 560)))),
        ));
      final result =
          await const PdfToWordConverter().convert(await pdf.save());
      expect(result.pages, 2);
      expect(result.pictures, 1);

      final zip = ZipDecoder().decodeBytes(result.bytes);
      final xml = utf8.decode(zip.findFile('word/document.xml')!.readBytes()!);
      // ignore: avoid_print
      print('sizes: ${RegExp(r'w:sz w:val="(\d+)"').allMatches(xml).map((m) => m[1]).toList()}');
      expect(xml, contains('Surat Keterangan'));
      expect(xml, contains('A &amp; B &lt;benar&gt;'));
      expect(xml, contains('Heading1'));
      expect(RegExp('<w:p>').allMatches(xml), hasLength(3));
      expect(zip.findFile('word/media/page1.jpg'), isNotNull);
      final sizes = [
        for (final m in RegExp(r'w:sz w:val="(\d+)"').allMatches(xml))
          int.parse(m[1]!) / 2,
      ];
      expect(sizes.first, closeTo(24, 3));
      expect(sizes[1], closeTo(12, 2));

      // CI opens this file with LibreOffice.
      final folder = Platform.environment['DOCNALAR_SAMPLES'];
      if (folder != null) {
        File('$folder/contoh.docx').writeAsBytesSync(result.bytes);
      }
    });

    test('images are refused with a readable message', () async {
      await expectLater(
          const PdfToWordConverter().convert(Uint8List.fromList([1, 2, 3])),
          throwsA(isA<DocumentException>()));
    });
  });

  test('export names carry the right extension', () {
    expect(exportFileName('Laporan 2026.pdf', 'Word', extension: 'docx'),
        'Laporan 2026 - Word.docx');
  });
}
