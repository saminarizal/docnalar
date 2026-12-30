import 'dart:convert';
import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_dart/pdfium_dart.dart';

import 'pdf_native.dart';

/// An area of a page that opens an address or another page.
/// Places are in points from the top left of the page as it is shown.
typedef PageLink = ({
  double left,
  double top,
  double right,
  double bottom,
  String? address,
  int? page,
});

/// The links of every page. Addresses that are only written in the text count
/// too, since readers make those clickable as long as there is text.
Future<List<List<PageLink>>> readLinks(Uint8List pdf) =>
    askPdfium(pdf, _read, const []);

const _link = 2, _toAddress = 3;

List<List<PageLink>>? _read(Uint8List pdf) => withNativeDocument(
    pdf,
    (doc) => [
          for (var i = 0; i < pdfium.FPDF_GetPageCount(doc); i++)
            _pageLinks(doc, i),
        ]);

List<PageLink> _pageLinks(FPDF_DOCUMENT doc, int index) => using((arena) {
      final page = pdfium.FPDF_LoadPage(doc, index);
      if (page == nullptr) return const [];
      try {
        final width = pdfium.FPDF_GetPageWidthF(page);
        final height = pdfium.FPDF_GetPageHeightF(page);
        final device = arena<Int>(2);
        (double, double) place(double x, double y) {
          pdfium.FPDF_PageToDevice(page, 0, 0, (width * 100).round(),
              (height * 100).round(), 0, x, y, device, device + 1);
          return (device[0] / 100, device[1] / 100);
        }

        final links = <PageLink>[];
        void add(double x0, double y0, double x1, double y1,
            {String? address, int? target, bool unlessCovered = false}) {
          final (xa, ya) = place(x0, y0);
          final (xb, yb) = place(x1, y1);
          final left = math.max(0.0, math.min(xa, xb));
          final top = math.max(0.0, math.min(ya, yb));
          final right = math.min(width, math.max(xa, xb));
          final bottom = math.min(height, math.max(ya, yb));
          if (right - left < 1 || bottom - top < 1) return; // Outside the page
          if (unlessCovered &&
              links.any((l) =>
                  l.left < right &&
                  left < l.right &&
                  l.top < bottom &&
                  top < l.bottom)) {
            return;
          }
          links.add((
            left: left,
            top: top,
            right: right,
            bottom: bottom,
            address: address,
            page: target,
          ));
        }

        final box = arena<FS_RECTF>();
        for (var i = 0; i < pdfium.FPDFPage_GetAnnotCount(page); i++) {
          final annotation = pdfium.FPDFPage_GetAnnot(page, i);
          if (annotation == nullptr) continue;
          if (pdfium.FPDFAnnot_GetSubtype(annotation) == _link &&
              pdfium.FPDFAnnot_GetRect(annotation, box) != 0) {
            final (address, target) =
                _target(doc, pdfium.FPDFAnnot_GetLink(annotation), arena);
            if (address != null || target != null) {
              final r = box.ref;
              add(r.left, r.bottom, r.right, r.top,
                  address: address, target: target);
            }
          }
          pdfium.FPDFPage_CloseAnnot(annotation);
        }

        final text = pdfium.FPDFText_LoadPage(page);
        if (text != nullptr) {
          final written = pdfium.FPDFLink_LoadWebLinks(text);
          if (written != nullptr) {
            final edge = arena<Double>(4);
            for (var i = 0; i < pdfium.FPDFLink_CountWebLinks(written); i++) {
              final length = pdfium.FPDFLink_GetURL(written, i, nullptr, 0);
              if (length < 2) continue;
              final units = arena<UnsignedShort>(length);
              pdfium.FPDFLink_GetURL(written, i, units, length);
              final address = _plain(String.fromCharCodes(
                  [for (var k = 0; k < length - 1; k++) units[k]]));
              for (var k = 0;
                  k < pdfium.FPDFLink_CountRects(written, i);
                  k++) {
                if (pdfium.FPDFLink_GetRect(written, i, k, edge, edge + 1,
                        edge + 2, edge + 3) !=
                    0) {
                  add(edge[0], edge[3], edge[2], edge[1],
                      address: address, unlessCovered: true);
                }
              }
            }
            pdfium.FPDFLink_CloseWebLinks(written);
          }
          pdfium.FPDFText_ClosePage(text);
        }
        return links;
      } finally {
        pdfium.FPDF_ClosePage(page);
      }
    });

(String?, int?) _target(FPDF_DOCUMENT doc, FPDF_LINK link, Arena arena) {
  if (link == nullptr) return (null, null);
  final action = pdfium.FPDFLink_GetAction(link);
  if (action != nullptr && pdfium.FPDFAction_GetType(action) == _toAddress) {
    final length = pdfium.FPDFAction_GetURIPath(doc, action, nullptr, 0);
    if (length < 2) return (null, null);
    final bytes = arena<Uint8>(length);
    pdfium.FPDFAction_GetURIPath(doc, action, bytes.cast(), length);
    return (
      _plain(utf8.decode(bytes.asTypedList(length - 1), allowMalformed: true)),
      null
    );
  }
  var place = pdfium.FPDFLink_GetDest(doc, link);
  if (place == nullptr && action != nullptr) {
    place = pdfium.FPDFAction_GetDest(doc, action);
  }
  if (place == nullptr) return (null, null);
  final page = pdfium.FPDFDest_GetDestPageIndex(doc, place);
  return (null, page < 0 ? null : page);
}

/// Addresses in a PDF hold plain ASCII only.
String _plain(String address) => address.codeUnits.every((c) => c < 128)
    ? address
    : address.replaceAllMapped(
        RegExp(r'[^\x00-\x7F]+'), (m) => Uri.encodeComponent(m[0]!));
