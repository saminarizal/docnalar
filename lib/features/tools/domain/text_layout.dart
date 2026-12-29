import 'dart:math' as math;

/// How a character looks. [color] is RRGGBB.
typedef CharStyle = ({
  double size,
  String color,
  bool bold,
  bool italic,
  String family,
});

/// A character with its box, in points from the top left of the page.
class PlacedChar {
  const PlacedChar(this.text, this.left, this.top, this.right, this.bottom,
      {this.style, this.base});
  final String text;
  final double left, top, right, bottom;
  final CharStyle? style;

  /// Height of the baseline.
  final double? base;
}

class TextRun {
  TextRun(this.text, this.style);
  String text;
  final CharStyle? style;
}

/// Ratio of font size to the height of the character boxes PDFium reports.
const fontSizePerBoxHeight = 1.05;

class TextLine {
  TextLine(PlacedChar c)
      : left = c.left,
        top = c.top,
        right = c.right,
        bottom = c.bottom,
        base = c.base {
    add(c.text, c.style);
  }

  TextLine.plain(String text, this.left, this.top, this.right, this.bottom)
      : base = null {
    add(text, null);
  }

  final runs = <TextRun>[];
  String text = '';
  double left, top, right, bottom;
  double? base;

  /// Where the text after each tab starts.
  final tabs = <double>[];
  double get height => bottom - top;

  void add(String t, CharStyle? style) {
    text += t;
    if (runs.isEmpty || runs.last.style != style) {
      runs.add(TextRun(t, style));
    } else {
      runs.last.text += t;
    }
  }

  /// Look of the longest run.
  CharStyle? get style =>
      runs.reduce((a, b) => b.text.length > a.text.length ? b : a).style;

  double get size =>
      runs.fold<double>(0, (m, r) => math.max(m, r.style?.size ?? 0)) > 0
          ? runs.fold<double>(0, (m, r) => math.max(m, r.style?.size ?? 0))
          : height * fontSizePerBoxHeight;

  double get baseline => base ?? bottom - height * .2;
}

enum BlockAlign { left, center, justify }

class TextBlock {
  TextBlock(TextLine line, this.align)
      : lines = [line],
        text = line.text,
        height = line.height,
        left = line.left,
        top = line.top,
        right = line.right,
        bottom = line.bottom;

  final List<TextLine> lines;

  /// Bounds on the page, in points from the top left.
  double left, top, right, bottom;
  String text;

  /// Height of the tallest line, in points.
  double height;
  BlockAlign align;
  bool isHeading = false;

  double get size => lines.fold(0, (m, l) => math.max(m, l.size));

  /// Distance between baselines, in points.
  double get pitch => lines.length < 2
      ? size * 1.15
      : (lines.last.baseline - lines.first.baseline) / (lines.length - 1);

  void append(TextLine line) {
    lines.add(line);
    text = _join(text, line.text);
    height = math.max(height, line.height);
    left = math.min(left, line.left);
    top = math.min(top, line.top);
    right = math.max(right, line.right);
    bottom = math.max(bottom, line.bottom);
  }

  /// The text as one paragraph, with its changes of style.
  List<TextRun> get runs {
    final out = <TextRun>[];
    for (final line in lines) {
      if (out.isNotEmpty) {
        final last = out.last;
        final joined = _join(last.text, line.text);
        last.text = joined.substring(0, joined.length - line.text.length);
      }
      for (final r in line.runs) {
        if (out.isNotEmpty && out.last.style == r.style) {
          out.last.text += r.text;
        } else {
          out.add(TextRun(r.text, r.style));
        }
      }
    }
    return out;
  }
}

class PageLayout {
  const PageLayout(this.blocks, this.left, this.right);
  final List<TextBlock> blocks;

  /// Horizontal extent of the text on the page.
  final double left, right;
}

/// Rebuilds paragraphs from character positions. A PDF does not store
/// paragraphs, so this is a reading of the page, not a copy of its source.
PageLayout layoutPage(List<PlacedChar> chars, double pageWidth) {
  final lines = buildLines(chars);
  if (lines.isEmpty) return PageLayout(const [], 0, pageWidth);
  final left = lines.map((l) => l.left).reduce(math.min);
  final right = lines.map((l) => l.right).reduce(math.max);
  final sorted = lines.map((l) => l.size).toList()..sort();
  final body = sorted[sorted.length ~/ 2];

  final blocks = <TextBlock>[];
  TextLine? previous;
  for (final line in lines) {
    final centered = _isCentered(line, left, right, pageWidth);
    final last = previous;
    if (last != null && _continues(last, line, left, right, centered)) {
      blocks.last.append(line);
    } else {
      blocks.add(TextBlock(
          line, centered ? BlockAlign.center : BlockAlign.left));
    }
    previous = line;
  }
  for (final b in blocks) {
    b.isHeading = b.size > body * 1.25 && b.text.length < 160;
    if (b.lines.length > 2 &&
        b.lines
            .take(b.lines.length - 1)
            .every((l) => (l.right - b.right).abs() < 1.5)) {
      b.align = BlockAlign.justify;
    }
  }
  return PageLayout(blocks, left, right);
}

