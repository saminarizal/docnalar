import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/desktop.dart';
import '../../../app/drop_zone.dart';
import '../../../app/providers.dart';
import '../../../core/files/file_gateway.dart';
import '../../tools/domain/tool.dart';
import '../../tools/presentation/tools_page.dart' show openTool;
import '../../watermark/domain/watermark_content.dart';
import 'editor_controller.dart';
import 'editor_panel.dart';
import 'page_canvas.dart';
import 'page_thumbnails.dart';
import 'specimen.dart';
import '../../../core/l10n.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// A point in the middle of the screen, for the iPad share popover.
Rect shareOrigin(BuildContext context) => Rect.fromCenter(
    center: MediaQuery.sizeOf(context).center(Offset.zero), width: 1, height: 1);

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key});

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_pick((f) => f.recoverLostImage()));
  }

  Future<void> _pick(
      Future<PickedDocument?> Function(FileGateway files) choose) async {
    try {
      final picked = await choose(ref.read(fileGatewayProvider));
      if (picked != null && mounted) {
        await ref.read(editorProvider.notifier).open(picked);
      }
    } on Object catch (e) {
      if (mounted) showMessage(context, tr('Dokumen tidak bisa dibuka. $e', 'The document could not be opened. $e'));
    }
  }

  Future<void> _finish(Future<String?> Function(EditorController c) action) async {
    final problems = ref.read(editorProvider).content.problems;
    if (problems.isNotEmpty) {
      showMessage(
        context,
        switch (problems.first) {
          ContentProblem.missingPurpose => tr('Isi tujuan penggunaan dulu.', 'Enter the purpose first.'),
          ContentProblem.missingRecipient => tr('Isi nama penerima dulu.', 'Enter the recipient first.'),
          ContentProblem.expiryBeforeCreation =>
            tr('Masa berlaku tidak boleh sebelum tanggal pembuatan.', 'The expiry date cannot be before the creation date.'),
        },
      );
      return;
    }
    try {
      final message = await action(ref.read(editorProvider.notifier));
      if (message != null && mounted) showMessage(context, message);
    } on Object catch (e) {
      if (mounted) showMessage(context, tr('Dokumen gagal diproses. $e', 'The document could not be processed. $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final content = state.source == null
        ? _Start(onPick: _pick, files: ref.watch(fileGatewayProvider))
        : _workspace(state);
    final active = ref.watch(shellTabProvider) == 0;
    // Shortcuts need the focus back after a visit to another page.
    ref.listen(shellTabProvider, (_, tab) {
      if (tab == 0) _focus.requestFocus();
    });
    void whenActive(void Function() action) {
      if (active && !ref.read(editorProvider).isBusy) action();
    }

    return CallbackShortcuts(
      bindings: {
        shortcut(LogicalKeyboardKey.keyO): () =>
            whenActive(() => _pick((f) => f.pickFile())),
        if (state.source != null)
          shortcut(LogicalKeyboardKey.keyS): () => whenActive(_save),
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        child: FileDrop(
          enabled: active && !state.isBusy,
          onFiles: (files) => _pick((_) async => files.first),
          child: _layers(state, content),
        ),
      ),
    );
  }

  Future<void> _save() => _finish((c) async =>
      await c.saveToDevice() ? tr('Dokumen tersimpan.', 'Document saved.') : null);

  Widget _layers(EditorState state, Widget content) {
    return Stack(children: [
      content,
      if (state.isBusy)
        Positioned.fill(
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surface.withValues(alpha: .85),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(state.busyLabel!),
              ]),
            ),
          ),
        ),
    ]);
  }

  Widget _workspace(EditorState state) {
    final controller = ref.read(editorProvider.notifier);
    final bar = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(children: [
        IconButton(
          tooltip: tr('Tutup dokumen', 'Close document'),
          icon: const Icon(Icons.close),
          onPressed: controller.close,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(state.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          tooltip: tr('Simpan ke brankas', 'Save to vault'),
          icon: const Icon(Icons.lock_outline),
          onPressed: () => _finish((c) async {
            await c.saveToVault();
            return tr('Tersimpan di brankas.', 'Saved to the vault.');
          }),
        ),
        IconButton(
          tooltip: tr('Bagikan', 'Share'),
          icon: const Icon(Icons.ios_share),
          onPressed: () => _finish((c) async {
            await c.share(shareOrigin(context));
            return null;
          }),
        ),
        const SizedBox(width: 4),
        FilledButton(
          onPressed: _save,
          child: Text(tr('Simpan', 'Save')),
        ),
      ]),
    );
    const canvas = PageCanvas();
    final pages = state.source!.pageCount;

    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 600) {
        return Column(children: [
          bar,
          Expanded(
            child: LayoutBuilder(builder: (context, area) {
              const collapsed = .3;
              return Stack(children: [
                Positioned.fill(
                    bottom: area.maxHeight * collapsed, child: canvas),
                DraggableScrollableSheet(
                  initialChildSize: collapsed,
                  minChildSize: .12,
                  maxChildSize: .92,
                  snap: true,
                  snapSizes: const [collapsed, .6],
                  builder: (context, scroll) => Material(
                    elevation: 6,
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(18)),
                    clipBehavior: Clip.antiAlias,
                    child: EditorPanel(scroll: scroll, showHandle: true),
                  ),
                ),
              ]);
            }),
          ),
        ]);
      }
      final wide = box.maxWidth >= 860;
      return Column(children: [
        ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6), child: bar),
        ),
        const Divider(),
        Expanded(
          child: Row(children: [
            if (wide && pages > 1) ...[
              const SizedBox(width: 148, child: PageThumbnails()),
              const VerticalDivider(width: 1),
            ],
            const Expanded(child: canvas),
            const VerticalDivider(width: 1),
            SizedBox(
              width: wide ? 360 : 300,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: const Material(
                    type: MaterialType.transparency, child: EditorPanel()),
              ),
            ),
          ]),
        ),
      ]);
    });
  }
}

