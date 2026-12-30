import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

import '../../document/data/document_exporter.dart';
import '../../document/data/document_opener.dart';
import '../../document/data/pdf_forms.dart';
import '../../document/domain/document_source.dart';
import '../../watermark/domain/watermark_style.dart';
import 'pdf_text_reader.dart';
import '../../../core/l10n.dart';

typedef Progress = void Function(int done, int total);

Future<PdfDocument> _new() => PdfDocument.createNew(sourceName: 'docnalar.pdf');

/// Pages are copied as they are, so text stays selectable.
Future<Uint8List> mergePdfs(List<(String, Uint8List)> files) async {
  final open = <PdfDocument>[];
  final out = await _new();
  try {
    for (final (name, bytes) in files) {
      if (!DocumentOpener.isPdf(bytes)) {
        throw DocumentException(tr('$name bukan PDF.', '$name is not a PDF.'));
      }
      try {
        open.add(await PdfDocument.openData(await drawFormFields(bytes)));
      } on Object {
        throw DocumentException(
            tr('$name tidak bisa dibuka. Berkas mungkin rusak atau dilindungi '
            'kata sandi.', '$name cannot be opened. It may be damaged or password-protected.'));
      }
    }
    final pages = [for (final d in open) ...d.pages];
    if (pages.length > 1000) {
      throw DocumentException(tr('Hasil gabungan melebihi 1.000 halaman.', 'The merged file would have more than 1,000 pages.'));
    }
    out.pages = pages;
    return await out.encodePdf();
  } finally {
    await out.dispose();
    for (final d in open) {
      await d.dispose();
    }
  }
}

Future<Uint8List> extractPages(Uint8List pdf, List<int> pages) =>
    withPdf(pdf, (doc, _) => _pick(doc, pages));

Future<Uint8List> _pick(PdfDocument doc, List<int> pages) async {
  final out = await _new();
  try {
    out.pages = [for (final i in pages) doc.pages[i]];
    return await out.encodePdf();
  } finally {
    await out.dispose();
  }
}

/// One PDF per page, in page order.
Future<List<Uint8List>> splitPages(Uint8List pdf, {Progress? onProgress}) =>
    withPdf(pdf, (doc, _) async {
      final parts = <Uint8List>[];
      for (var i = 0; i < doc.pages.length; i++) {
        parts.add(await _pick(doc, [i]));
        onProgress?.call(i + 1, doc.pages.length);
      }
      return parts;
    });

Future<List<Uint8List>> pdfToJpgs(Uint8List pdf, {Progress? onProgress}) =>
    withPdf(pdf, (doc, source) async {
      final out = <Uint8List>[];
      for (var i = 0; i < source.pageCount; i++) {
        out.add(await const DocumentExporter(quality: 88).flattenPage(source, i,
            lines: const [],
            style: const WatermarkStyle(),
            redactions: const []));
        onProgress?.call(i + 1, source.pageCount);
      }
      return out;
    });

enum ImagePageSize { a4, image }

Future<Uint8List> imagesToPdf(
  List<(String, Uint8List)> files, {
  ImagePageSize size = ImagePageSize.a4,
  bool margin = true,
  Progress? onProgress,
}) async {
  final pdf = pw.Document();
  for (var i = 0; i < files.length; i++) {
    final (name, bytes) = files[i];
    if (DocumentOpener.isPdf(bytes)) {
      throw DocumentException(tr('$name sudah berupa PDF.', '$name is already a PDF.'));
    }
    final source = await const DocumentOpener().open(bytes);
    final natural = source.pageSize(0);
    final jpeg = await const DocumentExporter(quality: 88).flattenPage(
        source, 0,
        lines: const [], style: const WatermarkStyle(), redactions: const []);
    await source.dispose();
    final edge = margin ? 28.0 : 0.0;
    // A4 turns with the picture.
    final format = size == ImagePageSize.a4
        ? (natural.width > natural.height
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4)
        : PdfPageFormat(natural.width + edge * 2, natural.height + edge * 2);
    final image = pw.MemoryImage(jpeg);
    pdf.addPage(pw.Page(
      pageFormat: format,
      margin: pw.EdgeInsets.all(edge),
      build: (_) => pw.Center(child: pw.Image(image)),
    ));
    onProgress?.call(i + 1, files.length);
  }
  return pdf.save();
}

Future<Uint8List> zipFiles(Map<String, Uint8List> files) =>
    Isolate.run(() {
      final archive = Archive();
      files.forEach((name, bytes) =>
          archive.addFile(ArchiveFile.bytes(name, bytes)));
      return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
    });
