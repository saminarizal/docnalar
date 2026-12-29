import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/files/file_gateway.dart';
import '../../document/domain/document_source.dart';
import '../../document/domain/redaction.dart';
import '../../watermark/domain/watermark_content.dart';
import '../../watermark/domain/watermark_style.dart';
import '../../../core/l10n.dart';

/// What a finger or mouse drag on the page does.
enum CanvasTool { view, watermark, redact }

class EditorState {
  const EditorState({
    required this.content,
    this.style = const WatermarkStyle(),
    this.documentType = DocumentType.ktp,
    this.source,
    this.fileName = '',
    this.page = 0,
    this.tool = CanvasTool.view,
    this.redactions = const {},
    this.busyLabel,
  });

  final DocumentSource? source;
  final String fileName;
  final int page;
  final DocumentType documentType;
  final WatermarkContent content;
  final WatermarkStyle style;
  final CanvasTool tool;
  final Map<int, List<Redaction>> redactions;

  /// Set while a long operation runs.
  final String? busyLabel;

  bool get isBusy => busyLabel != null;
  List<Redaction> get pageRedactions => redactions[page] ?? const [];

  EditorState copyWith({
    int? page,
    DocumentType? documentType,
    WatermarkContent? content,
    WatermarkStyle? style,
    CanvasTool? tool,
    Map<int, List<Redaction>>? redactions,
    String? busyLabel,
    bool clearBusy = false,
  }) =>
      EditorState(
        source: source,
        fileName: fileName,
        page: page ?? this.page,
        documentType: documentType ?? this.documentType,
        content: content ?? this.content,
        style: style ?? this.style,
        tool: tool ?? this.tool,
        redactions: redactions ?? this.redactions,
        busyLabel: clearBusy ? null : busyLabel ?? this.busyLabel,
      );
}

final editorProvider =
    NotifierProvider<EditorController, EditorState>(EditorController.new);

final pageImageProvider = FutureProvider.autoDispose
    .family<ui.Image, (DocumentSource, int)>((ref, key) async {
  final image = await key.$1.renderPage(key.$2, longEdge: 1600);
  ref.onDispose(image.dispose);
  return image;
});

class EditorController extends Notifier<EditorState> {
  @override
  EditorState build() => _blank();

  EditorState _blank() => EditorState(
      content: WatermarkContent(createdOn: dateOnly(DateTime.now())));

  Future<void> open(PickedDocument picked) => _busy(tr('Membuka dokumen…', 'Opening document…'), () async {
        final source =
            await ref.read(documentOpenerProvider).open(picked.bytes);
        final old = state.source;
        state = EditorState(
          source: source,
          fileName: picked.name,
          documentType: state.documentType,
          content: state.content
              .copyWith(createdOn: dateOnly(DateTime.now())),
          style: state.style,
          busyLabel: state.busyLabel,
        );
        await old?.dispose();
      });

  Future<void> close() async {
    final old = state.source;
    state = _blank();
    await old?.dispose();
  }

  void setContent(WatermarkContent c) => state = state.copyWith(content: c);
  void setStyle(WatermarkStyle s) => state = state.copyWith(style: s);
  void setType(DocumentType t) => state = state.copyWith(documentType: t);
  void setTool(CanvasTool t) => state = state.copyWith(tool: t);

  void goTo(int page) {
    final count = state.source?.pageCount ?? 0;
    if (page >= 0 && page < count) state = state.copyWith(page: page);
  }

  void addRedaction(Redaction r) {
    if (!r.isMeaningful) return;
    _setPageRedactions([...state.pageRedactions, r]);
  }

  void undoRedaction() {
    final list = state.pageRedactions;
    if (list.isNotEmpty) _setPageRedactions(list.sublist(0, list.length - 1));
  }

  void _setPageRedactions(List<Redaction> list) => state =
      state.copyWith(redactions: {...state.redactions, state.page: list});

  String get exportName =>
      exportFileName(state.fileName, state.content.purposeText);

  /// Returns false when the user cancels the save dialog.
  Future<bool> saveToDevice() async {
    final pdf = await _export();
    return ref.read(fileGatewayProvider).saveAs(exportName, pdf);
  }

  Future<void> share(ui.Rect origin) async {
    final pdf = await _export();
    await ref.read(fileGatewayProvider).share(exportName, pdf, origin: origin);
  }

  Future<void> saveToVault() async {
    final pdf = await _export();
    final s = state;
    await ref.read(vaultRepositoryProvider).save(
          pdf: pdf,
          title: exportName,
          documentType: s.documentType.name,
          purpose: s.content.purposeText,
          recipient: s.content.recipient.trim(),
          pageCount: s.source!.pageCount,
          validUntil: s.content.validUntil,
        );
    ref.invalidate(vaultProvider);
  }

  Future<Uint8List> _export() async {
    final s = state;
    if (s.isBusy) throw DocumentException(tr('Proses lain masih berjalan.', 'Another task is still running.'));
    return _busy(
      tr('Memproses dokumen…', 'Processing document…'),
      () => ref.read(documentExporterProvider).exportPdf(
            s.source!,
            lines: s.content.lines,
            style: s.style,
            redactions: s.redactions,
            onProgress: (done, total) => state =
                state.copyWith(busyLabel: tr('Memproses halaman $done dari $total…', 'Processing page $done of $total…')),
          ),
    );
  }

  Future<T> _busy<T>(String label, Future<T> Function() work) async {
    state = state.copyWith(busyLabel: label);
    try {
      return await work();
    } finally {
      state = state.copyWith(clearBusy: true);
    }
  }
}
