import 'package:flutter/material.dart';

import '../../document/domain/redaction.dart';
import '../../watermark/domain/watermark_style.dart';
import '../../watermark/presentation/watermark_painter.dart';
import '../../../core/l10n.dart';

/// A made-up card, stamped and redacted by the same code that treats real
/// documents. It copies no official card.
class Specimen extends StatelessWidget {
  const Specimen({super.key, required this.lines});
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: tr('Contoh dokumen rekaan yang sudah diberi watermark dan disensor', 'Made-up sample document with a watermark and a redaction'),
        child: AspectRatio(
          aspectRatio: 600 / 400,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                    color: Color(0x33101A3C),
                    blurRadius: 36,
                    offset: Offset(0, 18)),
              ],
            ),
            child: CustomPaint(painter: _SpecimenPainter(lines)),
          ),
        ),
      );
}

class _SpecimenPainter extends CustomPainter {
  const _SpecimenPainter(this.lines);
  final List<String> lines;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 600);
    const ink = Color(0xFF141B2E), muted = Color(0xFF4B556E);
    void text(String s, double x, double y, double fontSize,
        {Color color = ink, FontWeight weight = FontWeight.w600, String? font}) {
      final p = TextPainter(
        text: TextSpan(
            text: s,
            style: TextStyle(
                fontFamily: font ?? 'Public Sans',
                fontSize: fontSize,
                fontWeight: weight,
                color: color)),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, Offset(x, y));
      p.dispose();
    }

    text(tr('Kartu Anggota Contoh', 'Sample Member Card'), 36, 28, 27,
        weight: FontWeight.w700, font: 'Archivo');
    text(tr('Perpustakaan Rekaan', 'Made-up Library'), 36, 62, 14,
        color: muted, weight: FontWeight.w400);
    canvas.drawRect(const Rect.fromLTWH(36, 94, 528, 2),
        Paint()..color = const Color(0xFFCED5E4));
    const photo = Rect.fromLTWH(424, 120, 140, 178);
    canvas.drawRect(photo, Paint()..color = const Color(0xFFDCE3F2));
    final person = Paint()..color = const Color(0xFF93A2C4);
    canvas
      ..save()
      ..clipRect(photo)
      ..drawCircle(const Offset(494, 188), 32, person)
      ..drawOval(const Rect.fromLTWH(436, 236, 116, 130), person)
      ..restore();
    var y = 116.0;
    for (final (label, value) in [
      (tr('Nomor anggota', 'Member number'), '0000 1111 2222 3333'),
      (tr('Nama', 'Name'), tr('Nama Contoh', 'Sample Name')),
      (tr('Tanggal lahir', 'Date of birth'), tr('1 Januari 2000', '1 January 2000')),
      (tr('Alamat', 'Address'), tr('Jalan Rekaan No. 1, Kota Contoh', '1 Made-up Street, Sample City')),
    ]) {
      text(label, 36, y, 13, color: muted, weight: FontWeight.w400);
      text(value, 36, y + 18, 20);
      y += 62;
    }
    canvas.restore();
    paintOverlay(
      canvas,
      size,
      lines: lines,
      style: const WatermarkStyle(opacity: .34, scale: .72),
      redactions: const [Redaction(.05, .335, .44, .4)],
    );
  }

  @override
  bool shouldRepaint(_SpecimenPainter old) =>
      old.lines.join() != lines.join();
}
