import 'dart:math' as math;

import '../../../core/l10n.dart';

/// One step on the way down in size.
class CompressionLevel {
  const CompressionLevel(this.longEdge, this.quality);

  /// Pixels on the longer side of a page.
  final int longEdge;

  /// JPEG quality, 1 to 100.
  final int quality;
}

/// Ordered from best looking to smallest. The last level is the lowest at
/// which normal A4 body text can still be read, so nothing goes below it.
const compressionLevels = [
  CompressionLevel(2339, 82),
  CompressionLevel(2000, 76),
  CompressionLevel(1754, 70),
  CompressionLevel(1654, 60),
  CompressionLevel(1500, 54),
  CompressionLevel(1350, 48),
  CompressionLevel(1240, 42),
  CompressionLevel(1120, 36),
  CompressionLevel(1000, 32),
];

/// Pages used to guess the size before the whole document is encoded.
List<int> samplePages(int pageCount, {int max = 4}) => pageCount <= max
    ? List.generate(pageCount, (i) => i)
    : List.generate(max, (i) => (i * (pageCount - 1) / (max - 1)).round());

int estimateTotal(List<int> sampleSizes, int pageCount) {
  if (sampleSizes.isEmpty) return 0;
  final mean = sampleSizes.reduce((a, b) => a + b) / sampleSizes.length;
  return ((mean + 700) * pageCount + 1500).round(); // PDF structure per page
}

String formatBytes(int bytes) {
  if (bytes < 1024 * 1024) return '${math.max(1, (bytes / 1024).ceil())} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', tr(',', '.'))} MB';
}
