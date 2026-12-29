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

/// Levels offered by name, as indexes into [compressionLevels].
const offeredLevels = [0, 2, 5, 8];

/// The level that keeps text crisp on screen and on paper (A4 at 150 dpi).
const _balanced = 2;

/// What one level would make of the opened document.
class SizeOption {
  const SizeOption(this.level, this.bytes);
  final int level;

  /// Expected size; exact only for short documents.
  final int bytes;

  String get title => switch (level) {
        0 => tr('Kualitas tinggi', 'High quality'),
        2 => tr('Seimbang', 'Balanced'),
        5 => tr('Kecil', 'Small'),
        _ => tr('Paling kecil', 'Smallest'),
      };

  String get note => switch (level) {
        0 => tr('Untuk dicetak atau diarsipkan', 'For printing or archiving'),
        2 => tr('Jelas di layar dan saat dicetak', 'Clear on screen and in print'),
        5 => tr('Cukup jelas untuk dibaca di layar', 'Clear enough to read on screen'),
        _ => tr('Teks masih terbaca, foto terlihat kasar',
            'Text stays readable, photos look rough'),
      };
}

/// The sizes a document can really get, and which of them to advise.
class CompressionPlan {
  CompressionPlan(this.originalBytes, List<SizeOption> measured,
      {required this.exact})
      : options = [
          for (final o in measured)
            if (o.bytes <= originalBytes * .95) o,
        ];

  final int originalBytes;

  /// Only levels that make the file clearly smaller, best looking first.
  final List<SizeOption> options;

  /// False when only some of the pages were measured.
  final bool exact;

  int? get smallestBytes => options.isEmpty ? null : options.last.bytes;

  /// The best looking option from "balanced" down, so quality is given up
  /// only when that is needed to save anything. Null: keep the original.
  SizeOption? get recommended {
    for (final o in options) {
      if (o.level >= _balanced) return o;
    }
    return null;
  }

  int savedPercent(SizeOption o) =>
      ((1 - o.bytes / originalBytes) * 100).round();

  /// Whether a maximum size is within reach. An estimate gets some slack.
  bool canReach(int targetBytes) =>
      targetBytes >= originalBytes ||
      (smallestBytes != null &&
          targetBytes >= smallestBytes! * (exact ? 1 : .9));
}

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
