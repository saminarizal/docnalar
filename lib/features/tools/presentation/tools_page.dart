import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../editor/presentation/editor_page.dart'
    show shareOrigin, showMessage;
import '../domain/compression_plan.dart';
import 'tools_controller.dart';

const _targets = [100, 200, 300, 500, 1024];

class ToolsPage extends ConsumerWidget {
  const ToolsPage({super.key});

  Future<void> _try(BuildContext context, Future<String?> Function() work) async {
    try {
      final message = await work();
      if (message != null && context.mounted) showMessage(context, message);
    } on Object catch (e) {
      if (context.mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(toolsProvider);
    final c = ref.read(toolsProvider.notifier);
    final text = Theme.of(context).textTheme;
    final file = state.file;
    final output = state.output;
    final busy = state.busyLabel != null;
    final needsPdf = state.tool == Tool.word && file != null && !state.isPdf;
    const gap = SizedBox(height: 20);

    Future<void> pick() => _try(context, () async {
          final picked = await ref.read(fileGatewayProvider).pickFile();
          if (picked != null) await c.open(picked);
          return null;
        });

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text('Alat dokumen', style: text.headlineSmall),
          gap,
          SegmentedButton<Tool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: Tool.compress, label: Text('Kompres')),
              ButtonSegment(value: Tool.word, label: Text('PDF ke Word')),
            ],
            selected: {state.tool},
            onSelectionChanged: busy ? null : (s) => c.setTool(s.first),
          ),
          const SizedBox(height: 12),
          Text(switch (state.tool) {
            Tool.compress =>
              'Mengecilkan PDF atau foto sampai di bawah ukuran yang diminta. '
                  'Teks pada PDF hasil tidak bisa diseleksi.',
            Tool.word =>
              'Teks menjadi paragraf yang bisa disunting. Tata letak rumit, '
                  'tabel, dan gambar di dalam halaman teks tidak ikut persis.',
          }),
          gap,
          if (file == null)
            FilledButton.icon(
              onPressed: busy ? null : pick,
              icon: const Icon(Icons.folder_open),
              label: const Text('Pilih berkas'),
            )
          else
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.description_outlined),
              title: Text(file.name,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text('${formatBytes(file.bytes.length)}, '
                  '${state.pageCount} halaman'),
              trailing: TextButton(
                  onPressed: busy ? null : pick, child: const Text('Ganti')),
            ),
          if (state.tool == Tool.compress) ...[
            gap,
            Text('Ukuran maksimal', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final kb in _targets)
                ChoiceChip(
                  label: Text(kb == 1024 ? '1 MB' : '$kb KB'),
                  showCheckmark: false,
                  selected: state.targetKb == kb,
                  onSelected: busy ? null : (_) => c.setTarget(kb),
                ),
            ]),
            const SizedBox(height: 12),
            TextFormField(
              enabled: !busy,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              decoration: const InputDecoration(
                  labelText: 'Ukuran lain', suffixText: 'KB'),
              onChanged: (v) {
                final kb = int.tryParse(v) ?? 0;
                if (kb >= 20) c.setTarget(kb);
              },
            ),
          ],
          gap,
          if (needsPdf)
            const Text('Berkas ini bukan PDF. Pilih PDF untuk diubah ke Word.')
          else if (busy)
            Row(children: [
              const SizedBox.square(
                  dimension: 24, child: CircularProgressIndicator()),
              const SizedBox(width: 16),
              Expanded(child: Text(state.busyLabel!)),
            ])
          else if (file != null && output == null)
            FilledButton(
              onPressed: () => _try(context, () async {
                await c.run();
                return null;
              }),
              child: Text(state.tool == Tool.compress
                  ? 'Kompres ke ${formatBytes(state.targetKb * 1024)}'
                  : 'Ubah ke Word'),
            ),
          if (output != null && !busy) ...[
            Text(output.summary, style: text.titleMedium),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, children: [
              FilledButton.icon(
                onPressed: () => _try(context,
                    () async => await c.save() ? 'Berkas tersimpan.' : null),
                icon: const Icon(Icons.download),
                label: const Text('Simpan'),
              ),
              OutlinedButton.icon(
                onPressed: () => _try(context, () async {
                  await c.share(shareOrigin(context));
                  return null;
                }),
                icon: const Icon(Icons.ios_share),
                label: const Text('Bagikan'),
              ),
              TextButton(onPressed: c.clear, child: const Text('Berkas lain')),
            ]),
          ],
        ]),
      ),
    );
  }
}
