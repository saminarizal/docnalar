import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import 'pdf_native.dart';

/// Draws form fields and the stamps of digital signatures into their pages.
///
/// They hang on the form of the whole document, which does not travel with
/// copied pages: viewers then hide them or mark them as faulty. With
/// [onlyLost] just files that have already lost their form are changed.
/// Returns [pdf] itself when there is nothing to do.
Future<Uint8List> drawFormFields(Uint8List pdf, {bool onlyLost = false}) =>
    askPdfium((pdf, onlyLost), _draw, pdf);

/// Whether the file carries digital signatures, which any change breaks.
Future<bool> isSigned(Uint8List pdf) => askPdfium(pdf, _signed, false);

// Below runs in the PDFium worker of pdfrx, the only place that may call it.

bool? _signed(Uint8List pdf) =>
    withNativeDocument(pdf, (doc) => pdfium.FPDF_GetSignatureCount(doc) > 0);

const _link = 2, _widget = 20, _flattened = 1;

Uint8List? _draw((Uint8List, bool) message) {
  final (pdf, onlyLost) = message;
  return withNativeDocument(pdf, (doc) {
    if (onlyLost && pdfium.FPDF_GetFormType(doc) != FORMTYPE_NONE) return null;
    var changed = false;
    for (var i = 0; i < pdfium.FPDF_GetPageCount(doc); i++) {
      if (_drawPage(doc, i)) changed = true;
    }
    return changed ? _save(doc) : null;
  });
}

bool _drawPage(FPDF_DOCUMENT doc, int index) => using((arena) {
      var page = pdfium.FPDF_LoadPage(doc, index);
      if (page == nullptr) return false;
      try {
        var fields = false;
        final links = <(Pointer<FS_RECTF>, Pointer<Uint8>)>[];
        final count = pdfium.FPDFPage_GetAnnotCount(page);
        for (var i = 0; i < count; i++) {
          final annotation = pdfium.FPDFPage_GetAnnot(page, i);
          if (annotation == nullptr) continue;
          final type = pdfium.FPDFAnnot_GetSubtype(annotation);
          if (type == _widget) fields = true;
          if (type == _link) {
            final uri = _uri(doc, annotation, arena);
            final box = arena<FS_RECTF>();
            if (uri != null &&
                pdfium.FPDFAnnot_GetRect(annotation, box) != 0) {
              links.add((box, uri));
            }
          }
          pdfium.FPDFPage_CloseAnnot(annotation);
        }
        if (!fields) return false;

        // Drawing once makes PDFium add the look of fields that have none.
        final bitmap = pdfium.FPDFBitmap_Create(8, 8, 0);
        pdfium.FPDF_RenderPageBitmap(bitmap, page, 0, 0, 8, 8, 0, 1);
        pdfium.FPDFBitmap_Destroy(bitmap);

        if (pdfium.FPDFPage_Flatten(page, 0) != _flattened) return false;
        pdfium.FPDF_ClosePage(page);
        page = pdfium.FPDF_LoadPage(doc, index);
        if (page == nullptr) return true;
        // Flattening also takes the links away, so they are put back.
        if (pdfium.FPDFPage_GetAnnotCount(page) == 0) {
          for (final (box, uri) in links) {
            final annotation = pdfium.FPDFPage_CreateAnnot(page, _link);
            pdfium.FPDFAnnot_SetRect(annotation, box);
            pdfium.FPDFAnnot_SetBorder(annotation, 0, 0, 0);
            pdfium.FPDFAnnot_SetURI(annotation, uri.cast());
            pdfium.FPDFPage_CloseAnnot(annotation);
          }
        }
        return true;
      } finally {
        if (page != nullptr) pdfium.FPDF_ClosePage(page);
      }
    });

Pointer<Uint8>? _uri(
    FPDF_DOCUMENT doc, FPDF_ANNOTATION annotation, Arena arena) {
  final link = pdfium.FPDFAnnot_GetLink(annotation);
  if (link == nullptr) return null;
  final action = pdfium.FPDFLink_GetAction(link);
  if (action == nullptr) return null;
  final length = pdfium.FPDFAction_GetURIPath(doc, action, nullptr, 0);
  if (length < 2) return null;
  final text = arena<Uint8>(length);
  pdfium.FPDFAction_GetURIPath(doc, action, text.cast(), length);
  return text;
}

Uint8List? _save(FPDF_DOCUMENT doc) {
  final out = BytesBuilder();
  int write(Pointer<FPDF_FILEWRITE> self, Pointer<Void> data, int size) {
    out.add(data.cast<Uint8>().asTypedList(size));
    return 1;
  }

  final callback = NativeCallable<
      Int Function(Pointer<FPDF_FILEWRITE>, Pointer<Void>,
          UnsignedLong)>.isolateLocal(write, exceptionalReturn: 0);
  final writer = calloc<FPDF_FILEWRITE>();
  try {
    writer.ref.version = 1;
    writer.ref.WriteBlock = callback.nativeFunction;
    const whole = 2; // Not an incremental update
    return pdfium.FPDF_SaveAsCopy(doc, writer, whole) != 0
        ? out.toBytes()
        : null;
  } finally {
    calloc.free(writer);
    callback.close();
  }
}
