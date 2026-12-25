import 'dart:math' as math;

/// A blacked-out area in page-relative units (0 to 1).
class Redaction {
  const Redaction(this.left, this.top, this.right, this.bottom);

  factory Redaction.fromCorners(double x1, double y1, double x2, double y2) {
    double c(double v) => v.clamp(0.0, 1.0);
    return Redaction(
      c(math.min(x1, x2)),
      c(math.min(y1, y2)),
      c(math.max(x1, x2)),
      c(math.max(y1, y2)),
    );
  }

  final double left, top, right, bottom;

  /// Filters out accidental taps.
  bool get isMeaningful => right - left > 0.008 && bottom - top > 0.004;
}
