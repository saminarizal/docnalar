import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/files/file_gateway.dart';
import '../../document/data/document_opener.dart';
import '../../document/data/pdf_forms.dart';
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
import '../../../core/l10n.dart';

const pdfMime = 'application/pdf';
const _office = 'application/vnd.openxmlformats-officedocument';

class ToolOutput {
  const ToolOutput(this.name, this.bytes, this.mimeType, this.summary);
  final String name;
  final Uint8List bytes;
  final String mimeType;
  final String summary;
}

/// How PDF pages are rebuilt in Word.
enum WordLayout { auto, exact, flow }

class ToolsState {
  const ToolsState({
    this.tool = Tool.compress,
    this.files = const [],
    this.pageCount = 0,
    this.targetKb = 500,
    this.plan,
    this.level,
    this.wordLayout = WordLayout.auto,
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

  /// Sizes the opened file can get, null when they are not known.
  final CompressionPlan? plan;

  /// The chosen level of [plan], null when [targetKb] decides.
  final int? level;
  final WordLayout wordLayout;
  final String ranges;
  final bool splitAll, fitA4, margin;
  final String? busyLabel;
  final ToolOutput? output;

  bool get isBusy => busyLabel != null;
  SizeOption? get chosenSize =>
      plan?.options.where((o) => o.level == level).firstOrNull;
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
    CompressionPlan? plan,
    int? level,
    WordLayout? wordLayout,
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
        plan: plan ?? state.plan,
        level: targetKb != null ? null : level ?? state.level,
        wordLayout: wordLayout ?? state.wordLayout,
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
  void setLevel(int level) => state = _with(level: level);
  void setWordLayout(WordLayout v) => state = _with(wordLayout: v);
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
      _busy(tr('Membuka berkas…', 'Opening file…'), () async {
        final tool = state.tool;
        final total = picked.fold(
            tool.multiple ? state.totalBytes : 0, (n, f) => n + f.bytes.length);
        if (total > 2 * maxDocumentBytes) {
          throw DocumentException(tr('Ukuran semua berkas melebihi 200 MB.', 'All files together are larger than 200 MB.'));
        }
        if (tool == Tool.compress) return _measure(picked.first);
        var pages = 0;
        for (final f in picked) {
          if (tool.readsPdf && !DocumentOpener.isPdf(f.bytes)) {
            throw DocumentException(tr('${f.name} bukan PDF.', '${f.name} is not a PDF.'));
          }
          if (tool.readsPdf || tool == Tool.jpgToPdf) {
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

  /// Opens the file to compress and works out the sizes to offer.
  Future<void> _measure(PickedDocument file) async {
    final source = await ref.read(documentOpenerProvider).open(file.bytes);
    try {
      ToolsState next(String label, [CompressionPlan? plan]) => ToolsState(
            files: [file],
            pageCount: source.pageCount,
            plan: plan,
            level: plan?.recommended?.level,
            busyLabel: label,
          );
      final label = tr('Menghitung ukuran yang bisa dicapai…',
          'Working out the possible sizes…');
      state = next(label);
      final plan = await const DocumentCompressor().measure(source,
          original: file.bytes, isPdf: DocumentOpener.isPdf(file.bytes));
      state = next(label, plan);
    } finally {
      await source.dispose();
    }
  }

  Future<void> run() => _busy(tr('Memproses…', 'Processing…'), () async {
        final output = await _run();
        final note = await _signatureNote(output);
        state = _with(
            output: note == null
                ? output
                : ToolOutput(output.name, output.bytes, output.mimeType,
                    '${output.summary} $note'));
      });

  /// A digital signature proves that a file is unchanged, so no tool can
  /// carry it over. Only its stamp stays visible.
  Future<String?> _signatureNote(ToolOutput output) async {
    if (output.mimeType != pdfMime && output.mimeType != 'application/zip') {
      return null;
    }
    for (final f in state.files) {
      if (identical(f.bytes, output.bytes) || !DocumentOpener.isPdf(f.bytes)) {
        continue;
      }
      if (await isSigned(f.bytes)) {
        return tr(
            'Dokumen asli memakai tanda tangan digital. Di hasil ini capnya tetap tampil, tetapi tidak bisa diverifikasi lagi. Simpan juga berkas aslinya.',
            'The original has a digital signature. Its stamp is still shown in this copy, but it can no longer be verified. Keep the original file too.');
      }
    }
    return null;
  }

  void _progress(int done, int total) =>
      state = _with(busyLabel: tr('Memproses $done dari $total…', 'Processing $done of $total…'));

  String _name(String suffix, String extension) =>
      exportFileName(state.files.first.name, suffix, extension: extension);

  Future<ToolOutput> _run() async {
    final files = [for (final f in state.files) (f.name, f.bytes)];
    final bytes = files.first.$2;
    switch (state.tool) {
      case Tool.merge:
        if (files.length < 2) {
          throw DocumentException(tr('Tambahkan minimal dua PDF.', 'Add at least two PDFs.'));
        }
        return ToolOutput(_name(tr('gabungan', 'merged'), 'pdf'), await mergePdfs(files),
            pdfMime, tr('${files.length} PDF menjadi satu berkas.', '${files.length} PDFs merged into one file.'));

      case Tool.split when state.splitAll:
        final parts = await splitPages(bytes, onProgress: _progress);
        return _several(parts, 'pdf', tr('${parts.length} berkas PDF dalam satu ZIP.', '${plural(parts.length, 'PDF')} in one ZIP.'));

      case Tool.split:
        final pages = parsePageRanges(state.ranges, state.pageCount);
        return ToolOutput(_name(tr('halaman pilihan', 'selected pages'), 'pdf'),
            await extractPages(bytes, pages), pdfMime, tr('${pages.length} halaman diambil.', '${plural(pages.length, 'page')} taken.'));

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
                : switch (state.wordLayout) {
                    WordLayout.auto => p.isDesigned,
                    WordLayout.exact => true,
                    WordLayout.flow => false,
                  }
                    ? DocxPage.placed(p.width, p.height, p.boxes(), art: p.art)
                    : DocxPage.text(p.width, p.height, p.layout(), art: p.art),
        ]);
        return ToolOutput(_name('Word', 'docx'), docx,
            '$_office.wordprocessingml.document', _editable(pages, tr('halaman', 'page')));

      case Tool.pdfToPowerPoint:
        final pages = await readPages(bytes, onProgress: _progress);
        final pptx = await writePptx([
          for (final p in pages)
            PptxSlide(p.width, p.height,
                blocks: p.isPicture ? const [] : p.boxes(),
                jpeg: p.jpeg,
                art: p.art),
        ]);
        return ToolOutput(_name('PowerPoint', 'pptx'), pptx,
            '$_office.presentationml.presentation', _editable(pages, 'slide'));

      case Tool.pdfToExcel:
        final pages =
            await readPages(bytes, pictures: false, onProgress: _progress);
        final sheets = {
          for (final (i, p) in pages.indexed)
            if (!p.isPicture)
              tr('Halaman ${i + 1}', 'Page ${i + 1}'): buildGrid(p.chars!),
        };
        if (sheets.isEmpty) {
          throw DocumentException(
              tr('PDF ini berisi gambar hasil pindai. Teksnya belum bisa dibaca '
              'karena pengenalan teks (OCR) belum tersedia.', 'This PDF holds scanned images. Its text cannot be read yet, because text recognition (OCR) is not available.'));
        }
        final skipped = pages.length - sheets.length;
        return ToolOutput(
            _name('Excel', 'xlsx'),
            await writeXlsx(sheets),
            '$_office.spreadsheetml.sheet',
            tr('${sheets.length} halaman menjadi ${sheets.length} lembar.'
            '${skipped == 0 ? '' : ' $skipped halaman hasil pindai dilewati.'}', '${plural(sheets.length, 'page')} converted, one sheet each.${skipped == 0 ? '' : ' Skipped ${plural(skipped, 'scanned page')}.'}'));

      case Tool.pdfToJpg:
        final images = await pdfToJpgs(bytes, onProgress: _progress);
        if (images.length == 1) {
          return ToolOutput(_name(tr('halaman 1', 'page 1'), 'jpg'), images.first,
              'image/jpeg', tr('1 halaman menjadi JPG.', '1 page saved as JPG.'));
        }
        return _several(images, 'jpg', tr('${images.length} JPG dalam satu ZIP.', '${images.length} JPGs in one ZIP.'));

      case Tool.jpgToPdf:
        final pdf = await imagesToPdf(files,
            size: state.fitA4 ? ImagePageSize.a4 : ImagePageSize.image,
            margin: state.margin,
            onProgress: _progress);
        return ToolOutput(_name('PDF', 'pdf'), pdf, pdfMime,
            tr('${files.length} gambar menjadi ${files.length} halaman.', '${plural(files.length, 'picture')} converted, one page each.'));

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
        _name(tr('halaman ${'${i + 1}'.padLeft(3, '0')}', 'page ${'${i + 1}'.padLeft(3, '0')}'), extension): part,
    });
    return ToolOutput(
        _name(tr('per halaman', 'by page'), 'zip'), zip, 'application/zip', summary);
  }

  Future<ToolOutput> _fromOffice(Uint8List bytes, OfficeKind kind) async {
    final result = await officeToPdf(bytes, kind);
    return ToolOutput(
        _name('PDF', 'pdf'),
        result.bytes,
        pdfMime,
        result.skipped == 0
            ? tr('Berkas sudah menjadi PDF. Periksa tata letaknya sebelum dikirim.', 'The file is now a PDF. Check its layout before you send it.')
            : tr('Berkas sudah menjadi PDF. ${result.skipped} grafik atau gambar '
                'tidak didukung dan tidak ikut.', 'The file is now a PDF. ${result.skipped} unsupported charts or pictures were left out.'));
  }

  String _editable(List<PageContent> pages, String unit) {
    final pictures = pages.where((p) => p.isPicture).length;
    if (pictures == 0) {
      return tr('${pages.length} $unit berisi teks yang bisa disunting.', '${plural(pages.length, unit)} with editable text.');
    }
    if (pictures == pages.length) {
      return tr('PDF ini berisi gambar hasil pindai. Halamannya masuk sebagai '
          'gambar, jadi teksnya belum bisa disunting.', 'This PDF holds scanned images. Its pages were added as pictures, so the text cannot be edited yet.');
    }
    return tr('${pages.length - pictures} $unit bisa disunting. $pictures halaman '
        'hasil pindai masuk sebagai gambar.', '${plural(pages.length - pictures, unit)} editable. ${plural(pictures, 'scanned page')} added as pictures.');
  }

  Future<ToolOutput> _compress(Uint8List bytes) async {
    final target = state.targetKb * 1024;
    final source = await ref.read(documentOpenerProvider).open(bytes);
    final isPdf = DocumentOpener.isPdf(bytes);
    final level = state.chosenSize?.level;
    const compressor = DocumentCompressor();
    final CompressionResult result;
    try {
      result = level != null
          ? await compressor.compressAt(source,
              original: bytes,
              isPdf: isPdf,
              level: level,
              onProgress: _progress)
          : await compressor.compress(source,
              original: bytes,
              isPdf: isPdf,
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
          : _name(tr('kompres', 'compressed'), result.isPdf ? 'pdf' : 'jpg'),
      result.bytes,
      result.isPdf ? pdfMime : 'image/*',
      result.unchanged
          ? tr('Berkas ini sudah $before, di bawah target. Isinya tidak diubah.', 'This file is already $before, below the target. It was not changed.')
          : result.reachedTarget
              ? tr('Dari $before menjadi $after.', 'From $before to $after.')
              : tr('Dari $before menjadi $after. Ini ukuran terkecil yang masih '
                  'terbaca, jadi target ${formatBytes(target)} tidak tercapai.', 'From $before to $after. This is the smallest readable size, so the ${formatBytes(target)} target was not reached.'),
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
