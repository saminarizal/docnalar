import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/desktop.dart';
import '../../../app/drop_zone.dart';
import '../../editor/presentation/editor_page.dart'
    show shareOrigin, showMessage;
import '../domain/compression_plan.dart';
import '../domain/tool.dart';
import 'compress_options.dart';
import 'tools_controller.dart';
import 'tools_page.dart' show ToolIcon, toolsTab;
import '../../../core/l10n.dart';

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
    final ready = s.files.isNotEmpty &&
        !s.isBusy &&
        s.output == null &&
        (tool != Tool.compress || canCompress(s));
    const gap = SizedBox(height: 20);

    final wide = MediaQuery.sizeOf(context).width >= 1000;
    void choose() => attempt(context, () async {
          await c.pick();
          return null;
        });
    final pick = OutlinedButton.icon(
      onPressed: s.isBusy ? null : choose,
      icon: Icon(tool.multiple ? Icons.add : Icons.folder_open),
      label: Text(tool.multiple ? tr('Tambah berkas', 'Add files') : tr('Ganti berkas', 'Change file')),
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
                return tr('Alat ini menerima ${tool.extensions.join(', ').toUpperCase()}.', 'This tool accepts ${tool.extensions.join(', ').toUpperCase()}.');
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
                        tr('${s.pageCount} halaman', '${plural(s.pageCount, 'page')}'),
                    ].join(', ')),
                    trailing: tool.multiple
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              tooltip: tr('Naikkan', 'Move up'),
                              onPressed:
                                  i == 0 || s.isBusy ? null : () => c.moveUp(i),
                              icon: const Icon(Icons.arrow_upward),
                            ),
                            IconButton(
                              tooltip: tr('Keluarkan dari daftar', 'Remove from list'),
                              onPressed: s.isBusy ? null : () => c.remove(i),
                              icon: const Icon(Icons.close),
                            ),
                          ])
                        : null,
                  ),
                if (s.files.isEmpty)
                  DropZone(
                    onPick: s.isBusy ? null : choose,
                    dropTitle: tr('Seret berkas ke sini', 'Drop files here'),
                    title: tr('Buka berkas', 'Open a file'),
                    caption:
                        tr('${tool.multiple ? 'Bisa beberapa berkas sekaligus: ' : ''}'
                        '${tool.extensions.join(', ').toUpperCase()}', '${tool.multiple ? 'Several files at once: ' : ''}${tool.extensions.join(', ').toUpperCase()}'),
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
                        ? compressAction(s)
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
    switch (s.tool) {
      case Tool.compress:
        return [CompressOptions(state: s, controller: c)];
      case Tool.split:
        return [
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Pisahkan setiap halaman', 'Separate every page')),
            subtitle: Text(tr('Hasilnya satu ZIP berisi banyak PDF', 'Gives one ZIP with many PDFs')),
            value: s.splitAll,
            onChanged: s.isBusy ? null : c.setSplitAll,
          ),
          if (!s.splitAll)
            TextFormField(
              enabled: !s.isBusy,
              initialValue: s.ranges,
              decoration: InputDecoration(
                  labelText: tr('Halaman yang diambil', 'Pages to take'), hintText: '1-3, 5'),
              onChanged: c.setRanges,
            ),
        ];
      case Tool.pdfToWord:
        final options = {
          WordLayout.auto: (
            tr('Otomatis', 'Automatic'),
            tr('Sertifikat dan formulir dibuat sama seperti PDF, surat dan laporan dibuat mengalir.',
                'Certificates and forms keep their exact look, letters and reports flow.'),
          ),
          WordLayout.exact: (
            tr('Sama seperti PDF', 'Same as the PDF'),
            tr('Teks berada di kotak teks, tepat di tempat aslinya.',
                'Text goes into text boxes, exactly where it was.'),
          ),
          WordLayout.flow: (
            tr('Teks mengalir', 'Flowing text'),
            tr('Paragraf biasa, paling mudah untuk mengubah isi yang panjang.',
                'Normal paragraphs, easiest for editing long text.'),
          ),
        };
        return [
          const SizedBox(height: 20),
          Text(tr('Tata letak di Word', 'Layout in Word'),
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in options.entries)
              ChoiceChip(
                label: Text(e.value.$1),
                showCheckmark: false,
                selected: s.wordLayout == e.key,
                onSelected: s.isBusy ? null : (_) => c.setWordLayout(e.key),
              ),
          ]),
          const SizedBox(height: 8),
          Text(options[s.wordLayout]!.$2),
        ];
      case Tool.jpgToPdf:
        return [
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Halaman A4', 'A4 pages')),
            subtitle: Text(tr('Jika mati, halaman mengikuti bentuk foto', 'When off, each page follows its picture')),
            value: s.fitA4,
            onChanged: s.isBusy ? null : c.setFitA4,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Beri tepi putih', 'Add a white margin')),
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
                  () async => await onSave() ? tr('Berkas tersimpan.', 'File saved.') : null),
              icon: const Icon(Icons.download),
              label: Text(tr('Simpan', 'Save')),
            ),
            OutlinedButton.icon(
              onPressed: () => attempt(context, () async {
                await onShare();
                return null;
              }),
              icon: const Icon(Icons.ios_share),
              label: Text(tr('Bagikan', 'Share')),
            ),
          ]),
        ],
      );
}
