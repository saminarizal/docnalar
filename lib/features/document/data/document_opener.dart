import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart';

import '../domain/document_source.dart';
import 'pdf_forms.dart';
import '../../../core/l10n.dart';

const maxDocumentBytes = 100 * 1024 * 1024;
const maxPages = 200;

class DocumentOpener {
  const DocumentOpener();

  Future<DocumentSource> open(Uint8List bytes) async {
    if (bytes.isEmpty) throw DocumentException(tr('Berkas ini kosong.', 'This file is empty.'));
    if (bytes.length > maxDocumentBytes) {
      throw DocumentException(tr('Ukuran berkas melebihi 100 MB.', 'The file is larger than 100 MB.'));
    }
    // Decide by content, not by file extension.
    return isPdf(bytes) ? _openPdf(bytes) : _openImage(bytes);
  }

  static bool isPdf(Uint8List b) {
    const magic = [0x25, 0x50, 0x44, 0x46]; // %PDF
    final limit = math.min(b.length - magic.length, 1024);
    for (var i = 0; i <= limit; i++) {
      if (b[i] == magic[0] &&
          b[i + 1] == magic[1] &&
          b[i + 2] == magic[2] &&
          b[i + 3] == magic[3]) {
        return true;
      }
    }
    return false;
  }

  Future<DocumentSource> _openPdf(Uint8List bytes) async {
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openData(
          await drawFormFields(bytes, onlyLost: true));
    } on Object {
      throw DocumentException(
          tr('PDF tidak bisa dibuka. Berkas mungkin rusak atau dilindungi kata sandi.', 'The PDF cannot be opened. It may be damaged or password-protected.'));
    }
    if (doc.pages.isEmpty || doc.pages.length > maxPages) {
      final n = doc.pages.length;
      await doc.dispose();
      throw DocumentException(n == 0
          ? tr('PDF ini tidak memiliki halaman.', 'This PDF has no pages.')
          : tr('PDF ini memiliki $n halaman. Batasnya $maxPages halaman.', 'This PDF has $n pages. The limit is $maxPages pages.'));
    }
    return _PdfSource(doc);
  }

  Future<DocumentSource> _openImage(Uint8List bytes) async {
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      descriptor.dispose();
      buffer.dispose();
      // Read the size from a decoded frame, which has the EXIF rotation applied.
      final probe = await _decode(bytes, 512);
      final ratio = probe.width / probe.height;
      probe.dispose();
      return _ImageSource(bytes, ratio);
    } on Object {
      throw DocumentException(
          tr('Format berkas tidak didukung. Gunakan PDF, JPG, PNG, atau WebP.', 'This file type is not supported. Use PDF, JPG, PNG or WebP.'));
    }
  }
}

Future<ui.Image> _decode(Uint8List bytes, int longEdge) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      final f = math.min(1.0, longEdge / math.max(w, h));
      return ui.TargetImageSize(
        width: math.max(1, (w * f).round()),
        height: math.max(1, (h * f).round()),
      );
    },
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}

class _ImageSource implements DocumentSource {
  _ImageSource(this._bytes, this._ratio);

  final Uint8List _bytes;
  final double _ratio;

  @override
  int get pageCount => 1;

  /// Fits the image on an A4 long edge.
  @override
  ui.Size pageSize(int index) =>
      _ratio >= 1 ? ui.Size(842, 842 / _ratio) : ui.Size(842 * _ratio, 842);

  @override
  Future<ui.Image> renderPage(int index, {required int longEdge}) =>
      _decode(_bytes, longEdge);

  @override
  Future<void> dispose() async {}
}

class _PdfSource implements DocumentSource {
  _PdfSource(this._doc);

  final PdfDocument _doc;

  @override
  int get pageCount => _doc.pages.length;

  @override
  ui.Size pageSize(int index) =>
      ui.Size(_doc.pages[index].width, _doc.pages[index].height);

  @override
  Future<ui.Image> renderPage(int index, {required int longEdge}) async {
    final page = _doc.pages[index];
    final f = longEdge / math.max(page.width, page.height);
    final rendered = await page.render(
      fullWidth: page.width * f,
      fullHeight: page.height * f,
      backgroundColor: 0xFFFFFFFF,
    );
    if (rendered == null) {
      throw DocumentException(tr('Halaman ${index + 1} tidak bisa ditampilkan.', 'Page ${index + 1} cannot be shown.'));
    }
    final img.Image raster;
    try {
      raster = rendered.createImageNF().convert(numChannels: 4);
    } finally {
      rendered.dispose();
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      raster.getBytes(order: img.ChannelOrder.rgba),
      raster.width,
      raster.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  @override
  Future<void> dispose() => _doc.dispose();
}