List<String> _sampleLines() {
  final today = dateOnly(DateTime.now());
  return WatermarkContent(
    createdOn: today,
    recipient: 'PT Contoh Indonesia',
    validUntil: today.add(const Duration(days: 7)),
  ).lines;
}

class _Start extends StatelessWidget {
  const _Start({required this.onPick, required this.files});

  final Future<void> Function(
      Future<PickedDocument?> Function(FileGateway)) onPick;
  final FileGateway files;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 760 && box.maxHeight >= 520
          ? _DesktopStart(onPick: onPick)
          : _narrow(context));

  Widget _narrow(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 36),
                child: Transform.rotate(
                    angle: -.035, child: Specimen(lines: _sampleLines())),
              ),
              Text(tr('Lindungi dokumen sebelum dikirim', 'Protect a document before you send it'),
                  style: text.headlineMedium),
              const SizedBox(height: 12),
              Text(
                tr('Tandai salinan KTP, KK, atau dokumen lain dengan tujuan dan '
                'penerimanya. Dokumen diproses di perangkat ini.', 'Mark a copy of your ID card or another document with its purpose and recipient. It is processed on this device.'),
                style: text.bodyLarge,
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: () => onPick((f) => f.pickFile()),
                icon: const Icon(Icons.folder_open),
                label: Text(tr('Pilih berkas', 'Choose file')),
              ),
              if (files.hasCamera) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => onPick((f) => f.pickImage(camera: true)),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(tr('Ambil foto', 'Take photo')),
                ),
              ],
              if (files.hasGallery) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => onPick((f) => f.pickImage(camera: false)),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(tr('Pilih dari galeri', 'Choose from gallery')),
                ),
              ],
              const SizedBox(height: 16),
              Text(tr('PDF, JPG, PNG, atau WebP. Maksimal 100 MB, 200 halaman.', 'PDF, JPG, PNG or WebP. Up to 100 MB, 200 pages.'),
                  style: text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// Left: what to do. Right: what it looks like when it is done.
class _DesktopStart extends StatelessWidget {
  const _DesktopStart({required this.onPick});
  final Future<void> Function(
      Future<PickedDocument?> Function(FileGateway)) onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    const more = [Tool.compress, Tool.merge, Tool.pdfToWord, Tool.wordToPdf];

    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 11,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Satu salinan untuk satu keperluan', 'One copy for one purpose'),
                      style: MediaQuery.sizeOf(context).width < 1200
                          ? text.headlineMedium?.copyWith(fontSize: 36)
                          : text.displaySmall),
                  const SizedBox(height: 16),
                  Text(
                    tr('Cantumkan tujuan dan penerima di atas salinan KTP, KK, '
                    'atau dokumen lain, lalu tutup data yang tidak perlu '
                    'dilihat.', 'Print the purpose and recipient across a copy of your ID card or another document, then cover the details they do not need.'),
                    style: text.bodyLarge?.copyWith(
                        color: scheme.onSurfaceVariant, height: 1.55),
                  ),
                  const SizedBox(height: 28),
                  DropZone(
                    onPick: () => onPick((f) => f.pickFile()),
                    dropTitle: tr('Seret dokumen ke sini', 'Drop a document here'),
                    title: tr('Buka dokumen', 'Open a document'),
                    caption: tr('PDF, JPG, PNG, atau WebP hingga 100 MB', 'PDF, JPG, PNG or WebP up to 100 MB'),
                    hint: '$shortcutKey+O',
                  ),
                  const SizedBox(height: 28),
                  Text(tr('Hanya perlu mengubah berkas?', 'Only need to convert a file?'), style: text.titleSmall),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final tool in more)
                      Consumer(
                        builder: (context, ref, _) => ActionChip(
                          label: Text(tool.label),
                          onPressed: () => openTool(context, ref, tool),
                        ),
                      ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
      Expanded(
        flex: 10,
        child: ColoredBox(
          color: scheme.primaryContainer,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(40),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(children: [
                  Transform.rotate(
                      angle: -.035, child: Specimen(lines: _sampleLines())),
                  const SizedBox(height: 36),
                  Text(
                    tr('Contoh hasil dengan data rekaan. Nomor yang ditutup tidak '
                    'tersisa di berkas.', 'Sample result with made-up data. The covered number is not left in the file.'),
                    textAlign: TextAlign.center,
                    style: text.bodyMedium
                        ?.copyWith(color: scheme.onPrimaryContainer),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