/// Groups lines that stand under each other, for text boxes that keep the
/// exact place and line breaks of the page.
List<TextBlock> placeBlocks(List<PlacedChar> chars, double pageWidth) {
  final blocks = <TextBlock>[];
  for (final line in buildLines(chars, splitGap: 1.8)) {
    if (blocks.isNotEmpty && _stacks(blocks.last, line)) {
      blocks.last.append(line);
    } else {
      blocks.add(TextBlock(line, BlockAlign.left));
    }
  }
  for (final b in blocks) {
    final sameLeft = b.lines.length > 1 &&
        b.lines.every((l) => (l.left - b.left).abs() < 1.5);
    if (!sameLeft && ((b.left + b.right) / 2 - pageWidth / 2).abs() < pageWidth * .02 ||
        !sameLeft && b.lines.length > 1) {
      b.align = BlockAlign.center;
    }
  }
  return blocks;
}

bool _stacks(TextBlock block, TextLine line) {
  final last = block.lines.last;
  if (last.style != line.style) return false;
  final pitch = line.baseline - last.baseline;
  if (pitch < line.size * .85 || pitch > line.size * 1.75) return false;
  if (block.lines.length > 1 && (pitch - block.pitch).abs() > block.pitch * .12) {
    return false;
  }
  bool centered(TextLine l) =>
      ((l.left + l.right) / 2 - (last.left + last.right) / 2).abs() < 1.5;
  final left = block.lines.every((l) => (l.left - line.left).abs() < 1.5);
  return left || block.lines.every(centered) && centered(line);
}

/// With [splitGap], a gap wider than that many line heights starts a new line
/// instead of adding a tab.
List<TextLine> buildLines(List<PlacedChar> chars, {double? splitGap}) {
  final lines = <TextLine>[];
  TextLine? line;
  var pendingSpace = false;
  for (final c in chars) {
    if (c.text == '\n' || c.text == '\r') {
      pendingSpace = true;
      continue;
    }
    if (c.text.trim().isEmpty) {
      pendingSpace = true;
      continue;
    }
    final current = line;
    final unit = math.max(current?.height ?? 0, 4.0);
    if (current != null &&
        _sameLine(current, c) &&
        (splitGap == null || c.left - current.right <= unit * splitGap)) {
      final gap = c.left - current.right;
      if (gap > unit * 1.8) {
        current
          ..add('\t', c.style) // Table cell or tab stop
          ..tabs.add(c.left);
      } else if (pendingSpace) {
        current.add(' ', current.runs.last.style);
      }
      current
        ..add(c.text, c.style)
        ..top = math.min(current.top, c.top)
        ..right = math.max(current.right, c.right)
        ..bottom = math.max(current.bottom, c.bottom);
    } else {
      line = TextLine(c);
      lines.add(line);
    }
    pendingSpace = false;
  }
  return lines;
}

bool _sameLine(TextLine line, PlacedChar c) {
  final overlap =
      math.min(line.bottom, c.bottom) - math.max(line.top, c.top);
  final smaller = math.min(line.height, c.bottom - c.top);
  // A jump back to the left starts a new line, even at the same height.
  return overlap > smaller * 0.4 && c.left > line.right - line.height;
}

bool _isCentered(TextLine l, double left, double right, double pageWidth) {
  final before = l.left - left, after = right - l.right;
  return before > (right - left) * 0.12 &&
      (before - after).abs() < pageWidth * 0.04;
}

final _listItem = RegExp(r'^([-*•▪●‣–]|\(?[0-9]{1,3}[.)]|\(?[a-zA-Z][.)])\s');

/// Another colour, weight or size starts another paragraph.
bool _differs(CharStyle? a, CharStyle? b) =>
    a != null &&
    b != null &&
    (a.color != b.color ||
        a.bold != b.bold ||
        (a.size - b.size).abs() > a.size * .15);

bool _continues(TextLine a, TextLine b, double left, double right, bool centered) {
  if (_differs(a.style, b.style)) return false;
  final size = math.max(a.height, b.height);
  final gap = b.top - a.bottom;
  return !centered &&
      gap > -size * 0.5 &&
      gap < size * 0.9 &&
      (a.style != null || (a.height - b.height).abs() < size * 0.35) &&
      a.right > left + (right - left) * 0.82 &&
      !a.text.contains('\t') &&
      !b.text.contains('\t') &&
      !_listItem.hasMatch(b.text);
}

String _join(String a, String b) {
  // "doku-" + "men" becomes "dokumen"; "KTP-" + "Elektronik" keeps the hyphen.
  if (RegExp(r'\p{Ll}-$', unicode: true).hasMatch(a) &&
      RegExp(r'^\p{Ll}', unicode: true).hasMatch(b)) {
    return a.substring(0, a.length - 1) + b;
  }
  return '$a $b';
}
