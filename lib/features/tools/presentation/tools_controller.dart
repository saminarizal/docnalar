import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/files/file_gateway.dart';
import '../../document/data/document_opener.dart';
import '../../document/domain/document_source.dart';
import '../data/document_compressor.dart';
import '../data/docx_writer.dart';
import '../data/office_to_pdf.dart';
import '../data/pdf_text_reader.dart';
import '../data/pdf_tools.dart';
import '../data/pptx_writer.dart';
import '../data/xlsx_writer.dart';
import '../domain/compression_plan.dart';
import '../domain/page_ranges.dart';
import '../domain/text_grid.dart';
import '../domain/tool.dart';

const pdfMime = 'application/pdf';
const _office = 'application/vnd.openxmlformats-officedocument';

class ToolOutput {
  const ToolOutput(this.name, this.bytes, this.mimeType, this.summary);
  final String name;
  final Uint8List bytes;
  final String mimeType;
  final String summary;
}

class ToolsState {
  const ToolsState({
    this.tool = Tool.compress,
    this.files = const [],
    this.pageCount = 0,
    this.targetKb = 500,
    this.ranges = '',
    this.splitAll = false,
    this.fitA4 = true,
    this.margin = true,
    this.busyLabel,
    this.output,
  });

  final Tool tool;
  final List<PickedDocument> files;

  /// Pages of a single opened PDF or image, 0 when not known.
  final int pageCount;
  final int targetKb;
  final String ranges;
  final bool splitAll, fitA4, margin;
  final String? busyLabel;
  final ToolOutput? output;

  bool get isBusy => busyLabel != null;
  int get totalBytes => files.fold(0, (n, f) => n + f.bytes.length);
}

final toolsProvider =
    NotifierProvider<ToolsController, ToolsState>(ToolsController.new);

class ToolsController extends Notifier<ToolsState> {
  @override
  ToolsState build() => const ToolsState();

  /// Any change of input drops the previous result.
  ToolsState _with({
    List<PickedDocument>? files,
    int? pageCount,
    int? targetKb,
    String? ranges,
    bool? splitAll,
    bool? fitA4,
    bool? margin,
    String? busyLabel,
    ToolOutput? output,
  }) =>
      ToolsState(
        tool: state.tool,
        files: files ?? state.files,
        pageCount: pageCount ?? state.pageCount,
        targetKb: targetKb ?? state.targetKb,
        ranges: ranges ?? state.ranges,
        splitAll: splitAll ?? state.splitAll,
        fitA4: fitA4 ?? state.fitA4,
        margin: margin ?? state.margin,
        busyLabel: busyLabel,
        output: output,
      );

  void start(Tool tool) => state = ToolsState(tool: tool);
  void clear() => start(state.tool);
  void setTarget(int kb) => state = _with(targetKb: kb);
  void setRanges(String v) => state = _with(ranges: v);
  void setSplitAll(bool v) => state = _with(splitAll: v);
  void setFitA4(bool v) => state = _with(fitA4: v);
  void setMargin(bool v) => state = _with(margin: v);

  void remove(int i) => state = _with(files: [...state.files]..removeAt(i));

  void moveUp(int i) {
    final files = [...state.files];
    files.insert(i - 1, files.removeAt(i));
    state = _with(files: files);
  }

  Future<void> pick() async {
    final tool = state.tool;
    final picked = await ref
        .read(fileGatewayProvider)
        .pickTyped(tool.extensions, multiple: tool.multiple);
    if (picked.isNotEmpty) await add(picked);
  }

