import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as img;
import 'package:pdfium_dart/pdfium_dart.dart';
import 'package:pdfrx/pdfrx.dart' show Pdfrx, PdfrxEntryFunctions;

import '../../../core/l10n.dart';
import '../../document/domain/document_source.dart';
import '../domain/text_layout.dart';

/// Everything on a page that is not text: frames, logos, photos, lines.
class PageArt {
  const PageArt(this.bytes, this.isPng, this.left, this.top, this.width, this.height);
  final Uint8List bytes;
  final bool isPng;

  /// Place on the page, in points from the top left.
  final double left, top, width, height;
}

class RawPage {
  const RawPage(this.width, this.height, this.chars, this.art, {required this.hiddenText});
  final double width, height;
  final List<PlacedChar> chars;
  final PageArt? art;

  /// True for a scan with an invisible text layer.
  final bool hiddenText;
}

/// Reads text with its look, and the artwork without the text, straight from
/// PDFium. Works on a private copy, so nothing else sees the removed text.
class PdfPageReader {
  PdfPageReader._(this._handles);
  final (int, int) _handles;

  static Future<PdfPageReader> open(Uint8List pdf) async {
    final handles =
        await PdfrxEntryFunctions.instance.compute(_open, pdf);
    if (handles == null) {
      throw DocumentException(tr('PDF ini tidak bisa dibaca.', 'This PDF cannot be read.'));
    }
    return PdfPageReader._(handles);
  }

  Future<RawPage> read(int index, {required bool art}) =>
      PdfrxEntryFunctions.instance.compute(_read, (_handles.$1, index, art));

  Future<void> close() =>
      PdfrxEntryFunctions.instance.compute(_close, _handles);
}

// Below runs in the PDFium worker of pdfrx, the only place that may call it.

PDFium? _loaded;
PDFium get _pdfium =>
    _loaded ??= getPdfium(modulePath: Pdfrx.pdfiumModulePath);

(int, int)? _open(Uint8List pdf) {
  final data = malloc<Uint8>(pdf.length);
  data.asTypedList(pdf.length).setAll(0, pdf);
  final doc =
      _pdfium.FPDF_LoadMemDocument64(data.cast(), pdf.length, nullptr);
  if (doc == nullptr) {
    malloc.free(data);
    return null;
  }
  return (doc.address, data.address);
}

void _close((int, int) handles) {
  _pdfium.FPDF_CloseDocument(Pointer.fromAddress(handles.$1));
  malloc.free(Pointer<Uint8>.fromAddress(handles.$2));
}

const _invisible = 3, _textObject = 1, _formObject = 5;

class _Char {
  _Char(this.text, this.left, this.top, this.right, this.bottom, this.base,
      this.size, this.color, this.name, this.flags, this.weight, this.font);
  final String text;
  final double left, top, right, bottom, base, size;
  final String color, name;
  final int flags, weight, font;
}

RawPage _read((int, int, bool) message) {
  final (doc, index, withArt) = message;
  final page = _pdfium.FPDF_LoadPage(Pointer.fromAddress(doc), index);
  if (page == nullptr) {
    throw StateError('Page ${index + 1} cannot be loaded');
  }
  try {
    final width = _pdfium.FPDF_GetPageWidthF(page);
    final height = _pdfium.FPDF_GetPageHeightF(page);
    final (chars, keep, hidden) = _chars(page, width, height);

    Map<int, bool> bold = const {};
    PageArt? art;
    if (withArt && !hidden) {
      final scale = math.min(200 / 72, 2600 / math.max(width, height));
      final w = math.max(1, (width * scale).round());
      final h = math.max(1, (height * scale).round());
      // Fonts drawn as shapes (Type 3) do not say whether they are bold.
      final nameless = chars
          .whereType<_Char>()
          .any((c) => c.name.isEmpty && c.weight <= 0);
      final full = nameless ? _render(page, w, h) : null;
      _removeText(page, keep);
      if (_pdfium.FPDFPage_CountObjects(page) > 0 || nameless) {
        final rest = _render(page, w, h);
        if (full != null) bold = _boldFonts(chars, full, rest, w, h, scale);
        art = _crop(rest, w, h, scale);
      }
    }
    return RawPage(width, height, [
      for (final c in chars)
        if (c is _Char)
          PlacedChar(c.text, c.left, c.top, c.right, c.bottom,
              base: c.base,
              style: (
                size: (c.size * 2).round() / 2,
                color: c.color,
                bold: c.weight >= 600 ||
                    _boldName.hasMatch(c.name) ||
                    (bold[c.font] ?? false),
                italic: c.flags & 64 != 0 || _italicName.hasMatch(c.name),
                family: _family(c.name, c.flags),
              ))
        else
          PlacedChar(c as String, 0, 0, 0, 0),
    ], art, hiddenText: hidden);
  } finally {
    _pdfium.FPDF_ClosePage(page);
  }
}

