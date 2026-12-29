import 'dart:math' as math;

import 'text_layout.dart';

/// Arranges the text of a page in rows and columns by position.
List<List<String>> buildGrid(List<PlacedChar> chars) {
  final cells = buildLines(chars, splitGap: 1.2);
  if (cells.isEmpty) return const [];

  // Cells at the same height form a row, whatever order the PDF drew them in.
  cells.sort((a, b) => a.top.compareTo(b.top));
  final rows = <List<TextLine>>[];
  for (final cell in cells) {
    final row = rows.isEmpty ? null : rows.last;
    if (row != null) {
      final first = row.first;
      final overlap = math.min(first.bottom, cell.bottom) -
          math.max(first.top, cell.top);
      if (overlap > math.min(first.height, cell.height) * 0.5) {
        row.add(cell);
        continue;
      }
    }
    rows.add([cell]);
  }

  // Columns come from rows that have several cells; titles would blur them.
  final columns = <(double, double)>[];
  final table = rows.where((r) => r.length > 1).expand((r) => r).toList()
    ..sort((a, b) => a.left.compareTo(b.left));
  for (final cell in table) {
    if (columns.isNotEmpty && cell.left < columns.last.$2) {
      final last = columns.removeLast();
      columns.add((last.$1, math.max(last.$2, cell.right)));
    } else {
      columns.add((cell.left, cell.right));
    }
  }
  if (columns.isEmpty) return [for (final r in rows) [r.first.text]];

  return [
    for (final row in rows)
      () {
        final out = List.filled(columns.length, '');
        for (final cell in row..sort((a, b) => a.left.compareTo(b.left))) {
          final i = row.length == 1 ? _start(columns, cell) : _best(columns, cell);
          out[i] = out[i].isEmpty ? cell.text : '${out[i]} ${cell.text}';
        }
        return out;
      }(),
  ];
}

int _start(List<(double, double)> columns, TextLine cell) {
  final i = columns.lastIndexWhere((c) => cell.left >= c.$1 - 2);
  return math.max(0, i);
}

int _best(List<(double, double)> columns, TextLine cell) {
  var best = 0;
  var most = -double.infinity;
  for (var i = 0; i < columns.length; i++) {
    final shared = math.min(columns[i].$2, cell.right) -
        math.max(columns[i].$1, cell.left);
    if (shared > most) {
      most = shared;
      best = i;
    }
  }
  return best;
}
