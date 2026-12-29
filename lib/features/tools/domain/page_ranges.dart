import '../../document/domain/document_source.dart';

/// Turns "1-3, 5" into zero-based page indexes, in the order written.
List<int> parsePageRanges(String input, int pageCount) {
  final pages = <int>[];
  for (final part in input.split(',')) {
    final text = part.trim();
    if (text.isEmpty) continue;
    final match = RegExp(r'^(\d{1,4})(?:\s*-\s*(\d{1,4}))?$').firstMatch(text);
    if (match == null) {
      throw DocumentException('"$text" bukan nomor halaman. Contoh: 1-3, 5');
    }
    final from = int.parse(match[1]!);
    final to = int.parse(match[2] ?? match[1]!);
    if (from < 1 || to < from || to > pageCount) {
      throw DocumentException(
          'Halaman $text tidak ada. Dokumen ini punya $pageCount halaman.');
    }
    for (var i = from; i <= to; i++) {
      pages.add(i - 1);
    }
  }
  if (pages.isEmpty) {
    throw const DocumentException('Isi nomor halaman dulu. Contoh: 1-3, 5');
  }
  return pages;
}