final _boldName = RegExp('bold|black|heavy|demi', caseSensitive: false);
final _italicName = RegExp('italic|oblique', caseSensitive: false);

/// Fonts that Office can be expected to have, by their name in a PDF.
const _known = {
  'calibri': 'Calibri', 'cambria': 'Cambria', 'georgia': 'Georgia', //
  'verdana': 'Verdana', 'tahoma': 'Tahoma', 'trebuchet': 'Trebuchet MS',
  'segoeui': 'Segoe UI', 'garamond': 'Garamond', 'comicsans': 'Comic Sans MS',
  'arialnarrow': 'Arial Narrow', 'consolas': 'Consolas',
};
final _serif = RegExp(
    r'times|(?<!sans)serif|roman|tinos|book|palatino|minion|century|garamond|cmr|lmroman');

String _family(String name, int flags) {
  final plain = name.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  for (final e in _known.entries) {
    if (plain.contains(e.key)) return e.value;
  }
  if (flags & 1 != 0 || plain.contains('courier') || plain.contains('mono')) {
    return 'Courier New';
  }
  if (plain.contains('arial') || plain.contains('helvetica') || plain.contains('sans')) {
    return 'Arial';
  }
  return flags & 2 != 0 || _serif.hasMatch(plain) ? 'Times New Roman' : 'Arial';
}

