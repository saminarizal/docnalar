import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/files/file_gateway.dart';
import '../../watermark/domain/watermark_content.dart';
import 'editor_controller.dart';
import 'editor_panel.dart';
import 'page_canvas.dart';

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
      if (mounted) showMessage(context, 'Dokumen tidak bisa dibuka. $e');
    }
  }

  Future<void> _finish(Future<String?> Function(EditorController c) action) async {
    final problems = ref.read(editorProvider).content.problems;
    if (problems.isNotEmpty) {
      showMessage(
        context,
        switch (problems.first) {
          ContentProblem.missingPurpose => 'Isi tujuan penggunaan dulu.',
          ContentProblem.missingRecipient => 'Isi nama penerima dulu.',
          ContentProblem.expiryBeforeCreation =>
            'Masa berlaku tidak boleh sebelum tanggal pembuatan.',
        },
      );
      return;
    }
    try {
      final message = await action(ref.read(editorProvider.notifier));
      if (message != null && mounted) showMessage(context, message);
    } on Object catch (e) {
      if (mounted) showMessage(context, 'Dokumen gagal diproses. $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final content = state.source == null
        ? _Start(onPick: _pick, files: ref.watch(fileGatewayProvider))
        : _workspace(state);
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
          tooltip: 'Tutup dokumen',
          icon: const Icon(Icons.close),
          onPressed: controller.close,
        ),
        Expanded(
          child: Text(state.fileName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          tooltip: 'Simpan ke brankas',
          icon: const Icon(Icons.lock_outline),
          onPressed: () => _finish((c) async {
            await c.saveToVault();
            return 'Tersimpan di brankas.';
          }),
        ),
        IconButton(
          tooltip: 'Bagikan',
          icon: const Icon(Icons.ios_share),
          onPressed: () => _finish((c) async {
            await c.share(shareOrigin(context));
            return null;
          }),
        ),
        const SizedBox(width: 4),
        FilledButton(
          onPressed: () => _finish((c) async =>
              await c.saveToDevice() ? 'Dokumen tersimpan.' : null),
          child: const Text('Simpan'),
        ),
      ]),
    );
    const canvas = PageCanvas();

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
      return Column(children: [
        bar,
        const Divider(height: 1),
        Expanded(
          child: Row(children: [
            const Expanded(child: canvas),
            const VerticalDivider(width: 1),
            SizedBox(
              width: box.maxWidth < 900 ? 300 : 360,
              child: const EditorPanel(),
            ),
          ]),
        ),
      ]);
    });
  }
}

class _Start extends StatelessWidget {
  const _Start({required this.onPick, required this.files});

  final Future<void> Function(
      Future<PickedDocument?> Function(FileGateway)) onPick;
  final FileGateway files;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Lindungi dokumen sebelum dikirim',
                  style: text.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(
                'Tandai salinan KTP, KK, atau dokumen lain dengan tujuan dan '
                'penerimanya. Dokumen diproses di perangkat ini.',
                style: text.bodyLarge,
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: () => onPick((f) => f.pickFile()),
                icon: const Icon(Icons.folder_open),
                label: const Text('Pilih berkas'),
              ),
              if (files.hasCamera) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => onPick((f) => f.pickImage(camera: true)),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Ambil foto'),
                ),
              ],
              if (files.hasGallery) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => onPick((f) => f.pickImage(camera: false)),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Pilih dari galeri'),
                ),
              ],
              const SizedBox(height: 16),
              Text('PDF, JPG, PNG, atau WebP. Maksimal 100 MB, 200 halaman.',
                  style: text.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
