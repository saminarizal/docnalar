import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/tool.dart';
import 'edit_pdf_page.dart';
import 'tool_run_page.dart';
import 'tools_controller.dart';

IconData toolIcon(Tool tool) => switch (tool) {
      Tool.merge => Icons.library_add_outlined,
      Tool.split => Icons.content_cut,
      Tool.compress => Icons.compress,
      Tool.edit => Icons.edit_outlined,
      Tool.pdfToWord || Tool.wordToPdf => Icons.article_outlined,
      Tool.pdfToPowerPoint || Tool.powerPointToPdf => Icons.slideshow_outlined,
      Tool.pdfToExcel || Tool.excelToPdf => Icons.table_chart_outlined,
      Tool.pdfToJpg || Tool.jpgToPdf => Icons.image_outlined,
    };

/// All tools, grouped by what happens to the document.
class ToolsPage extends ConsumerWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    void open(Tool tool) {
      ref.read(toolsProvider.notifier).start(tool);
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) =>
            tool == Tool.edit ? const EditPdfPage() : const ToolRunPage(),
      ));
    }

    return LayoutBuilder(builder: (context, box) {
      final columns = (box.maxWidth / 230).floor().clamp(2, 4);
      const gap = 12.0;
      final width = (box.maxWidth - 40 - gap * (columns - 1)) / columns;
      return ListView(padding: const EdgeInsets.all(20), children: [
        Text('Alat dokumen', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 4),
        const Text('Semua alat bekerja di perangkat ini, tanpa internet.'),
        for (final group in ToolGroup.values) ...[
          const SizedBox(height: 24),
          Text(group.label, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          Wrap(spacing: gap, runSpacing: gap, children: [
            for (final tool in Tool.values.where((t) => t.group == group))
              SizedBox(
                width: width,
                child: Material(
                  color: theme.colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => open(tool),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 16),
                      child: Row(children: [
                        Icon(toolIcon(tool), color: theme.colorScheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(tool.label,
                              style: theme.textTheme.titleSmall),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ],
      ]);
    });
  }
}
