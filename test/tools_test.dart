import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:docnalar/core/files/file_gateway.dart';
import 'package:docnalar/features/document/data/document_exporter.dart';
import 'package:docnalar/features/document/data/document_opener.dart';
import 'package:docnalar/features/document/data/pdf_forms.dart';
import 'package:docnalar/features/document/data/pdf_links.dart';
import 'package:docnalar/features/document/domain/document_source.dart';
import 'package:docnalar/features/tools/data/document_compressor.dart';
import 'package:docnalar/features/tools/data/docx_writer.dart';
import 'package:docnalar/features/tools/data/office_to_pdf.dart';
import 'package:docnalar/features/tools/data/pdf_editor.dart';
import 'package:docnalar/features/tools/data/pdf_text_reader.dart';
import 'package:docnalar/features/tools/data/pdf_tools.dart';
import 'package:docnalar/features/tools/data/pptx_writer.dart';
import 'package:docnalar/features/tools/data/xlsx_to_pdf.dart';
import 'package:docnalar/features/tools/data/xlsx_writer.dart';
import 'package:docnalar/features/tools/domain/compression_plan.dart';
import 'package:docnalar/features/tools/domain/page_ranges.dart';
import 'package:docnalar/features/tools/domain/text_grid.dart';
import 'package:docnalar/features/tools/domain/text_layout.dart';
import 'package:docnalar/features/watermark/domain/watermark_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' show PdfColors, PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';
import 'package:xml/xml.dart' show XmlDocument;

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

String part(Uint8List file, String name) => utf8.decode(
    ZipDecoder().decodeBytes(file).findFile(name)!.readBytes()!);

/// Text of every page.
Future<List<String>> texts(Uint8List pdf) async {
  final doc = await PdfDocument.openData(pdf);
  final out = [
    for (final p in doc.pages) (await p.loadStructuredText()).fullText,
  ];
  await doc.dispose();
  return out;
}

