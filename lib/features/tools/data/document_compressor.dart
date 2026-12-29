import 'dart:typed_data';

import '../../document/data/document_exporter.dart';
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
    var level = isPdf ? await _firstLevel(source, targetBytes) : 0;
    while (true) {
      final step = compressionLevels[level];
      final exporter =
          DocumentExporter(longEdge: step.longEdge, quality: step.quality);
      final bytes = isPdf
          ? await exporter.exportPdf(source,
              lines: const [],
              style: const WatermarkStyle(),
              onProgress: onProgress)
          : await _page(exporter, source, 0);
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
      final step = compressionLevels[i];
      final exporter =
          DocumentExporter(longEdge: step.longEdge, quality: step.quality);
      final sizes = [
        for (final p in pages) (await _page(exporter, source, p)).length,
      ];
      if (estimateTotal(sizes, source.pageCount) <= targetBytes) return i;
    }
    return compressionLevels.length - 1;
  }

  Future<Uint8List> _page(DocumentExporter e, DocumentSource s, int index) =>
      e.flattenPage(s, index,
          lines: const [], style: const WatermarkStyle(), redactions: const []);
}
