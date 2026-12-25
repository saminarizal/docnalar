import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:docnalar/features/document/data/document_exporter.dart';
import 'package:docnalar/features/document/data/document_opener.dart';
import 'package:docnalar/features/document/domain/document_source.dart';
import 'package:docnalar/features/document/domain/redaction.dart';
import 'package:docnalar/features/watermark/domain/watermark_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

/// Red pages, so black can only come from redaction.
Uint8List redPng() => img.encodePng(
    img.fill(img.Image(width: 400, height: 600), color: img.ColorRgb8(255, 0, 0)));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const opener = DocumentOpener();
  const exporter = DocumentExporter(longEdge: 600);

  test('redaction replaces the pixels and leaves the rest readable', () async {
    final source = await opener.open(redPng());
    final page = img.decodeJpg(await exporter.flattenPage(
      source,
      0,
      lines: const [],
      style: const WatermarkStyle(),
      redactions: const [Redaction(.25, .25, .75, .5)],
    ))!;
    expect(page.width, 400);
    expect(page.getPixel(200, 220).r, lessThan(12));
    expect(page.getPixel(200, 450).r, greaterThan(240));
  });

  test('watermark changes the page without darkening it to unreadable',
      () async {
    final white = img.encodePng(img.fill(img.Image(width: 400, height: 600),
        color: img.ColorRgb8(255, 255, 255)));
    final source = await opener.open(white);
    final page = img.decodeJpg(await exporter.flattenPage(
      source,
      0,
      lines: const ['KHUSUS UNTUK LAMARAN PEKERJAAN', 'PT CONTOH'],
      style: const WatermarkStyle(),
      redactions: const [],
    ))!;
    var darkest = 255.0;
    for (final p in page) {
      final l = img.getLuminance(p).toDouble();
      if (l < darkest) darkest = l;
    }
    expect(darkest, lessThan(250));
    expect(darkest, greaterThan(110));
  });

  test('every page is exported and progress is reported', () async {
    final progress = <int>[];
    final pdf = await exporter.exportPdf(
      _Pages(3),
      lines: const ['A'],
      style: const WatermarkStyle(),
      onProgress: (done, _) => progress.add(done),
    );
    expect(DocumentOpener.isPdf(pdf), isTrue);
    expect(progress, [1, 2, 3]);
  });

  test('text of a source PDF does not survive the export', () async {
    await pdfrxInitialize();
    final original = pw.Document(compress: false)
      ..addPage(pw.Page(build: (_) => pw.Text('RAHASIA3171')))
      ..addPage(pw.Page(build: (_) => pw.Text('HALAMAN DUA')));
    final source = await opener.open(await original.save());
    expect(source.pageCount, 2);
    final result = await exporter.exportPdf(source,
        lines: const ['A'], style: const WatermarkStyle());
    final reopened = await PdfDocument.openData(result);
    expect(reopened.pages, hasLength(2));
    for (final page in reopened.pages) {
      expect((await page.loadText())?.fullText.trim() ?? '', isEmpty);
    }
    expect(latin1.decode(result), isNot(contains('RAHASIA3171')));
    await reopened.dispose();
    await source.dispose();
  });

  test('unsupported and empty files give a readable message', () async {
    for (final bytes in [Uint8List(0), Uint8List.fromList(utf8.encode('halo'))]) {
      await expectLater(opener.open(bytes), throwsA(isA<DocumentException>()));
    }
  });
}

class _Pages implements DocumentSource {
  _Pages(this.pageCount);

  @override
  final int pageCount;

  @override
  ui.Size pageSize(int index) => const ui.Size(400, 600);

  @override
  Future<ui.Image> renderPage(int index, {required int longEdge}) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
    return recorder.endRecording().toImage(100, 150);
  }

  @override
  Future<void> dispose() async {}
}