/// CI opens these files with other programs.
void sample(String name, Uint8List bytes) {
  final folder = Platform.environment['DOCNALAR_SAMPLES'];
  if (folder != null) File('$folder/$name').writeAsBytesSync(bytes);
}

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

    test('the offered sizes are close to what the file becomes', () async {
      final pdf = pw.Document();
      for (var i = 0; i < 7; i++) {
        final jpeg = img.encodeJpg(photo(1700, 2400, seed: i), quality: 98);
        pdf.addPage(pw.Page(
            pageFormat: PdfPageFormat.a4,
            margin: pw.EdgeInsets.zero,
            build: (_) => pw.Image(pw.MemoryImage(jpeg))));
      }
      final original = await pdf.save();
      final source = await opener.open(original);
      final plan =
          await compressor.measure(source, original: original, isPdf: true);
      expect(plan.exact, isFalse);
      expect(plan.recommended!.level, 2);
      final sizes = [for (final o in plan.options) o.bytes];
      final sorted = [...sizes]..sort((a, b) => b.compareTo(a));
      expect(sizes, sorted);
      for (final o in [plan.recommended!, plan.options.last]) {
        final result = await compressor.compressAt(source,
            original: original, isPdf: true, level: o.level);
        expect(result.bytes.length, closeTo(o.bytes, o.bytes * .1));
      }
      await source.dispose();
    });

    test('advice: balanced first, smaller only when needed, else none', () {
      CompressionPlan plan(int original) => CompressionPlan(original, const [
            SizeOption(0, 900),
            SizeOption(2, 500),
            SizeOption(5, 250),
            SizeOption(8, 100),
          ], exact: true);
      expect(plan(5000).recommended!.level, 2);
      expect(plan(5000).options, hasLength(4));
      expect(plan(400).recommended!.level, 5);
      expect(plan(100).recommended, isNull);
      expect(plan(5000).canReach(100), isTrue);
      expect(plan(5000).canReach(99), isFalse);
      expect(plan(5000).savedPercent(const SizeOption(2, 500)), 90);
    });

    test('links keep working, also on turned and shifted pages', () async {
      final original = File('test/fixtures/tautan.pdf').readAsBytesSync();
      final before = await readLinks(original);
      expect([for (final p in before) p.length], [3, 1]);
      final source = await opener.open(original);
      final plan =
          await compressor.measure(source, original: original, isPdf: true);
      final byLevel = await compressor.compressAt(source,
          original: original, isPdf: true, level: plan.recommended!.level);
      final bySize = await compressor.compress(source,
          original: original, isPdf: true, targetBytes: original.length ~/ 2);
      final watermarked = await const DocumentExporter()
          .exportPdf(source, lines: const ['x'], style: const WatermarkStyle());
      await source.dispose();
      for (final file in [byLevel.bytes, bySize.bytes]) {
        final after = await readLinks(file);
        for (final (i, page) in before.indexed) {
          expect(after[i], hasLength(page.length));
          for (final (k, l) in page.indexed) {
            expect(after[i][k].address, l.address);
            expect(after[i][k].page, l.page);
            expect(after[i][k].left, closeTo(l.left, 1));
            expect(after[i][k].top, closeTo(l.top, 1));
            expect(after[i][k].right, closeTo(l.right, 1));
            expect(after[i][k].bottom, closeTo(l.bottom, 1));
          }
        }
      }
      // A redacted copy must not carry addresses of the original.
      expect((await readLinks(watermarked)).expand((p) => p), isEmpty);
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

  group('from PDF', () {
    late Uint8List pdf;
    setUpAll(() async {
      pw.Widget cell(String t) => pw.SizedBox(width: 120, child: pw.Text(t));
      final doc = pw.Document()
        ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Surat Keterangan',
                    style: const pw.TextStyle(fontSize: 24)),
                pw.SizedBox(height: 20),
                pw.Text(
                    'Dokumen ini menerangkan bahwa data A & B <benar> adanya. ' *
                        4,
                    style: const pw.TextStyle(fontSize: 12)),
                pw.SizedBox(height: 30),
                for (final row in [
                  ['Nama', 'NIK', 'Jumlah'],
                  ['Budi', '3171000000000001', '25'],
                  ['Sari', '0812', '7'],
                ])
                  pw.Row(children: row.map(cell).toList()),
              ]),
        ))
        ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) =>
              pw.Image(pw.MemoryImage(img.encodeJpg(photo(400, 560)))),
        ));
      pdf = await doc.save();
    });

    test('Word: text stays editable and a scan becomes a picture', () async {
      final pages = await readPages(pdf);
      expect(pages.map((p) => p.isPicture), [false, true]);
      final docx = buildDocx([
        DocxPage.text(pages[0].width, pages[0].height, pages[0].layout()),
        DocxPage.picture(pages[1].width, pages[1].height, pages[1].jpeg!),
      ]);
      final xml = part(docx, 'word/document.xml');
      expect(xml, contains('Surat Keterangan'));
      expect(xml, contains('A &amp; B &lt;benar&gt;'));
      expect(xml, contains('Heading1'));
      final sizes = [
        for (final m in RegExp(r'w:sz w:val="(\d+)"').allMatches(xml))
          int.parse(m[1]!) / 2,
      ];
      expect(sizes.first, closeTo(24, 1.5));
      expect(sizes[1], closeTo(12, 1));
      sample('contoh-word.docx', docx);
    });

    test('a certificate keeps its frame, colours, places and bold type',
        () async {
      final doc = pw.Document()
        ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.all(24),
          build: (_) => pw.Container(
            decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.red800, width: 3)),
            child: pw.Stack(children: [
              pw.Positioned(
                  left: 30,
                  bottom: 40,
                  child: pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: 'https://example.com/contoh',
                      width: 70,
                      height: 70)),
              pw.Positioned(
                  right: 40,
                  bottom: 40,
                  child: pw.Text('Ketua Panitia\nLembaga Contoh')),
              pw.Center(
                child: pw.Column(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Text('SERTIFIKAT CONTOH',
                          style: pw.TextStyle(
                              fontSize: 36,
                              color: PdfColors.red800,
                              fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 30),
                      pw.Text('diberikan kepada'),
                      pw.SizedBox(height: 12),
                      pw.Text('Nama Contoh',
                          style: pw.TextStyle(
                              fontSize: 24, fontWeight: pw.FontWeight.bold)),
                    ]),
              ),
              pw.Positioned(
                  left: 300,
                  top: 200,
                  child: pw.Transform.rotate(
                      angle: .5,
                      child: pw.Text('SALINAN',
                          style: const pw.TextStyle(
                              fontSize: 60, color: PdfColors.grey300)))),
            ]),
          ),
        ));
      final page = (await readPages(await doc.save())).single;
      expect(page.isDesigned, isTrue);
      // The frame spans the page and is drawn without any of the text.
      expect(page.art!.width, closeTo(842 - 48, 4));
      final boxes = page.boxes();
      final texts = [for (final b in boxes) b.text];
      expect(texts, contains('SERTIFIKAT CONTOH'));
      expect(texts, isNot(contains(contains('SALINAN'))));
      final title = boxes.firstWhere((b) => b.text.startsWith('SERT'));
      expect(title.lines.single.style!.color, 'C62828');
      expect(title.lines.single.style!.bold, isTrue);
      expect(title.lines.single.style!.size, closeTo(36, .5));
      expect(title.align, BlockAlign.center);
      expect(boxes.firstWhere((b) => b.text.contains('kepada')).lines.single.style!.bold,
          isFalse);
      final docx = buildDocx(
          [DocxPage.placed(page.width, page.height, boxes, art: page.art)]);
      final xml = part(docx, 'word/document.xml');
      expect(xml, contains('behindDoc="1"'));
      expect('<wps:txbx>'.allMatches(xml), hasLength(boxes.length));
      XmlDocument.parse(xml);
      sample('contoh-sertifikat.docx', docx);
      sample('contoh-sertifikat.pptx', buildPptx([
        PptxSlide(page.width, page.height, blocks: boxes, art: page.art),
      ]));
      sample('contoh-sertifikat-asli.pdf', await doc.save());
    });

    test('type drawn as shapes by Chrome: bold, colour and ligatures', () async {
      final page = (await readPages(
              File('test/fixtures/chrome-type3.pdf').readAsBytesSync()))
          .single;
      expect(page.isDesigned, isTrue);
      final look = {
        for (final b in page.boxes()) b.text: b.lines.single.style!,
      };
      expect(look.keys, contains('Certified Contoh Professional (CCP)'));
      expect(look['LEMBAGA CONTOH']!.bold, isTrue);
      expect(look['LEMBAGA CONTOH']!.color, 'BF0012');
      expect(look['LEMBAGA CONTOH']!.size, closeTo(31.5, .5));
      expect(look['Nama Contoh']!.bold, isTrue);
      expect(look['Dengan ini menerangkan bahwa']!.bold, isFalse);
      sample('contoh-chrome.docx', buildDocx([
        DocxPage.placed(page.width, page.height, page.boxes(), art: page.art),
      ]));
    });

    test('a letter flows, with its letterhead and colours', () async {
      final line = pw.TextStyle(fontSize: 11, lineSpacing: 2);
      final doc = pw.Document()
        ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(56),
          build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(children: [
                  pw.Container(width: 40, height: 40, color: PdfColors.blue900),
                  pw.SizedBox(width: 12),
                  pw.Text('PT Contoh Indonesia',
                      style: pw.TextStyle(
                          fontSize: 16,
                          color: PdfColors.blue900,
                          fontWeight: pw.FontWeight.bold)),
                ]),
                pw.Divider(color: PdfColors.blue900),
                pw.SizedBox(height: 20),
                pw.Text('Nomor: 001/CONTOH/2026', style: line),
                pw.SizedBox(height: 16),
                for (var i = 0; i < 5; i++) ...[
                  pw.Text(
                      'Paragraf ${i + 1} dari surat contoh ini cukup panjang untuk mengisi beberapa baris. ' * 5,
                      textAlign: pw.TextAlign.justify,
                      style: line),
                  pw.SizedBox(height: 10),
                ],
                pw.SizedBox(height: 40),
                pw.Text('Hormat kami,', style: line),
                pw.SizedBox(height: 50),
                pw.Text('Nama Contoh', style: line),
              ]),
        ));
      final page = (await readPages(await doc.save())).single;
      expect(page.isDesigned, isFalse);
      final layout = page.layout();
      final long = layout.blocks.where((b) => b.text.startsWith('Paragraf'));
      expect(long, hasLength(5));
      expect(long.first.align, BlockAlign.justify);
      final docx = buildDocx(
          [DocxPage.text(page.width, page.height, layout, art: page.art)]);
      final xml = part(docx, 'word/document.xml');
      expect(xml, contains('0D47A1'));
      expect(xml, contains('behindDoc="1"'));
      XmlDocument.parse(xml);
      sample('contoh-surat.docx', docx);
      sample('contoh-surat-asli.pdf', await doc.save());
    });

    test('PowerPoint: one slide per page with text boxes', () async {
      final pages = await readPages(pdf);
      final pptx = buildPptx([
        for (final p in pages)
          PptxSlide(p.width, p.height,
              blocks: p.isPicture ? const [] : p.boxes(),
              jpeg: p.jpeg,
              art: p.art),
      ]);
      expect(part(pptx, 'ppt/slides/slide1.xml'), contains('Surat Keterangan'));
      expect(part(pptx, 'ppt/slides/slide2.xml'), contains('<p:pic>'));
      sample('contoh-pp.pptx', pptx);
    });

    test('Excel: a table lands in its own columns, long numbers intact',
        () async {
      final page = (await readPages(pdf, pictures: false)).first;
      final grid = buildGrid(page.chars!);
      expect(grid, containsAllInOrder([
        ['Nama', 'NIK', 'Jumlah'],
        ['Budi', '3171000000000001', '25'],
        ['Sari', '0812', '7'],
      ]));
      final xlsx = buildXlsx({'Halaman 1': grid});
      final xml = part(xlsx, 'xl/worksheets/sheet1.xml');
      expect(xml, contains('<v>25</v>'));
      expect(xml, contains('>3171000000000001</t>'));
      expect(xml, contains('>0812</t>'));
      sample('contoh-excel.xlsx', xlsx);
    });

    test('JPG: one picture per page', () async {
      final images = await pdfToJpgs(pdf);
      expect(images, hasLength(2));
      expect(img.decodeJpg(images.first)!.height, closeTo(2339, 2));
    });

    test('merge keeps order and text; split takes the pages asked for',
        () async {
      final merged = await mergePdfs([('a.pdf', pdf), ('b.pdf', pdf)]);
      expect((await texts(merged)).map((t) => t.contains('Surat')),
          [true, false, true, false]);
      final picked = await extractPages(merged, [1, 2]);
      expect((await texts(picked)).map((t) => t.contains('Surat')),
          [false, true]);
      final parts = await splitPages(pdf);
      expect(parts, hasLength(2));
      expect(await texts(parts.first), [contains('Surat')]);
      final zip = ZipDecoder().decodeBytes(await zipFiles({'1.pdf': parts[0]}));
      expect(zip.files.single.name, '1.pdf');
      await expectLater(mergePdfs([('foto.jpg', Uint8List(9))]),
          throwsA(isA<DocumentException>()));
    });

    group('signature stamps and form fields', () {
      final signed = File('test/fixtures/ttd-digital.pdf').readAsBytesSync();

      /// Red and dark dots of a page, where the stamp and the field are.
      Future<(int, int)> marks(Uint8List file) async {
        final page = img.decodeJpg((await pdfToJpgs(file)).first)!;
        final f = page.width / 595;
        var red = 0, dark = 0;
        for (final p in page) {
          final x = p.x / f, y = p.y / f;
          if (x > 345 && y > 180 && y < 245 && p.r > 180 && p.g < 110) red++;
          if (x > 55 && x < 300 && y > 315 && y < 345 && p.r < 90) dark++;
        }
        return (red, dark);
      }

      Future<void> complete(Uint8List file) async {
        // Nothing is left that depends on the form of the old document.
        expect(identical(await drawFormFields(file), file), isTrue);
        final (red, dark) = await marks(file);
        expect(red, greaterThan(1000));
        expect(dark, greaterThan(100));
        final doc = await PdfDocument.openData(file);
        final links = await doc.pages.first.loadLinks();
        expect(links.map((l) => '${l.url}'), ['https://example.com/contoh']);
        await doc.dispose();
      }

      test('stay visible when merged, split, extracted and edited', () async {
        expect(await isSigned(signed), isTrue);
        final merged = await mergePdfs([('a.pdf', signed), ('b.pdf', pdf)]);
        expect(await isSigned(merged), isFalse);
        await complete(merged);
        await complete(await extractPages(merged, [0]));
        await complete((await splitPages(signed)).single);
        final source = await opener.open(merged);
        await complete(await saveEdits(merged, source, {
          1: [const TextEdit(Offset(.1, .1), 'Catatan', .03, 0xFFB42318)],
        }));
        await source.dispose();
      });

      test('reach Word, and come back in files merged by older versions',
          () async {
        final page = (await readPages(signed)).single;
        expect(page.boxes().map((b) => b.text), contains('CAP CONTOH'));

        // What version 0.4.0 made: the fields, but not their form.
        final from = await PdfDocument.openData(signed);
        final out = await PdfDocument.createNew(sourceName: 'lama.pdf');
        out.pages = [from.pages.first];
        final old = await out.encodePdf();
        await out.dispose();
        await from.dispose();
        final source = await opener.open(old);
        final plain = await const DocumentExporter().flattenPage(source, 0,
            lines: const [], style: const WatermarkStyle(), redactions: const []);
        await source.dispose();
        final red = img
            .decodeJpg(plain)!
            .where((p) => p.r > 180 && p.g < 110)
            .length;
        expect(red, greaterThan(1000));
      });
    });

    test('edit: the edited page is flattened, the other keeps its text',
        () async {
      final twice = await mergePdfs([('a.pdf', pdf), ('b.pdf', pdf)]);
      final source = await opener.open(twice);
      final result = await saveEdits(twice, source, {
        0: [
          const TextEdit(Offset(.1, .1), 'Catatan', .03, 0xFFB42318),
          const StrokeEdit([Offset(.1, .8), Offset(.5, .9)], .01, 0xFF1F3A8A),
          const BoxEdit(Rect.fromLTRB(.6, .6, .9, .9), .02, 0xFF166534,
              filled: true),
        ],
      });
      await source.dispose();
      final found = await texts(result);
      expect(found, hasLength(4));
      expect(found[0].trim(), isEmpty);
      expect(found[2], contains('Surat'));
      final page = img.decodeJpg((await pdfToJpgs(result)).first)!;
      final marked =
          page.getPixel((page.width * .75).round(), (page.height * .75).round());
      expect(marked.r, lessThan(210));
      expect(marked.g, greaterThan(marked.r));
    });
  });

  group('to PDF', () {
    Uint8List fixture(String name) =>
        File('test/fixtures/$name').readAsBytesSync();
    late List<ByteData> fonts;
    setUpAll(() => fonts = [
          for (final n in ['Regular', 'Bold', 'Italic', 'BoldItalic'])
            ByteData.sublistView(
                File('assets/fonts/LiberationSans-$n.ttf').readAsBytesSync()),
        ]);

    test('Word: text, lists, tables and page breaks', () async {
      final r =
          await convertOffice(fixture('contoh.docx'), OfficeKind.word, fonts);
      sample('dari-word.pdf', r.bytes);
      final pages = await texts(r.bytes);
      final all = pages.join('\n');
      expect(pages.length, greaterThanOrEqualTo(3));
      for (final t in [
        'Surat Perjanjian Contoh', 'Pasal 1', 'teks tebal', 'é ü', '€', //
        'Butir kedua', '2.', 'Langkah dua', 'Sel 33',
      ]) {
        expect(all, contains(t));
      }
      expect(pages.first, isNot(contains('Halaman kedua')));
      expect(r.skipped, 0);
    });

    test('Excel: formats, several pages, hidden sheets left out', () async {
      final r =
          await convertOffice(fixture('contoh.xlsx'), OfficeKind.excel, fonts);
      sample('dari-excel.pdf', r.bytes);
      final all = (await texts(r.bytes)).join('\n');
      for (final t in [
        'Orang 80', '25/12/2026', '1.500.000,50', '12,5%', 'Kolom panjang 39', //
      ]) {
        expect(all, contains(t));
      }
      expect(all, isNot(contains('tersembunyi')));
    });

    test('PowerPoint: one page per slide', () async {
      final r = await convertOffice(
          fixture('contoh.pptx'), OfficeKind.powerPoint, fonts);
      sample('dari-pp.pdf', r.bytes);
      final pages = await texts(r.bytes);
      expect(pages, hasLength(2));
      expect(pages[0], contains('Judul Presentasi'));
      expect(pages[1], allOf(contains('Poin dua'), contains('Nilai 9')));
    });

    test('images: one page each, turned to fit', () async {
      final pdf = await imagesToPdf([
        ('a.png', img.encodePng(photo(300, 200))),
        ('b.jpg', img.encodeJpg(photo(200, 300))),
      ]);
      final doc = await PdfDocument.openData(pdf);
      expect(doc.pages.map((p) => p.width > p.height), [true, false]);
      await doc.dispose();
    });

    test('wrong, old and damaged files get a readable message', () async {
      for (final bytes in [
        fixture('contoh.xlsx'),
        Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0, 0, 0, 0]),
        Uint8List.fromList(List.filled(50, 7)),
      ]) {
        await expectLater(convertOffice(bytes, OfficeKind.word, fonts),
            throwsA(isA<DocumentException>()));
      }
    });

    test('numbers and dates follow their cell format', () {
      expect(formatCell(1234567.891, '#,##0.00'), '1.234.567,89');
      expect(formatCell(0.5, '0%'), '50%');
      expect(formatCell(46381.75, 'dd/mm/yyyy hh:mm'), '25/12/2026 18:00');
      expect(formatCell(0.1 + 0.2, ''), '0,3');
      expect(formatCell(42, '"Rp" #,##0;[Red]-#,##0'), '42');
    });
  });

  test('page ranges', () {
    expect(parsePageRanges('1-3, 5', 5), [0, 1, 2, 4]);
    for (final bad in ['', '0', '3-1', '6', 'dua']) {
      expect(() => parsePageRanges(bad, 5), throwsA(isA<DocumentException>()));
    }
  });

  test('export names carry the right extension', () {
    expect(exportFileName('Laporan 2026.pdf', 'Word', extension: 'docx'),
        'Laporan 2026 - Word.docx');
  });
}
