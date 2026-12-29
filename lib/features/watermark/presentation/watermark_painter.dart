import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../document/domain/redaction.dart';
import '../domain/watermark_style.dart';

/// Single drawing routine for both the preview and the exported file.
void paintOverlay(
  Canvas canvas,
  Size size, {
  required List<String> lines,
  required WatermarkStyle style,
  List<Redaction> redactions = const [],
}) {
  canvas.save();
  canvas.clipRect(Offset.zero & size);

  final black = Paint()
    ..color = const Color(0xFF000000)
    ..isAntiAlias = false;
  for (final r in redactions) {
    // Round outwards so that no edge pixel of the content survives.
    canvas.drawRect(
      Rect.fromLTRB(
        (r.left * size.width).floorToDouble(),
        (r.top * size.height).floorToDouble(),
        (r.right * size.width).ceilToDouble(),
        (r.bottom * size.height).ceilToDouble(),
      ),
      black,
    );
  }

  if (lines.isNotEmpty) _paintWatermark(canvas, size, lines, style);
  canvas.restore();
}

void _paintWatermark(
    Canvas canvas, Size size, List<String> lines, WatermarkStyle style) {
  final target = size.width * style.scale * (style.tiled ? 0.62 : 1);
  final color = Color(style.color).withValues(alpha: style.opacity);

  TextPainter build(double fontSize) => TextPainter(
        text: TextSpan(
          text: lines.join('\n'),
          style: TextStyle(
            // Bundled, so every platform prints the same watermark.
            fontFamily: 'Archivo',
            color: color,
            fontSize: fontSize,
            height: 1.3,
            fontWeight: FontWeight.w700,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();

  // Measure once at a reference size, then scale so the widest line fits.
  const reference = 40.0;
  final probe = build(reference);
  final fontSize = reference * target / math.max(probe.width, 1);
  probe.dispose();
  final text = build(fontSize);

  canvas.translate(size.width * style.centerX, size.height * style.centerY);
  canvas.rotate(style.angleDegrees * math.pi / 180);

  void stamp(double x, double y) =>
      text.paint(canvas, Offset(x - text.width / 2, y - text.height / 2));

  if (!style.tiled) {
    stamp(0, 0);
  } else {
    final stepX = text.width * 1.18;
    final stepY = text.height * 1.7;
    // The centre may sit in a corner, so cover a full diagonal either way.
    final reach = math.sqrt(
        size.width * size.width + size.height * size.height);
    final cols = (reach / stepX).ceil();
    final rows = (reach / stepY).ceil();
    for (var row = -rows; row <= rows; row++) {
      final shift = row.isOdd ? stepX / 2 : 0.0;
      for (var col = -cols; col <= cols; col++) {
        stamp(col * stepX + shift, row * stepY);
      }
    }
  }
  text.dispose();
}

class OverlayPainter extends CustomPainter {
  const OverlayPainter({
    required this.lines,
    required this.style,
    required this.redactions,
    this.draft,
  });

  final List<String> lines;
  final WatermarkStyle style;
  final List<Redaction> redactions;

  /// Rectangle still being drawn by the user.
  final Redaction? draft;

  @override
  void paint(Canvas canvas, Size size) => paintOverlay(
        canvas,
        size,
        lines: lines,
        style: style,
        redactions: [...redactions, if (draft != null) draft!],
      );

  @override
  bool shouldRepaint(OverlayPainter old) =>
      old.style != style ||
      old.draft != draft ||
      old.redactions != redactions ||
      old.lines.join('\n') != lines.join('\n');
}
