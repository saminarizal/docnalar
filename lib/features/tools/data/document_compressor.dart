import 'dart:typed_data';

import '../../document/data/document_exporter.dart';
import '../../document/data/pdf_links.dart';
import '../../document/domain/document_source.dart';
import '../../watermark/domain/watermark_style.dart';
import '../domain/compression_plan.dart';
import '../../../core/l10n.dart';

class CompressionResult {
  const CompressionResult(this.bytes,
      {required this.isPdf, required this.reachedTarget, this.unchanged = false});
  final Uint8List bytes;
  final bool isPdf;

  /// False when the smallest readable version is still above the target.
  final bool reachedTarget;

  /// True when the original was already small enough and is returned as is.
  final bool unchanged;
}

/// Rewrites the document as JPEG pages that together stay under a target.
class DocumentCompressor {
  const DocumentCompressor();

  /// Works out the sizes this document can get, from a few of its pages.
  Future<CompressionPlan> measure(
    DocumentSource source, {
    required Uint8List original,
    required bool isPdf,
  }) async {
    final pages = isPdf ? samplePages(source.pageCount) : [0];
    final measured = <SizeOption>[];
    for (final level in offeredLevels) {
      final sizes = await _sizes(source, pages, level);
      measured.add(SizeOption(level,
          isPdf ? estimateTotal(sizes, source.pageCount) : sizes.single));
    }
    return CompressionPlan(original.length, measured,
        exact: pages.length == source.pageCount);
  }

  /// Rewrites the document at one level, whatever size that gives.
  Future<CompressionResult> compressAt(
    DocumentSource source, {
    required Uint8List original,
    required bool isPdf,
    required int level,
    void Function(int done, int total)? onProgress,
  }) async {
    final links = await _links(original, isPdf);
    final bytes = await _rewrite(source, isPdf, level, links, onProgress);
    if (bytes.length >= original.length) {
      throw DocumentException(tr(
          'Pilihan ini tidak membuat berkas lebih kecil. Pilih ukuran di bawahnya.',
          'This choice does not make the file smaller. Choose a smaller size.'));
    }
    return CompressionResult(bytes, isPdf: isPdf, reachedTarget: true);
  }

  /// Rewrites the document at the best level that stays under [targetBytes].
  Future<CompressionResult> compress(
    DocumentSource source, {
    required Uint8List original,
    required bool isPdf,
    required int targetBytes,
    void Function(int done, int total)? onProgress,
  }) async {
    if (original.length <= targetBytes) {
      return CompressionResult(original,
          isPdf: isPdf, reachedTarget: true, unchanged: true);
    }
    final links = await _links(original, isPdf);
    var level = isPdf ? await _firstLevel(source, targetBytes) : 0;
    while (true) {
      final bytes = await _rewrite(source, isPdf, level, links, onProgress);
      final last = level == compressionLevels.length - 1;
      if (bytes.length <= targetBytes || last) {
        if (bytes.length >= original.length) {
          throw DocumentException(
              tr('Dokumen ini sudah padat dan tidak bisa dikecilkan lagi tanpa '
              'membuatnya sulit dibaca.', 'This document is already compact and cannot get smaller without becoming hard to read.'));
        }
        return CompressionResult(bytes,
            isPdf: isPdf, reachedTarget: bytes.length <= targetBytes);
      }
      level++;
    }
  }

  /// Finds the best level by encoding a few pages, not the whole document.
  Future<int> _firstLevel(DocumentSource source, int targetBytes) async {
    final pages = samplePages(source.pageCount);
    for (var i = 0; i < compressionLevels.length - 1; i++) {
      final sizes = await _sizes(source, pages, i);
      if (estimateTotal(sizes, source.pageCount) <= targetBytes) return i;
    }
    return compressionLevels.length - 1;
  }

  DocumentExporter _exporter(int level) => DocumentExporter(
      longEdge: compressionLevels[level].longEdge,
      quality: compressionLevels[level].quality);

  /// Pages become pictures, so what can be clicked is laid over them again.
  Future<List<List<PageLink>>> _links(Uint8List original, bool isPdf) async =>
      isPdf ? await readLinks(original) : const [];

  Future<Uint8List> _rewrite(DocumentSource source, bool isPdf, int level,
          List<List<PageLink>> links,
          void Function(int done, int total)? onProgress) =>
      isPdf
          ? _exporter(level).exportPdf(source,
              lines: const [],
              style: const WatermarkStyle(),
              links: links,
              onProgress: onProgress)
          : _page(_exporter(level), source, 0);

  Future<List<int>> _sizes(
          DocumentSource source, List<int> pages, int level) async =>
      [
        for (final p in pages)
          (await _page(_exporter(level), source, p)).length,
      ];

  Future<Uint8List> _page(DocumentExporter e, DocumentSource s, int index) =>
      e.flattenPage(s, index,
          lines: const [], style: const WatermarkStyle(), redactions: const []);
}
