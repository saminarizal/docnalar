import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart' show Pdfrx, PdfrxEntryFunctions;

/// Runs [work], a top-level function, in the PDFium worker of pdfrx.
/// Gives [fallback] when the file cannot be read.
Future<R> askPdfium<M, R>(M message, R? Function(M) work, R fallback) async =>
    await PdfrxEntryFunctions.instance.compute<M, R?>(work, message) ??
    fallback;

// Below runs in the PDFium worker of pdfrx, the only place that may call it.

PDFium? _loaded;
PDFium get pdfium =>
    _loaded ??= getPdfium(modulePath: Pdfrx.pdfiumModulePath);

T? withNativeDocument<T>(Uint8List pdf, T? Function(FPDF_DOCUMENT doc) work) {
  final data = malloc<Uint8>(pdf.length);
  try {
    data.asTypedList(pdf.length).setAll(0, pdf);
    final doc =
        pdfium.FPDF_LoadMemDocument64(data.cast(), pdf.length, nullptr);
    // Unreadable files are reported where they are opened.
    if (doc == nullptr) return null;
    try {
      return work(doc);
    } finally {
      pdfium.FPDF_CloseDocument(doc);
    }
  } finally {
    malloc.free(data);
  }
}
