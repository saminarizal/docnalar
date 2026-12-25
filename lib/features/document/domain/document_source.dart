import 'dart:ui' as ui;

/// An opened document. Pages are rendered on demand so that long PDFs do not
/// have to fit in memory at once.
abstract interface class DocumentSource {
  int get pageCount;

  /// Page size in PDF points, used for the page size of the export.
  ui.Size pageSize(int index);

  /// The caller owns the returned image and must dispose it.
  Future<ui.Image> renderPage(int index, {required int longEdge});

  Future<void> dispose();
}

class DocumentException implements Exception {
  const DocumentException(this.message);

  /// Shown to the user as is.
  final String message;

  @override
  String toString() => message;
}
