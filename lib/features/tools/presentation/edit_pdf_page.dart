import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/files/file_gateway.dart';
import '../../document/data/document_opener.dart';
import '../../document/domain/document_source.dart';
import '../../editor/presentation/editor_controller.dart'
    show pageImageProvider;
import '../../editor/presentation/editor_page.dart' show shareOrigin;
import '../data/pdf_editor.dart';
import '../domain/tool.dart';
import 'tool_run_page.dart';
import 'tools_controller.dart';
import '../../../core/l10n.dart';

enum _Pen {
  move('Geser', Icons.pan_tool_alt_outlined, 'Seret isi untuk memindahkannya. Cubit halaman untuk memperbesar.'),
  text('Teks', Icons.title, 'Ketuk tempat teks akan ditulis.'),
  draw('Coret', Icons.gesture, 'Gambar bebas dengan jari atau tetikus.'),
  box('Kotak', Icons.crop_square, 'Seret untuk membuat kotak.'),
  mark('Sorot', Icons.border_color_outlined, 'Seret di atas bagian yang ingin disorot.'),
  image('Gambar', Icons.add_photo_alternate_outlined, 'Ketuk tempat gambar akan diletakkan.');

  const _Pen(this._label, this.icon, this._hint);
  final String _label, _hint;
  final IconData icon;
  String get label => trLabel(_label);
  String get hint => trLabel(_hint);
}

const _colors = {
  0xFF111827: 'Hitam',
  0xFF1F3A8A: 'Biru',
  0xFFB42318: 'Merah',
  0xFF166534: 'Hijau',
  0xFFEAB308: 'Kuning',
};

class EditPdfPage extends ConsumerStatefulWidget {
  const EditPdfPage({super.key});

  @override
  ConsumerState<EditPdfPage> createState() => _EditPdfPageState();
}

class _EditPdfPageState extends ConsumerState<EditPdfPage> {
  PickedDocument? _file;
  DocumentSource? _source;
  final _edits = <int, List<PageEdit>>{};
  final _images = <ui.Image>[];
  int _page = 0;
  _Pen _pen = _Pen.move;
  int _color = 0xFF1F3A8A;

  /// 0 to 1; scales letters, lines and pictures.
  double _size = .3;
  PageEdit? _draft;
  Offset _start = Offset.zero;
  int? _held;
  String? _busy;
  ToolOutput? _output;

  List<PageEdit> get _here => _edits[_page] ?? const [];
  double get _line => .0015 + _size * .012;

  @override
  void dispose() {
    for (final i in _images) {
      i.dispose();
    }
    unawaited(_source?.dispose());
    super.dispose();
  }

  void _put(List<PageEdit> edits) => setState(() {
        _edits[_page] = edits;
        _output = null;
      });

  Future<void> _open() => attempt(context, () async {
        final picked = await ref
            .read(fileGatewayProvider)
            .pickTyped(Tool.edit.extensions, multiple: false);
        if (picked.isEmpty) return null;
        if (!DocumentOpener.isPdf(picked.first.bytes)) {
          throw DocumentException(tr('Berkas ini bukan PDF.', 'This file is not a PDF.'));
        }
        final source =
            await ref.read(documentOpenerProvider).open(picked.first.bytes);
        if (!mounted) {
          await source.dispose();
          return null;
        }
        setState(() {
          _file = picked.first;
          _source = source;
        });
        return null;
      });

  Future<void> _save() => attempt(context, () async {
        setState(() => _busy = tr('Menyimpan…', 'Saving…'));
        try {
          final pdf = await saveEdits(_file!.bytes, _source!, _edits,
              onProgress: (done, total) {
            if (mounted) setState(() => _busy = tr('Menyimpan $done dari $total…', 'Saving $done of $total…'));
          });
          if (mounted) {
            setState(() => _output = ToolOutput(
                exportFileName(_file!.name, tr('edit', 'edited')),
                pdf,
                pdfMime,
                tr('Perubahan sudah masuk ke PDF baru.', 'Your changes are in the new PDF.')));
          }
        } finally {
          if (mounted) setState(() => _busy = null);
        }
        return null;
      });

  Future<void> _tap(Offset at, Size page) async {
    final spot = Offset(at.dx / page.width, at.dy / page.height);
    if (_pen == _Pen.text) {
      final text = await showDialog<String>(
          context: context, builder: (_) => const _TextDialog());
      if (text != null && text.trim().isNotEmpty) {
        _put([..._here, TextEdit(spot, text.trim(), .012 + _size * .06, _color)]);
      }
    } else if (_pen == _Pen.image) {
      await attempt(context, () async {
        final picked = await ref
            .read(fileGatewayProvider)
            .pickTyped(Tool.jpgToPdf.extensions, multiple: false);
        if (picked.isEmpty) return null;
        final source =
            await ref.read(documentOpenerProvider).open(picked.first.bytes);
        final image = await source.renderPage(0, longEdge: 1600);
        await source.dispose();
        if (!mounted) {
          image.dispose();
          return null;
        }
        _images.add(image);
        _put([..._here, ImageEdit(spot, .08 + _size * .7, image)]);
        return null;
      });
    }
  }

  void _down(Offset at, Size page) {
    _start = at;
    final spot = Offset(at.dx / page.width, at.dy / page.height);
    switch (_pen) {
      case _Pen.move:
        final i = _here.lastIndexWhere(
            (e) => e.bounds(page).inflate(16).contains(at));
        _held = i < 0 ? null : i;
      case _Pen.draw:
        setState(() => _draft = StrokeEdit([spot], _line, _color));
      default:
        break;
    }
  }

