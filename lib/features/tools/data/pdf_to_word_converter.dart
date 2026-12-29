import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../../document/data/document_exporter.dart';
import '../../document/data/document_opener.dart';
import '../../document/domain/document_source.dart';
import '../../watermark/domain/watermark_style.dart';
import '../domain/text_layout.dart';
import 'docx_writer.dart';

class WordResult {
  const WordResult(this.bytes, {required this.pages, required this.pictures});
  final Uint8List bytes;
  final int pages;

  /// Pages without a text layer, placed in the file as pictures.
  final int pictures;
}

class PdfToWordConverter {
  const PdfToWordConverter({this.opener = const DocumentOpener()});

  /// Fewer characters than this means a scan with a stray label at most.
  static const _minimumText = 8;
  final DocumentOpener opener;

  Future<WordResult> convert(
    Uint8List pdf, {
    void Function(int done, int total)? onProgress,
  }) async {
    if (!DocumentOpener.isPdf(pdf)) {
      throw const DocumentException('Pilih berkas PDF untuk diubah ke Word.');
    }
    // The opener checks size, page count and password.
    final source = await opener.open(pdf);
    PdfDocument? doc;
    try {
      doc = await PdfDocument.openData(pdf);
      final pages = <DocxPage>[];
      var pictures = 0;
      for (var i = 0; i < doc.pages.length; i++) {
        final page = doc.pages[i];
        final layout = await _read(page);
        if (layout != null) {
          pages.add(DocxPage.text(page.width, page.height, layout));
        } else {
          pictures++;
          final jpeg = await const DocumentExporter(longEdge: 1754, quality: 78)
              .flattenPage(source, i,
                  lines: const [],
                  style: const WatermarkStyle(),
                  redactions: const []);
          pages.add(DocxPage.picture(page.width, page.height, jpeg));
        }
        onProgress?.call(i + 1, doc.pages.length);
      }
      return WordResult(await writeDocx(pages),
          pages: pages.length, pictures: pictures);
    } finally {
      await doc?.dispose();
      await source.dispose();
    }
  }

  Future<PageLayout?> _read(PdfPage page) async {
    final text = await page.loadStructuredText();
    final full = text.fullText;
    if (full.replaceAll(RegExp(r'\s'), '').length < _minimumText) return null;

    final rects = text.charRects;
    if (page.rotation != PdfPageRotation.none || rects.length != full.length) {
      // Positions are not reliable here; keep the text, one line each.
      return PageLayout([
        for (final line in full.split(RegExp(r'[\r\n]+')))
          if (line.trim().isNotEmpty)
            TextBlock(line.trim(), 11, BlockAlign.left),
      ], 56, page.width - 56);
    }
    return layoutPage([
      for (var i = 0; i < full.length; i++)
        // PDF measures from the bottom of the page.
        PlacedChar(full[i], rects[i].left, page.height - rects[i].top,
            rects[i].right, page.height - rects[i].bottom),
    ], page.width);
  }
}
