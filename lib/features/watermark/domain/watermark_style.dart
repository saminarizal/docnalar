/// Appearance in page-relative units, so preview and export match at any size.
class WatermarkStyle {
  const WatermarkStyle({
    this.color = 0xFF1F3A8A,
    this.opacity = 0.32,
    this.scale = 0.7,
    this.angleDegrees = -24,
    this.centerX = 0.5,
    this.centerY = 0.5,
    this.tiled = true,
  });

  static const minOpacity = 0.12;

  /// Above this, small text under the stamp becomes hard to read.
  static const maxOpacity = 0.6;
  static const minScale = 0.25;
  static const maxScale = 1.2;

  final int color;
  final double opacity;

  /// Width of the text block as a fraction of the page width.
  final double scale;
  final double angleDegrees;
  final double centerX;
  final double centerY;
  final bool tiled;

  WatermarkStyle copyWith({
    int? color,
    double? opacity,
    double? scale,
    double? angleDegrees,
    double? centerX,
    double? centerY,
    bool? tiled,
  }) =>
      WatermarkStyle(
        color: color ?? this.color,
        opacity: (opacity ?? this.opacity).clamp(minOpacity, maxOpacity),
        scale: (scale ?? this.scale).clamp(minScale, maxScale),
        angleDegrees: (angleDegrees ?? this.angleDegrees).clamp(-90.0, 90.0),
        centerX: (centerX ?? this.centerX).clamp(0.0, 1.0),
        centerY: (centerY ?? this.centerY).clamp(0.0, 1.0),
        tiled: tiled ?? this.tiled,
      );
}
