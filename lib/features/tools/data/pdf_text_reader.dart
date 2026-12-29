import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../../document/data/document_exporter.dart';
import '../../document/data/document_opener.dart';
import '../../document/domain/document_source.dart';
import '../../watermark/domain/watermark_style.dart';
import '../domain/text_layout.dart';
import '../../../core/l10n.dart';

/// Text of one page, or a picture when the page has no text layer.
class PageContent {
  const PageContent(this.width, this.height,
      {this.chars, this.plainLines, this.jpeg});

  final double width, height;

  /// Null when positions cannot be trusted, such as on rotated pages.
  final List<PlacedChar>? chars;
  final List<String>? plainLines;
  final Uint8List? jpeg;

  bool get isPicture => jpeg != null;

  PageLayout layout() {
    final c = chars;
    if (c != null) return layoutPage(c, width);
    var y = 42.0;
    return PageLayout([
      for (final line in plainLines ?? const <String>[])
        TextBlock(line, 11, BlockAlign.left,
            left: 56, top: y, right: width - 56, bottom: (y += 14)),
    ], 56, width - 56);
  }
}

/// Opens [pdf] after the checks for size, page count and password.
Future<T> withPdf<T>(
  Uint8List pdf,
  Future<T> Function(PdfDocument doc, DocumentSource source) work,
) async {
  if (!DocumentOpener.isPdf(pdf)) {
    throw DocumentException(tr('Berkas ini bukan PDF.', 'This file is not a PDF.'));
  }
  final source = await const DocumentOpener().open(pdf);
  PdfDocument? doc;
  try {
    doc = await PdfDocument.openData(pdf);
    return await work(doc, source);
  } finally {
    await doc?.dispose();
    await source.dispose();
  }
}

/// Reads every page. [pictures] renders pages without text as JPEG.
Future<List<PageContent>> readPages(
  Uint8List pdf, {
  bool pictures = true,
  void Function(int done, int total)? onProgress,
}) =>
    withPdf(pdf, (doc, source) async {
      final pages = <PageContent>[];
      for (var i = 0; i < doc.pages.length; i++) {
        final page = doc.pages[i];
        final text = await page.loadStructuredText();
        final full = text.fullText;
        // Fewer characters than this means a scan with a stray label at most.
        if (full.replaceAll(RegExp(r'\s'), '').length < 8) {
          pages.add(PageContent(page.width, page.height,
              jpeg: pictures
                  ? await const DocumentExporter(longEdge: 1754, quality: 78)
                      .flattenPage(source, i,
                          lines: const [],
                          style: const WatermarkStyle(),
                          redactions: const [])
                  : Uint8List(0)));
        } else if (page.rotation != PdfPageRotation.none ||
            text.charRects.length != full.length) {
          pages.add(PageContent(page.width, page.height, plainLines: [
            for (final l in full.split(RegExp(r'[\r\n]+')))
              if (l.trim().isNotEmpty) l.trim(),
          ]));
        } else {
          final r = text.charRects;
          pages.add(PageContent(page.width, page.height, chars: [
            for (var c = 0; c < full.length; c++)
              // PDF measures from the bottom of the page.
              PlacedChar(full[c], r[c].left, page.height - r[c].top,
                  r[c].right, page.height - r[c].bottom),
          ]));
        }
        onProgress?.call(i + 1, doc.pages.length);
      }
      return pages;
    });
