import 'package:pdf/pdf.dart';

/// Widths of the fonts that stand in for the one of the PDF.
class FontFit {
  FontFit() : _doc = PdfDocument();
  final PdfDocument _doc;
  final _fonts = <(String, bool), PdfFont>{};

  /// Extra room per character, in points, that gives [text] its [width].
  /// 0 when the widths of the font are not known.
  double spacing(String text, double width,
      {required String family, required bool bold, required double size}) {
    if (text.length < 2) return 0;
    final font = switch (family) {
      'Arial' => _fonts[(family, bold)] ??=
          bold ? PdfFont.helveticaBold(_doc) : PdfFont.helvetica(_doc),
      'Times New Roman' => _fonts[(family, bold)] ??=
          bold ? PdfFont.timesBold(_doc) : PdfFont.times(_doc),
      _ => null,
    };
    if (font == null) return 0;
    try {
      final natural = font.stringMetrics(text).advanceWidth * size;
      return ((width - natural) / text.length).clamp(-.035 * size, .035 * size);
    } on Object {
      return 0; // Characters outside the standard fonts
    }
  }
}