  Future<void> add(List<PickedDocument> picked) =>
      _busy('Membuka berkas…', () async {
        final tool = state.tool;
        final total = picked.fold(
            tool.multiple ? state.totalBytes : 0, (n, f) => n + f.bytes.length);
        if (total > 2 * maxDocumentBytes) {
          throw const DocumentException('Ukuran semua berkas melebihi 200 MB.');
        }
        var pages = 0;
        for (final f in picked) {
          if (tool.readsPdf && !DocumentOpener.isPdf(f.bytes)) {
            throw DocumentException('${f.name} bukan PDF.');
          }
          if (tool.readsPdf || tool == Tool.compress || tool == Tool.jpgToPdf) {
            final source =
                await ref.read(documentOpenerProvider).open(f.bytes);
            pages += source.pageCount;
            await source.dispose();
          }
        }
        state = tool.multiple
            ? _with(
                files: [...state.files, ...picked],
                pageCount: state.pageCount + pages)
            : _with(files: picked, pageCount: pages);
      });

  Future<void> run() => _busy('Memproses…', () async {
        final output = await _run();
        state = _with(output: output);
      });

  void _progress(int done, int total) =>
      state = _with(busyLabel: 'Memproses $done dari $total…');

  String _name(String suffix, String extension) =>
      exportFileName(state.files.first.name, suffix, extension: extension);

  Future<ToolOutput> _run() async {
    final files = [for (final f in state.files) (f.name, f.bytes)];
    final bytes = files.first.$2;
    switch (state.tool) {
      case Tool.merge:
        if (files.length < 2) {
          throw const DocumentException('Tambahkan minimal dua PDF.');
        }
        return ToolOutput(_name('gabungan', 'pdf'), await mergePdfs(files),
            pdfMime, '${files.length} PDF menjadi satu berkas.');

      case Tool.split when state.splitAll:
        final parts = await splitPages(bytes, onProgress: _progress);
        return _several(parts, 'pdf', '${parts.length} berkas PDF dalam satu ZIP.');

      case Tool.split:
        final pages = parsePageRanges(state.ranges, state.pageCount);
        return ToolOutput(_name('halaman pilihan', 'pdf'),
            await extractPages(bytes, pages), pdfMime, '${pages.length} halaman diambil.');

      case Tool.compress:
        return _compress(bytes);

      case Tool.edit:
        throw StateError('Edit has its own page');

      case Tool.pdfToWord:
        final pages = await readPages(bytes, onProgress: _progress);
        final docx = await writeDocx([
          for (final p in pages)
            p.isPicture
                ? DocxPage.picture(p.width, p.height, p.jpeg!)
                : DocxPage.text(p.width, p.height, p.layout()),
        ]);
        return ToolOutput(_name('Word', 'docx'), docx,
            '$_office.wordprocessingml.document', _editable(pages, 'halaman'));

      case Tool.pdfToPowerPoint:
        final pages = await readPages(bytes, onProgress: _progress);
        final pptx = await writePptx([
          for (final p in pages)
            PptxSlide(p.width, p.height,
                blocks: p.isPicture ? const [] : p.layout().blocks,
                jpeg: p.jpeg),
        ]);
        return ToolOutput(_name('PowerPoint', 'pptx'), pptx,
            '$_office.presentationml.presentation', _editable(pages, 'slide'));

      case Tool.pdfToExcel:
        final pages =
            await readPages(bytes, pictures: false, onProgress: _progress);
        final sheets = {
          for (final (i, p) in pages.indexed)
            if (!p.isPicture)
              'Halaman ${i + 1}': p.chars != null
                  ? buildGrid(p.chars!)
                  : [for (final l in p.plainLines!) l.split('\t')],
        };
        if (sheets.isEmpty) {
          throw const DocumentException(
              'PDF ini berisi gambar hasil pindai. Teksnya belum bisa dibaca '
              'karena pengenalan teks (OCR) belum tersedia.');
        }
        final skipped = pages.length - sheets.length;
        return ToolOutput(
            _name('Excel', 'xlsx'),
            await writeXlsx(sheets),
            '$_office.spreadsheetml.sheet',
            '${sheets.length} halaman menjadi ${sheets.length} lembar.'
            '${skipped == 0 ? '' : ' $skipped halaman hasil pindai dilewati.'}');

      case Tool.pdfToJpg:
        final images = await pdfToJpgs(bytes, onProgress: _progress);
        if (images.length == 1) {
          return ToolOutput(_name('halaman 1', 'jpg'), images.first,
              'image/jpeg', '1 halaman menjadi JPG.');
        }
        return _several(images, 'jpg', '${images.length} JPG dalam satu ZIP.');

      case Tool.jpgToPdf:
        final pdf = await imagesToPdf(files,
            size: state.fitA4 ? ImagePageSize.a4 : ImagePageSize.image,
            margin: state.margin,
            onProgress: _progress);
        return ToolOutput(_name('PDF', 'pdf'), pdf, pdfMime,
            '${files.length} gambar menjadi ${files.length} halaman.');

      case Tool.wordToPdf:
        return _fromOffice(bytes, OfficeKind.word);
      case Tool.powerPointToPdf:
        return _fromOffice(bytes, OfficeKind.powerPoint);
      case Tool.excelToPdf:
        return _fromOffice(bytes, OfficeKind.excel);
    }
  }

