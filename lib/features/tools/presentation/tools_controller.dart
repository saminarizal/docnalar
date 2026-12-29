import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/files/file_gateway.dart';
import '../../document/data/document_opener.dart';
import '../data/document_compressor.dart';
import '../data/pdf_to_word_converter.dart';
import '../domain/compression_plan.dart';

enum Tool { compress, word }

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
    this.file,
    this.pageCount = 0,
    this.targetKb = 500,
    this.busyLabel,
    this.output,
  });

  final Tool tool;
  final PickedDocument? file;
  final int pageCount;
  final int targetKb;
  final String? busyLabel;
  final ToolOutput? output;

  bool get isPdf => file != null && DocumentOpener.isPdf(file!.bytes);
}

final toolsProvider =
    NotifierProvider<ToolsController, ToolsState>(ToolsController.new);

class ToolsController extends Notifier<ToolsState> {
  static const _docx =
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document';

  @override
  ToolsState build() => const ToolsState();

  ToolsState _with({
    Tool? tool,
    PickedDocument? file,
    int? pageCount,
    int? targetKb,
    String? busyLabel,
    ToolOutput? output,
  }) =>
      ToolsState(
        tool: tool ?? state.tool,
        file: file ?? state.file,
        pageCount: pageCount ?? state.pageCount,
        targetKb: targetKb ?? state.targetKb,
        busyLabel: busyLabel,
        output: output,
      );

  void setTool(Tool tool) => state = _with(tool: tool);
  void setTarget(int kb) => state = _with(targetKb: kb);
  void clear() =>
      state = ToolsState(tool: state.tool, targetKb: state.targetKb);

  Future<void> open(PickedDocument picked) => _busy('Membuka dokumen…', () async {
        final source =
            await ref.read(documentOpenerProvider).open(picked.bytes);
        final pages = source.pageCount;
        await source.dispose();
        state = _with(file: picked, pageCount: pages);
      });

  Future<void> run() =>
      state.tool == Tool.compress ? _compress() : _toWord();

  Future<void> _compress() => _busy('Mengompres…', () async {
        final file = state.file!;
        final target = state.targetKb * 1024;
        final source = await ref.read(documentOpenerProvider).open(file.bytes);
        final CompressionResult result;
        try {
          result = await const DocumentCompressor().compress(
            source,
            original: file.bytes,
            isPdf: state.isPdf,
            targetBytes: target,
            onProgress: (done, total) => state =
                _with(busyLabel: 'Mengompres halaman $done dari $total…'),
          );
        } finally {
          await source.dispose();
        }
        final before = formatBytes(file.bytes.length);
        final after = formatBytes(result.bytes.length);
        final summary = result.unchanged
            ? 'Berkas ini sudah $before, di bawah target. Isinya tidak diubah.'
            : result.reachedTarget
                ? 'Dari $before menjadi $after.'
                : 'Dari $before menjadi $after. Ini ukuran terkecil yang masih '
                    'terbaca, jadi target ${formatBytes(target)} tidak tercapai.';
        state = _with(
          output: ToolOutput(
            result.unchanged
                ? file.name
                : exportFileName(file.name, 'kompres',
                    extension: result.isPdf ? 'pdf' : 'jpg'),
            result.bytes,
            result.isPdf ? 'application/pdf' : 'image/*',
            summary,
          ),
        );
      });

  Future<void> _toWord() => _busy('Mengubah ke Word…', () async {
        final file = state.file!;
        final result = await const PdfToWordConverter().convert(
          file.bytes,
          onProgress: (done, total) =>
              state = _with(busyLabel: 'Membaca halaman $done dari $total…'),
        );
        final summary = switch (result.pictures) {
          0 => '${result.pages} halaman menjadi teks yang bisa disunting.',
          final n when n == result.pages =>
            'PDF ini berisi gambar hasil pindai. Halamannya masuk ke Word '
                'sebagai gambar, jadi teksnya belum bisa disunting.',
          final n =>
            '${result.pages - n} halaman bisa disunting. $n halaman hasil '
                'pindai masuk sebagai gambar.',
        };
        state = _with(
          output: ToolOutput(
            exportFileName(file.name, 'Word', extension: 'docx'),
            result.bytes,
            _docx,
            summary,
          ),
        );
      });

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