/// Characters in reading order; white space is a plain string. Also the text
/// objects that must stay part of the artwork, and whether the text is hidden.
(List<Object>, Set<int>, bool) _chars(
    FPDF_PAGE page, double width, double height) {
  final text = _pdfium.FPDFText_LoadPage(page);
  if (text == nullptr) return (const [], const {}, false);
  return using((arena) {
    final box = arena<Double>(6);
    final device = arena<Int>(2);
    final flags = arena<Int>();
    final rgba = arena<UnsignedInt>(4);
    final matrix = arena<FS_MATRIX>();
    const nameSize = 256;
    final name = arena<Uint8>(nameSize);
    (double, double) place(double x, double y) {
      _pdfium.FPDF_PageToDevice(page, 0, 0, (width * 100).round(),
          (height * 100).round(), 0, x, y, device, device + 1);
      return (device[0] / 100, device[1] / 100);
    }

    final count = _pdfium.FPDFText_CountChars(text);
    final objects = List.filled(count, 0);
    final keep = <int>{};
    for (var i = 0; i < count; i++) {
      final object = _pdfium.FPDFText_GetTextObject(text, i).address;
      objects[i] = object;
      if (object == 0 || keep.contains(object)) continue;
      final code = _pdfium.FPDFText_GetUnicode(text, i);
      if (code <= 32) continue;
      // Slanted text and unreadable codes stay in the picture of the page.
      if (_pdfium.FPDFText_HasUnicodeMapError(text, i) == 1) keep.add(object);
      if (_pdfium.FPDFText_GetCharOrigin(text, i, box, box + 1) != 0 &&
          _pdfium.FPDFText_GetMatrix(text, i, matrix) != 0) {
        final (x0, y0) = place(box[0], box[1]);
        final m = matrix.ref;
        final length = math.sqrt(m.a * m.a + m.b * m.b);
        if (length > 0) {
          final (x1, y1) = place(
              box[0] + m.a / length * 100, box[1] + m.b / length * 100);
          if (x1 - x0 < 99 || (y1 - y0).abs() > 8) keep.add(object);
        }
      }
    }

    final visible = <Object>[], hidden = <Object>[];
    var seen = 0, unseen = 0;
    for (var i = 0; i < count; i++) {
      var code = _pdfium.FPDFText_GetUnicode(text, i);
      if (code == 2) code = 0x2D; // Hyphen at the end of a line
      if (code == 10 || code == 13 || code == 32 || code == 9 || code == 0xA0) {
        final space = code == 10 || code == 13 ? '\n' : ' ';
        visible.add(space);
        hidden.add(space);
        continue;
      }
      final object = objects[i];
      if (code < 32 || code == 0xFFFE || code == 0xFFFF || keep.contains(object)) {
        continue;
      }
      _pdfium.FPDFText_GetCharBox(text, i, box, box + 1, box + 2, box + 3);
      final (xa, ya) = place(box[0], box[3]);
      final (xb, yb) = place(box[1], box[2]);
      _pdfium.FPDFText_GetCharOrigin(text, i, box + 4, box + 5);
      final (_, base) = place(box[4], box[5]);
      final top = math.min(ya, yb), bottom = math.max(ya, yb);

      var size = _pdfium.FPDFText_GetFontSize(text, i);
      if (_pdfium.FPDFText_GetMatrix(text, i, matrix) != 0) {
        final m = matrix.ref;
        size *= math.sqrt(m.c * m.c + m.d * m.d);
      }
      if (!size.isFinite || size < 1 || size > 800) size = (bottom - top) * 1.05;
      _pdfium.FPDFText_GetFillColor(
          text, i, rgba, rgba + 1, rgba + 2, rgba + 3);
      flags.value = 0;
      final length = _pdfium.FPDFText_GetFontInfo(
          text, i, name.cast(), nameSize, flags);
      final font = object == 0
          ? 0
          : _pdfium.FPDFTextObj_GetFont(Pointer.fromAddress(object)).address;
      final char = _Char(
        String.fromCharCode(code),
        math.min(xa, xb),
        top,
        math.max(xa, xb),
        bottom,
        base,
        size,
        [for (var k = 0; k < 3; k++) (rgba[k] & 255).toRadixString(16).padLeft(2, '0')]
            .join()
            .toUpperCase(),
        length > 1 && length <= nameSize
            ? String.fromCharCodes(name.asTypedList(length - 1))
            : '',
        flags.value,
        _pdfium.FPDFText_GetFontWeight(text, i),
        font,
      );
      final isHidden = object != 0 &&
          _pdfium.FPDFTextObj_GetTextRenderMode(Pointer.fromAddress(object))
                  .value ==
              _invisible;
      if (isHidden) {
        hidden.add(char);
        unseen++;
      } else {
        visible.add(char);
        seen++;
      }
    }
    _pdfium.FPDFText_ClosePage(text);
    final scan = seen < 8 && unseen >= 8;
    return (scan ? hidden : visible, keep, scan);
  });
}

void _removeText(FPDF_PAGE page, Set<int> keep) {
  void strip(FPDF_PAGEOBJECT form) {
    for (var i = _pdfium.FPDFFormObj_CountObjects(form) - 1; i >= 0; i--) {
      final o = _pdfium.FPDFFormObj_GetObject(form, i);
      final type = _pdfium.FPDFPageObj_GetType(o);
      if (type == _formObject) strip(o);
      if (type == _textObject &&
          !keep.contains(o.address) &&
          _pdfium.FPDFFormObj_RemoveObject(form, o) != 0) {
        _pdfium.FPDFPageObj_Destroy(o);
      }
    }
  }

  for (var i = _pdfium.FPDFPage_CountObjects(page) - 1; i >= 0; i--) {
    final o = _pdfium.FPDFPage_GetObject(page, i);
    final type = _pdfium.FPDFPageObj_GetType(o);
    if (type == _formObject) strip(o);
    if (type == _textObject &&
        !keep.contains(o.address) &&
        _pdfium.FPDFPage_RemoveObject(page, o) != 0) {
      _pdfium.FPDFPageObj_Destroy(o);
    }
  }
}

