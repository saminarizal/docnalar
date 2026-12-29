import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../watermark/domain/watermark_style.dart';
import '../../watermark/presentation/watermark_painter.dart';
import '../domain/document_source.dart';
import '../domain/redaction.dart';
import '../../../core/l10n.dart';

/// Writes a new PDF in which every page is one flattened image.
///
/// This is what makes redaction permanent: no text layer, annotation,
/// attachment or metadata of the original is copied. The cost is that text in
/// the result cannot be selected.
class DocumentExporter {
  const DocumentExporter({
    this.longEdge = 2339, // A4 at 200 dpi
    this.quality = 90,
  });

  final int longEdge;
  final int quality;

  Future<Uint8List> exportPdf(
    DocumentSource source, {
    required List<String> lines,
    required WatermarkStyle style,
    Map<int, List<Redaction>> redactions = const {},
    List<int>? pages,
    void Function(int page, ui.Canvas canvas, ui.Size size)? overlay,
    void Function(int done, int total)? onProgress,
  }) async {
    final pdf = pw.Document();
    final chosen = pages ?? List.generate(source.pageCount, (i) => i);
    for (final (n, i) in chosen.indexed) {
      final jpeg = await flattenPage(
        source,
        i,
        lines: lines,
        style: style,
        redactions: redactions[i] ?? const [],
        overlay: overlay == null
            ? null
            : (canvas, size) => overlay(i, canvas, size),
      );
      final size = source.pageSize(i);
      final image = pw.MemoryImage(jpeg);
      pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat(size.width, size.height),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.SizedBox.expand(
          child: pw.Image(image, fit: pw.BoxFit.fill),
        ),
      ));
      onProgress?.call(n + 1, chosen.length);
    }
    return pdf.save();
  }

  Future<Uint8List> flattenPage(
    DocumentSource source,
    int index, {
    required List<String> lines,
    required WatermarkStyle style,
    required List<Redaction> redactions,
    void Function(ui.Canvas canvas, ui.Size size)? overlay,
  }) async {
    final page = await source.renderPage(index, longEdge: longEdge);
    final width = page.width, height = page.height;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final size = ui.Size(width.toDouble(), height.toDouble());
    canvas.drawRect(
        ui.Offset.zero & size, ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    canvas.drawImage(page, ui.Offset.zero, ui.Paint());
    paintOverlay(canvas, size,
        lines: lines, style: style, redactions: redactions);
    overlay?.call(canvas, size);
    final picture = recorder.endRecording();
    final flat = await picture.toImage(width, height);
    picture.dispose();
    page.dispose();
    final data = await flat.toByteData(format: ui.ImageByteFormat.rawRgba);
    flat.dispose();
    if (data == null) {
      throw DocumentException(tr('Halaman ${index + 1} gagal diproses.', 'Page ${index + 1} could not be processed.'));
    }
    return _encodeJpeg(data.buffer.asUint8List(), width, height, quality);
  }
}

// Top level, so the isolate closure captures only what it needs.
Future<Uint8List> _encodeJpeg(
        Uint8List rgba, int width, int height, int quality) =>
    Isolate.run(() => img.encodeJpg(
          img.Image.fromBytes(
            width: width,
            height: height,
            bytes: rgba.buffer,
            bytesOffset: rgba.offsetInBytes,
            numChannels: 4,
            order: img.ChannelOrder.rgba,
          ),
          quality: quality,
        ));
