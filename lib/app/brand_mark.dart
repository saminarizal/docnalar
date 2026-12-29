import 'package:flutter/material.dart';

/// The app icon: a page with a redacted line and a stamp.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: const _Mark()));
}

class _Mark extends CustomPainter {
  const _Mark();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    const blue = Color(0xFF1F3A8A);
    final page = Path()
      ..moveTo(15, 10)
      ..lineTo(37, 10)
      ..lineTo(48, 21)
      ..lineTo(48, 54)
      ..lineTo(15, 54)
      ..close();
    canvas
      ..drawPath(page, Paint()..color = Colors.white)
      ..drawPath(
          Path()
            ..moveTo(37, 10)
            ..lineTo(48, 21)
            ..lineTo(37, 21)
            ..close(),
          Paint()..color = const Color(0xFFAFC1FF))
      ..drawRect(const Rect.fromLTWH(21, 24, 17, 5),
          Paint()..color = const Color(0xFF000000))
      ..translate(32, 41)
      ..rotate(-.42)
      ..translate(-32, -41);
    final stamp = Paint()
      ..color = blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;
    canvas
      ..drawRRect(
          RRect.fromLTRBR(18, 35.5, 46, 46.5, const Radius.circular(2)), stamp)
      ..drawLine(const Offset(22.5, 41), const Offset(41.5, 41), stamp);
  }

  @override
  bool shouldRepaint(_Mark old) => false;
}
