import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/desktop.dart';
import '../../../app/drop_zone.dart';
import '../../editor/presentation/editor_page.dart'
    show shareOrigin, showMessage;
import '../domain/compression_plan.dart';
import '../domain/tool.dart';
import 'tools_controller.dart';
import 'tools_page.dart' show ToolIcon, toolsTab;

const _targets = [100, 200, 300, 500, 1024];

/// Shows the outcome of [work] or the reason it failed.
Future<void> attempt(
    BuildContext context, Future<String?> Function() work) async {
  try {
    final message = await work();
    if (message != null && context.mounted) showMessage(context, message);
  } on Object catch (e) {
    if (context.mounted) showMessage(context, '$e');
  }
}

class ToolRunPage extends ConsumerWidget {
  const ToolRunPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(toolsProvider);
    final c = ref.read(toolsProvider.notifier);
    final tool = s.tool;
    final ready = s.files.isNotEmpty && !s.isBusy && s.output == null;
    const gap = SizedBox(height: 20);

    final wide = MediaQuery.sizeOf(context).width >= 1000;
    void choose() => attempt(context, () async {
          await c.pick();
          return null;
        });
    final pick = OutlinedButton.icon(
      onPressed: s.isBusy ? null : choose,
      icon: Icon(tool.multiple ? Icons.add : Icons.folder_open),
      label: Text(tool.multiple ? 'Tambah berkas' : 'Ganti berkas'),
    );

    return PopScope(
      canPop: !s.isBusy,
      child: Scaffold(
        appBar: AppBar(title: wide ? null : Text(tool.label)),
        body: SafeArea(
          child: FileDrop(
            enabled: !s.isBusy && ref.watch(shellTabProvider) == toolsTab,
            onFiles: (files) => attempt(context, () async {
              final fitting = [
                for (final f in files)
                  if (tool.extensions
                      .contains(f.name.split('.').last.toLowerCase()))
                    f,
              ];
              if (fitting.isEmpty) {
                return 'Alat ini menerima ${tool.extensions.join(', ').toUpperCase()}.';
              }
              await c.add(tool.multiple ? fitting : [fitting.first]);
              return null;
            }),
            child: Align(
            alignment: wide ? Alignment.topLeft : Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 816 : 640),
              child: ListView(
                  padding: wide
                      ? const EdgeInsets.fromLTRB(48, 8, 48, 32)
                      : const EdgeInsets.all(20),
                  children: [
                if (wide)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ToolIcon(tool, size: 56),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tool.label,
                              style: Theme.of(context).textTheme.headlineMedium),
                          const SizedBox(height: 6),
                          Text(tool.description,
                              style: const TextStyle(height: 1.5)),
                        ],
                      ),
                    ),
                  ])
                else
                  Text(tool.description),
                gap,
                for (final (i, file) in s.files.indexed)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.description_outlined),
                    title: Text(file.name,
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text([
                      formatBytes(file.bytes.length),
                      if (!tool.multiple && s.pageCount > 0)
                        '${s.pageCount} halaman',
                    ].join(', ')),
                    trailing: tool.multiple
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              tooltip: 'Naikkan',
                              onPressed:
                                  i == 0 || s.isBusy ? null : () => c.moveUp(i),
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              tooltip: 'Keluarkan dari daftar',
                              onPressed: s.isBusy ? null : () => c.remove(i),
                              icon: const Icon(Icons.close),
                            ),
                          ])
                        : null,
                  ),
                if (s.files.isEmpty)
                  DropZone(
                    onPick: s.isBusy ? null : choose,
                    dropTitle: 'Seret berkas ke sini',
                    title: 'Buka berkas',
                    caption:
                        '${tool.multiple ? 'Bisa beberapa berkas sekaligus: ' : ''}'
                        '${tool.extensions.join(', ').toUpperCase()}',
                  )
                else
                  Align(alignment: Alignment.centerLeft, child: pick),
                if (s.files.isNotEmpty) ..._options(context, s, c),
                gap,
                if (s.isBusy)
                  Row(children: [
                    const SizedBox.square(
                        dimension: 24, child: CircularProgressIndicator()),
                    const SizedBox(width: 16),
                    Expanded(child: Text(s.busyLabel!)),
                  ]),
                if (ready)
                  FilledButton(
                    onPressed: () => attempt(context, () async {
                      await c.run();
                      return null;
                    }),
                    child: Text(tool == Tool.compress
                        ? 'Kompres ke ${formatBytes(s.targetKb * 1024)}'
                        : tool.action),
                  ),
                if (s.output != null && !s.isBusy)
                  OutputActions(
                    output: s.output!,
                    onSave: c.save,
                    onShare: () => c.share(shareOrigin(context)),
                  ),
              ]),
            ),
          )),
        ),
      ),
    );
  }

  List<Widget> _options(
      BuildContext context, ToolsState s, ToolsController c) {
    final heading = Theme.of(context).textTheme.titleMedium;
    switch (s.tool) {
      case Tool.compress:
        return [
          const SizedBox(height: 20),
          Text('Ukuran maksimal', style: heading),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final kb in _targets)
              ChoiceChip(
                label: Text(kb == 1024 ? '1 MB' : '$kb KB'),
                showCheckmark: false,
                selected: s.targetKb == kb,
                onSelected: s.isBusy ? null : (_) => c.setTarget(kb),
              ),
          ]),
          const SizedBox(height: 12),
          TextFormField(
            enabled: !s.isBusy,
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
        ];
      case Tool.split:
        return [
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pisahkan setiap halaman'),
            subtitle: const Text('Hasilnya satu ZIP berisi banyak PDF'),
            value: s.splitAll,
            onChanged: s.isBusy ? null : c.setSplitAll,
          ),
          if (!s.splitAll)
            TextFormField(
              enabled: !s.isBusy,
              initialValue: s.ranges,
              decoration: const InputDecoration(
                  labelText: 'Halaman yang diambil', hintText: '1-3, 5'),
              onChanged: c.setRanges,
            ),
        ];
      case Tool.jpgToPdf:
        return [
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Halaman A4'),
            subtitle: const Text('Jika mati, halaman mengikuti bentuk foto'),
            value: s.fitA4,
            onChanged: s.isBusy ? null : c.setFitA4,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Beri tepi putih'),
            value: s.margin,
            onChanged: s.isBusy ? null : c.setMargin,
          ),
        ];
      default:
        return const [];
    }
  }
}

class OutputActions extends StatelessWidget {
  const OutputActions(
      {super.key,
      required this.output,
      required this.onSave,
      required this.onShare});

  final ToolOutput output;
  final Future<bool> Function() onSave;
  final Future<void> Function() onShare;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(output.summary, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('${output.name}, ${formatBytes(output.bytes.length)}'),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 12, children: [
            FilledButton.icon(
              onPressed: () => attempt(context,
                  () async => await onSave() ? 'Berkas tersimpan.' : null),
              icon: const Icon(Icons.download),
              label: const Text('Simpan'),
            ),
            OutlinedButton.icon(
              onPressed: () => attempt(context, () async {
                await onShare();
                return null;
              }),
              icon: const Icon(Icons.ios_share),
              label: const Text('Bagikan'),
            ),
          ]),
        ],
      );
}