  Future<ToolOutput> _several(
      List<Uint8List> parts, String extension, String summary) async {
    final zip = await zipFiles({
      for (final (i, part) in parts.indexed)
        _name('halaman ${'${i + 1}'.padLeft(3, '0')}', extension): part,
    });
    return ToolOutput(
        _name('per halaman', 'zip'), zip, 'application/zip', summary);
  }

  Future<ToolOutput> _fromOffice(Uint8List bytes, OfficeKind kind) async {
    final result = await officeToPdf(bytes, kind);
    return ToolOutput(
        _name('PDF', 'pdf'),
        result.bytes,
        pdfMime,
        result.skipped == 0
            ? 'Berkas sudah menjadi PDF. Periksa tata letaknya sebelum dikirim.'
            : 'Berkas sudah menjadi PDF. ${result.skipped} grafik atau gambar '
                'tidak didukung dan tidak ikut.');
  }

  String _editable(List<PageContent> pages, String unit) {
    final pictures = pages.where((p) => p.isPicture).length;
    if (pictures == 0) {
      return '${pages.length} $unit berisi teks yang bisa disunting.';
    }
    if (pictures == pages.length) {
      return 'PDF ini berisi gambar hasil pindai. Halamannya masuk sebagai '
          'gambar, jadi teksnya belum bisa disunting.';
    }
    return '${pages.length - pictures} $unit bisa disunting. $pictures halaman '
        'hasil pindai masuk sebagai gambar.';
  }

  Future<ToolOutput> _compress(Uint8List bytes) async {
    final target = state.targetKb * 1024;
    final source = await ref.read(documentOpenerProvider).open(bytes);
    final CompressionResult result;
    try {
      result = await const DocumentCompressor().compress(source,
          original: bytes,
          isPdf: DocumentOpener.isPdf(bytes),
          targetBytes: target,
          onProgress: _progress);
    } finally {
      await source.dispose();
    }
    final before = formatBytes(bytes.length);
    final after = formatBytes(result.bytes.length);
    return ToolOutput(
      result.unchanged
          ? state.files.first.name
          : _name('kompres', result.isPdf ? 'pdf' : 'jpg'),
      result.bytes,
      result.isPdf ? pdfMime : 'image/*',
      result.unchanged
          ? 'Berkas ini sudah $before, di bawah target. Isinya tidak diubah.'
          : result.reachedTarget
              ? 'Dari $before menjadi $after.'
              : 'Dari $before menjadi $after. Ini ukuran terkecil yang masih '
                  'terbaca, jadi target ${formatBytes(target)} tidak tercapai.',
    );
  }

  Future<bool> save() {
    final o = state.output!;
    return ref.read(fileGatewayProvider).saveAs(o.name, o.bytes);
  }

  Future<void> share(Rect origin) {
    final o = state.output!;
    return ref
        .read(fileGatewayProvider)
        .share(o.name, o.bytes, origin: origin, mimeType: o.mimeType);
  }

  Future<void> _busy(String label, Future<void> Function() work) async {
    state = _with(busyLabel: label);
    try {
      await work();
    } finally {
      state = _with(output: state.output);
    }
  }
}
