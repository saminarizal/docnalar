import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

import '../../document/data/document_exporter.dart';
import '../../document/data/document_opener.dart';
import '../../document/data/pdf_forms.dart';
import '../../document/domain/document_source.dart';
import '../../watermark/domain/watermark_style.dart';
import '../domain/text_layout.dart';
import 'pdf_page_reader.dart';
import '../../../core/l10n.dart';

/// Text and artwork of one page, or a picture when the page has no text.
class PageContent {
  const PageContent(this.width, this.height, {this.chars, this.art, this.jpeg});

  final double width, height;

  /// Null on a page without text.
  final List<PlacedChar>? chars;
  final PageArt? art;
  final Uint8List? jpeg;

  bool get isPicture => chars == null;

  PageLayout layout() => layoutPage(chars!, width);
  List<TextBlock> boxes() => placeBlocks(chars!, width);

  /// Certificates, posters, forms and slides, where the place of the text
  /// matters more than the flow of its paragraphs.
  bool get isDesigned {
    if (art == null || isPicture) return false;
    if (width > height) return true;
    final lines = buildLines(chars!);
    if (lines.isEmpty) return true;
    final covered = lines.fold<double>(
            0, (sum, l) => sum + (l.right - l.left) * l.size) /
        (width * height);
    final columns = lines.where((l) => l.tabs.isNotEmpty).length;
    return covered < .12 || columns > lines.length * .25;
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
  // Pages may be copied or read without the form of the document.
  final complete = await drawFormFields(pdf);
  final source = await const DocumentOpener().open(complete);
  PdfDocument? doc;
  try {
    doc = await PdfDocument.openData(complete);
    return await work(doc, source);
  } finally {
    await doc?.dispose();
    await source.dispose();
  }
}

/// Reads every page. [pictures] adds artwork, and renders pages without text
/// as JPEG.
Future<List<PageContent>> readPages(
  Uint8List pdf, {
  bool pictures = true,
  void Function(int done, int total)? onProgress,
}) =>
    withPdf(pdf, (doc, source) async {
      final reader = await PdfPageReader.open(await drawFormFields(pdf));
      try {
        final pages = <PageContent>[];
        for (var i = 0; i < source.pageCount; i++) {
          final page = await reader.read(i, art: pictures);
          // Fewer characters than this means a scan with a stray label at most.
          final letters =
              page.chars.where((c) => c.text.trim().isNotEmpty).length;
          pages.add(letters < 8
              ? PageContent(page.width, page.height,
                  jpeg: pictures
                      ? await const DocumentExporter(longEdge: 1754, quality: 78)
                          .flattenPage(source, i,
                              lines: const [],
                              style: const WatermarkStyle(),
                              redactions: const [])
                      : null)
              : PageContent(page.width, page.height,
                  chars: page.chars, art: page.art));
          onProgress?.call(i + 1, source.pageCount);
        }
        return pages;
      } finally {
        await reader.close();
      }
    });
