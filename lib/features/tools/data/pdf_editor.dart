import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;

import '../../document/data/document_exporter.dart';
import '../../document/data/pdf_forms.dart';
import '../../document/data/pdf_links.dart';
import '../../document/domain/document_source.dart';
import '../../watermark/domain/watermark_style.dart';
import '../../../core/l10n.dart';

/// Something added to a page. Positions and sizes are fractions of the page
/// width and height, so the screen and the saved file match.
sealed class PageEdit {
  const PageEdit();
  Rect bounds(Size page);
  PageEdit moved(double dx, double dy);
  void paint(Canvas canvas, Size page);
}

class TextEdit extends PageEdit {
  const TextEdit(this.at, this.text, this.size, this.color);
  final Offset at;
  final String text;

  /// Letter height as a fraction of the page width.
  final double size;
  final int color;

  TextPainter _painter(Size page) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
              color: Color(color), fontSize: size * page.width, height: 1.25),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: page.width);

  @override
  Rect bounds(Size page) {
    final p = _painter(page);
    final r = Offset(at.dx * page.width, at.dy * page.height) & p.size;
    p.dispose();
    return r;
  }

  @override
  TextEdit moved(double dx, double dy) =>
      TextEdit(at.translate(dx, dy), text, size, color);

  @override
  void paint(Canvas canvas, Size page) {
    final p = _painter(page);
    p.paint(canvas, Offset(at.dx * page.width, at.dy * page.height));
    p.dispose();
  }
}

class StrokeEdit extends PageEdit {
  const StrokeEdit(this.points, this.width, this.color);
  final List<Offset> points;
  final double width;
  final int color;

  @override
  Rect bounds(Size page) {
    var r = Rect.fromCircle(center: points.first, radius: 0);
    for (final p in points) {
      r = r.expandToInclude(Rect.fromCircle(center: p, radius: 0));
    }
    return Rect.fromLTRB(r.left * page.width, r.top * page.height,
        r.right * page.width, r.bottom * page.height);
  }

  @override
  StrokeEdit moved(double dx, double dy) =>
      StrokeEdit([for (final p in points) p.translate(dx, dy)], width, color);

  @override
  void paint(Canvas canvas, Size page) {
    final paint = Paint()
      ..color = Color(color)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width * page.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Offset at(Offset p) => Offset(p.dx * page.width, p.dy * page.height);
    if (points.length == 1) {
      canvas.drawCircle(at(points.first), width * page.width / 2,
          paint..style = PaintingStyle.fill);
      return;
    }
    final path = Path()..moveTo(at(points.first).dx, at(points.first).dy);
    for (final p in points.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    canvas.drawPath(path, paint);
  }
}

class BoxEdit extends PageEdit {
  const BoxEdit(this.rect, this.width, this.color, {this.filled = false});
  final Rect rect;
  final double width;
  final int color;

  /// A see-through highlight instead of an outline.
  final bool filled;

  @override
  Rect bounds(Size page) => Rect.fromLTRB(rect.left * page.width,
      rect.top * page.height, rect.right * page.width, rect.bottom * page.height);

  @override
  BoxEdit moved(double dx, double dy) =>
      BoxEdit(rect.translate(dx, dy), width, color, filled: filled);

  @override
  void paint(Canvas canvas, Size page) => canvas.drawRect(
      bounds(page),
      filled
          ? (Paint()
            ..color = Color(color).withValues(alpha: .3)
            ..blendMode = BlendMode.multiply)
          : (Paint()
            ..color = Color(color)
            ..style = PaintingStyle.stroke
            ..strokeWidth = width * page.width));
}

class ImageEdit extends PageEdit {
  const ImageEdit(this.at, this.size, this.image);
  final Offset at;

  /// Width as a fraction of the page width; the height follows the picture.
  final double size;
  final ui.Image image;

  @override
  Rect bounds(Size page) => Rect.fromLTWH(
      at.dx * page.width,
      at.dy * page.height,
      size * page.width,
      size * page.width * image.height / image.width);

  @override
  ImageEdit moved(double dx, double dy) =>
      ImageEdit(at.translate(dx, dy), size, image);

  @override
  void paint(Canvas canvas, Size page) => canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      bounds(page),
      Paint()..filterQuality = FilterQuality.medium);
}

class PageEditPainter extends CustomPainter {
  const PageEditPainter(this.edits);
  final List<PageEdit> edits;

  @override
  void paint(Canvas canvas, Size size) {
    for (final e in edits) {
      e.paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(PageEditPainter old) => old.edits != edits;
}

/// Edited pages become images; the other pages are copied unchanged.
Future<Uint8List> saveEdits(
  Uint8List original,
  DocumentSource source,
  Map<int, List<PageEdit>> edits, {
  void Function(int done, int total)? onProgress,
}) async {
  final edited = [
    for (var i = 0; i < source.pageCount; i++)
      if (edits[i]?.isNotEmpty ?? false) i,
  ];
  if (edited.isEmpty) {
    throw DocumentException(tr('Belum ada yang ditambahkan ke dokumen.', 'Nothing has been added to the document yet.'));
  }
  final flat = await const DocumentExporter().exportPdf(
    source,
    links: await _addresses(original),
    pages: edited,
    lines: const [],
    style: const WatermarkStyle(),
    overlay: (page, canvas, size) =>
        PageEditPainter(edits[page]!).paint(canvas, size),
    onProgress: onProgress,
  );
  if (edited.length == source.pageCount) return flat;

  final open = <pdfrx.PdfDocument>[];
  try {
    final from = await pdfrx.PdfDocument.openData(
        await drawFormFields(original));
    open.add(from);
    final pictures = await pdfrx.PdfDocument.openData(flat);
    open.add(pictures);
    final out =
        await pdfrx.PdfDocument.createNew(sourceName: 'docnalar-edit.pdf');
    open.add(out);
    out.pages = [
      for (var i = 0; i < from.pages.length; i++)
        edited.contains(i) ? pictures.pages[edited.indexOf(i)] : from.pages[i],
    ];
    return await out.encodePdf();
  } finally {
    for (final d in open.reversed) {
      await d.dispose();
    }
  }
}

/// Only links to addresses: jumps between pages do not survive copying the
/// edited pages into the document.
Future<List<List<PageLink>>> _addresses(Uint8List pdf) async => [
      for (final page in await readLinks(pdf))
        [
          for (final l in page)
            if (l.address != null) l,
        ],
    ];
