import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

import '../../../core/l10n.dart';
import 'docx_to_pdf.dart';
import 'pptx_to_pdf.dart';
import 'xlsx_to_pdf.dart';

enum OfficeKind { word, powerPoint, excel }

class OfficePdf {
  const OfficePdf(this.bytes, this.skipped);
  final Uint8List bytes;

  /// Charts, drawings and unsupported pictures that were left out.
  final int skipped;
}

/// Liberation Sans has the same letter widths as Arial.
Future<OfficePdf> officeToPdf(Uint8List file, OfficeKind kind) async {
  final fonts = [
    for (final name in ['Regular', 'Bold', 'Italic', 'BoldItalic'])
      await rootBundle.load('assets/fonts/LiberationSans-$name.ttf'),
  ];
  return convertOffice(file, kind, fonts);
}

Future<OfficePdf> convertOffice(
        Uint8List file, OfficeKind kind, List<ByteData> fonts) {
  final language = appLanguage;
  return Isolate.run(() async {
      // Isolates start with their own copy of the default.
      appLanguage = language;
      final theme = pw.ThemeData.withFont(
        base: pw.Font.ttf(fonts[0]),
        bold: pw.Font.ttf(fonts[1]),
        italic: pw.Font.ttf(fonts[2]),
        boldItalic: pw.Font.ttf(fonts[3]),
      );
      return switch (kind) {
        OfficeKind.word => await DocxToPdf(file, theme).convert(),
        OfficeKind.powerPoint => await PptxToPdf(file, theme).convert(),
        OfficeKind.excel => await XlsxToPdf(file, theme).convert(),
      };
    });
}
