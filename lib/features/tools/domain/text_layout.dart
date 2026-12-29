import 'dart:math' as math;

/// A character with its box, in points from the top left of the page.
class PlacedChar {
  const PlacedChar(this.text, this.left, this.top, this.right, this.bottom);
  final String text;
  final double left, top, right, bottom;
}

class TextLine {
  TextLine(this.text, this.left, this.top, this.right, this.bottom);
  String text;
  double left, top, right, bottom;
  double get height => bottom - top;
}

enum BlockAlign { left, center }

class TextBlock {
  TextBlock(this.text, this.height, this.align,
      {this.left = 0, this.top = 0, this.right = 0, this.bottom = 0});

  /// Bounds on the page, in points from the top left.
  double left, top, right, bottom;
  String text;

  /// Height of the tallest line, in points.
  double height;
  BlockAlign align;
  bool isHeading = false;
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
  final sorted = lines.map((l) => l.height).toList()..sort();
  final body = sorted[sorted.length ~/ 2];

  final blocks = <TextBlock>[];
  TextLine? previous;
  for (final line in lines) {
    final centered = _isCentered(line, left, right, pageWidth);
    final last = previous;
    if (last != null && _continues(last, line, left, right, centered)) {
      final block = blocks.last;
      block.text = _join(block.text, line.text);
      block
        ..height = math.max(block.height, line.height)
        ..left = math.min(block.left, line.left)
        ..right = math.max(block.right, line.right)
        ..bottom = math.max(block.bottom, line.bottom);
    } else {
      blocks.add(TextBlock(line.text, line.height,
          centered ? BlockAlign.center : BlockAlign.left,
          left: line.left,
          top: line.top,
          right: line.right,
          bottom: line.bottom));
    }
    previous = line;
  }
  for (final b in blocks) {
    b.isHeading = b.height > body * 1.25 && b.text.length < 160;
  }
  return PageLayout(blocks, left, right);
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
        current.text += '\t'; // Table cell or tab stop
      } else if (pendingSpace) {
        current.text += ' ';
      }
      current
        ..text += c.text
        ..top = math.min(current.top, c.top)
        ..right = math.max(current.right, c.right)
        ..bottom = math.max(current.bottom, c.bottom);
    } else {
      line = TextLine(c.text, c.left, c.top, c.right, c.bottom);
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

bool _continues(TextLine a, TextLine b, double left, double right, bool centered) {
  final size = math.max(a.height, b.height);
  final gap = b.top - a.bottom;
  return !centered &&
      gap > -size * 0.5 &&
      gap < size * 0.9 &&
      (a.height - b.height).abs() < size * 0.35 &&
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