  void _drag(Offset at, Offset delta, Size page) {
    final spot = Offset(at.dx / page.width, at.dy / page.height);
    final draft = _draft;
    switch (_pen) {
      case _Pen.move when _held != null:
        final edits = [..._here];
        edits[_held!] =
            edits[_held!].moved(delta.dx / page.width, delta.dy / page.height);
        _put(edits);
      case _Pen.draw when draft is StrokeEdit:
        setState(() => _draft =
            StrokeEdit([...draft.points, spot], draft.width, draft.color));
      case _Pen.box || _Pen.mark:
        setState(() => _draft = BoxEdit(
            Rect.fromPoints(
                Offset(_start.dx / page.width, _start.dy / page.height), spot),
            _line,
            _color,
            filled: _pen == _Pen.mark));
      default:
        break;
    }
  }

  void _up() {
    final draft = _draft;
    _held = null;
    if (draft == null) return;
    _draft = null;
    _put([..._here, draft]);
  }

  @override
  Widget build(BuildContext context) {
    final source = _source;
    return PopScope(
      canPop: _busy == null,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_file?.name ?? Tool.edit.label,
              overflow: TextOverflow.ellipsis),
          actions: [
            if (source != null)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(
                  onPressed: _busy == null &&
                          _output == null &&
                          _edits.values.any((e) => e.isNotEmpty)
                      ? _save
                      : null,
                  child: Text(tr('Selesai', 'Done')),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: source == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(Tool.edit.description, textAlign: TextAlign.center),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _open,
                        icon: const Icon(Icons.folder_open),
                        label: Text(tr('Pilih berkas', 'Choose file')),
                      ),
                    ]),
                  ),
                )
              : Column(children: [
                  Expanded(child: _canvas(source)),
                  _panel(source),
                ]),
        ),
      ),
    );
  }

  Widget _canvas(DocumentSource source) {
    final drawing = _pen != _Pen.move;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: ref.watch(pageImageProvider((source, _page))).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (image) => InteractiveViewer(
              panEnabled: !drawing && _here.isEmpty,
              scaleEnabled: !drawing,
              maxScale: 6,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: image.width / image.height,
                    child: LayoutBuilder(builder: (context, box) {
                      final size = box.biggest;
                      final page = CustomPaint(
                        foregroundPainter: PageEditPainter(
                            [..._here, if (_draft != null) _draft!]),
                        child: RawImage(image: image, fit: BoxFit.fill),
                      );
                      final taps = _pen == _Pen.text || _pen == _Pen.image;
                      final drags =
                          !taps && (drawing || _here.isNotEmpty);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: taps
                            ? (d) => _tap(d.localPosition, size)
                            : null,
                        onPanDown: drags
                            ? (d) => _down(d.localPosition, size)
                            : null,
                        onPanUpdate: drags
                            ? (d) => _drag(d.localPosition, d.delta, size)
                            : null,
                        onPanEnd: drags ? (_) => _up() : null,
                        onPanCancel: drags ? _up : null,
                        child: page,
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
    );
  }

  Widget _panel(DocumentSource source) {
    final output = _output;
    return ConstrainedBox(
      constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .42),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_busy != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(children: [
                  const SizedBox.square(
                      dimension: 24, child: CircularProgressIndicator()),
                  const SizedBox(width: 16),
                  Text(_busy!),
                ]),
              )
            else ...[
              if (output != null) ...[
                OutputActions(
                  output: output,
                  onSave: () => ref
                      .read(fileGatewayProvider)
                      .saveAs(output.name, output.bytes),
                  onShare: () => ref.read(fileGatewayProvider).share(
                      output.name, output.bytes,
                      origin: shareOrigin(context)),
                ),
                const Divider(height: 24),
              ],
              Row(children: [
                IconButton(
                  tooltip: tr('Urungkan', 'Undo'),
                  onPressed: _here.isEmpty
                      ? null
                      : () => _put(_here.sublist(0, _here.length - 1)),
                  icon: const Icon(Icons.undo),
                ),
                const Spacer(),
                if (source.pageCount > 1) ...[
                  IconButton(
                    tooltip: tr('Halaman sebelumnya', 'Previous page'),
                    onPressed:
                        _page > 0 ? () => setState(() => _page--) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(tr('${_page + 1} dari ${source.pageCount}', '${_page + 1} of ${source.pageCount}')),
                  IconButton(
                    tooltip: tr('Halaman berikutnya', 'Next page'),
                    onPressed: _page + 1 < source.pageCount
                        ? () => setState(() => _page++)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ]),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final pen in _Pen.values)
                  ChoiceChip(
                    avatar: Icon(pen.icon, size: 18),
                    label: Text(pen.label),
                    showCheckmark: false,
                    selected: _pen == pen,
                    onSelected: (_) => setState(() => _pen = pen),
                  ),
              ]),
              const SizedBox(height: 8),
              Text(_pen.hint),
              Row(children: [
                for (final c in _colors.entries)
                  IconButton(
                    tooltip: trLabel(c.value),
                    isSelected: _color == c.key,
                    onPressed: () => setState(() => _color = c.key),
                    icon: Icon(
                        _color == c.key ? Icons.check_circle : Icons.circle,
                        color: Color(c.key)),
                  ),
                Expanded(
                  child: Semantics(
                    label: tr('Ukuran', 'Size'),
                    child: Slider(
                      value: _size,
                      onChanged: (v) => setState(() => _size = v),
                    ),
                  ),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

class _TextDialog extends StatefulWidget {
  const _TextDialog();

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('Tambah teks', 'Add text')),
        content: TextField(
          controller: _text,
          autofocus: true,
          minLines: 1,
          maxLines: 5,
          maxLength: 500,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Batal', 'Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, _text.text),
              child: Text(tr('Tambah', 'Add'))),
        ],
      );
}
