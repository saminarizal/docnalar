import '../../document/domain/document_source.dart';
import '../../../core/l10n.dart';

/// Turns "1-3, 5" into zero-based page indexes, in the order written.
List<int> parsePageRanges(String input, int pageCount) {
  final pages = <int>[];
  for (final part in input.split(',')) {
    final text = part.trim();
    if (text.isEmpty) continue;
    final match = RegExp(r'^(\d{1,4})(?:\s*-\s*(\d{1,4}))?$').firstMatch(text);
    if (match == null) {
      throw DocumentException(tr('"$text" bukan nomor halaman. Contoh: 1-3, 5', '"$text" is not a page number. Example: 1-3, 5'));
    }
    final from = int.parse(match[1]!);
    final to = int.parse(match[2] ?? match[1]!);
    if (from < 1 || to < from || to > pageCount) {
      throw DocumentException(
          tr('Halaman $text tidak ada. Dokumen ini punya $pageCount halaman.', 'There is no page $text. This document has ${plural(pageCount, 'page')}.'));
    }
    for (var i = from; i <= to; i++) {
      pages.add(i - 1);
    }
  }
  if (pages.isEmpty) {
    throw DocumentException(tr('Isi nomor halaman dulu. Contoh: 1-3, 5', 'Enter page numbers first. Example: 1-3, 5'));
  }
  return pages;
}