/// RGBA pixels on white, four bytes each without padding.
Uint8List _render(FPDF_PAGE page, int w, int h) {
  const bgra = 4, annotations = 1, rgbaOrder = 16;
  final pixels = malloc<Uint8>(w * h * 4);
  try {
    pixels.asTypedList(w * h * 4).fillRange(0, w * h * 4, 255);
    final bitmap =
        _pdfium.FPDFBitmap_CreateEx(w, h, bgra, pixels.cast(), w * 4);
    _pdfium.FPDF_RenderPageBitmap(
        bitmap, page, 0, 0, w, h, 0, annotations | rgbaOrder);
    _pdfium.FPDFBitmap_Destroy(bitmap);
    return Uint8List.fromList(pixels.asTypedList(w * h * 4));
  } finally {
    malloc.free(pixels);
  }
}

/// Tells bold fonts by the thickness of their strokes: about 0.09 of the
/// font size for regular type and 0.14 or more for bold.
Map<int, bool> _boldFonts(List<Object> chars, Uint8List full, Uint8List rest,
    int w, int h, double scale) {
  final strokes = <int, List<double>>{};
  final measured = <int, int>{};
  for (final c in chars.whereType<_Char>()) {
    if (c.name.isNotEmpty || c.weight > 0 || c.size < 6) continue;
    final n = measured[c.font] = (measured[c.font] ?? 0) + 1;
    if (n > 120) continue;
    final x0 = (c.left * scale).floor().clamp(0, w - 1);
    final x1 = (c.right * scale).ceil().clamp(0, w - 1);
    final y0 = (c.top * scale).floor().clamp(0, h - 1);
    final y1 = (c.bottom * scale).ceil().clamp(0, h - 1);
    int ink(int x, int y) {
      final i = (y * w + x) * 4;
      return (full[i] - rest[i]).abs() +
          (full[i + 1] - rest[i + 1]).abs() +
          (full[i + 2] - rest[i + 2]).abs();
    }

    var most = 0;
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        most = math.max(most, ink(x, y));
      }
    }
    if (most < 60) continue;
    final list = strokes[c.font] ??= [];
    for (var y = y0; y <= y1; y++) {
      var run = 0.0;
      for (var x = x0; x <= x1 + 1; x++) {
        final v = x <= x1 ? ink(x, y) / most : 0.0;
        if (v > .08) {
          run += v;
        } else if (run > 0) {
          list.add(run / scale / c.size);
          run = 0;
        }
      }
    }
  }
  return {
    for (final e in strokes.entries)
      if (e.value.isNotEmpty)
        e.key: (e.value..sort())[e.value.length ~/ 2] > .118,
  };
}

PageArt? _crop(Uint8List pixels, int w, int h, double scale) {
  var x0 = w, y0 = h, x1 = -1, y1 = -1;
  for (var y = 0, i = 0; y < h; y++) {
    for (var x = 0; x < w; x++, i += 4) {
      if (pixels[i] < 250 || pixels[i + 1] < 250 || pixels[i + 2] < 250) {
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        y1 = y;
      }
    }
  }
  if (x1 < 0) return null;
  final cw = x1 - x0 + 1, ch = y1 - y0 + 1;
  final rgb = Uint8List(cw * ch * 3);
  for (var y = 0, o = 0; y < ch; y++) {
    var i = ((y + y0) * w + x0) * 4;
    for (var x = 0; x < cw; x++, i += 4) {
      rgb[o++] = pixels[i];
      rgb[o++] = pixels[i + 1];
      rgb[o++] = pixels[i + 2];
    }
  }
  final picture = img.Image.fromBytes(
      width: cw, height: ch, bytes: rgb.buffer, numChannels: 3);
  var bytes = img.encodePng(picture);
  var isPng = true;
  // Photos are far smaller as JPEG; lines and codes stay sharp as PNG.
  if (bytes.length > 400 * 1024) {
    final jpeg = img.encodeJpg(picture, quality: 88);
    if (jpeg.length < bytes.length * .6) {
      bytes = jpeg;
      isPng = false;
    }
  }
  return PageArt(
      bytes, isPng, x0 / scale, y0 / scale, cw / scale, ch / scale);
}
