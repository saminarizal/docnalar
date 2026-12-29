import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/desktop.dart';
import '../domain/tool.dart';
import 'edit_pdf_page.dart';
import 'tool_run_page.dart';
import 'tools_controller.dart';
import '../../../core/l10n.dart';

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

String _summary(Tool tool) => switch (tool) {
      Tool.merge => tr('Satukan beberapa PDF', 'Join several PDFs'),
      Tool.split => tr('Ambil atau pisahkan halaman', 'Take out or separate pages'),
      Tool.compress => tr('Kecilkan sampai ukuran tertentu', 'Shrink to a set size'),
      Tool.edit => tr('Tambah teks, coretan, atau gambar', 'Add text, drawings or pictures'),
      Tool.pdfToWord => tr('Jadi paragraf yang bisa disunting', 'Editable paragraphs'),
      Tool.pdfToPowerPoint => tr('Satu slide per halaman', 'One slide per page'),
      Tool.pdfToExcel => tr('Teks ke baris dan kolom', 'Text into rows and columns'),
      Tool.pdfToJpg => tr('Satu gambar per halaman', 'One picture per page'),
      Tool.wordToPdf => tr('Dari berkas DOCX', 'From DOCX files'),
      Tool.powerPointToPdf => tr('Dari berkas PPTX', 'From PPTX files'),
      Tool.excelToPdf => tr('Dari berkas XLSX', 'From XLSX files'),
      Tool.jpgToPdf => tr('Foto menjadi halaman', 'Photos become pages'),
    };

/// The ink of each group: blue, green and brown stamp pads.
(Color, Color) _groupInk(ToolGroup group, bool dark) => switch (group) {
      ToolGroup.arrange => dark
          ? (const Color(0xFFAFC1FF), const Color(0xFF25325A))
          : (const Color(0xFF1F3A8A), const Color(0xFFE2E8F8)),
      ToolGroup.fromPdf => dark
          ? (const Color(0xFF8FD6A8), const Color(0xFF1B3B28))
          : (const Color(0xFF166534), const Color(0xFFDDF0E3)),
      ToolGroup.toPdf => dark
          ? (const Color(0xFFF3C26B), const Color(0xFF3D2F17))
          : (const Color(0xFF8A4B00), const Color(0xFFFBECD2)),
    };

void openTool(BuildContext context, WidgetRef ref, Tool tool) {
  if (ref.read(toolsProvider).isBusy) return;
  ref.read(toolsProvider.notifier).start(tool);
  ref.read(shellTabProvider.notifier).open(toolsTab);
  toolsNavigator.currentState
    ?..popUntil((r) => r.isFirst)
    ..push(MaterialPageRoute<void>(
      builder: (_) =>
          tool == Tool.edit ? const EditPdfPage() : const ToolRunPage(),
    ));
}

const toolsTab = 1;
final toolsNavigator = GlobalKey<NavigatorState>();

/// Keeps the sidebar or bottom bar in view while a tool is open.
class ToolsTab extends ConsumerWidget {
  const ToolsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => NavigatorPopHandler(
        enabled: ref.watch(shellTabProvider) == toolsTab,
        onPopWithResult: (Object? _) => toolsNavigator.currentState?.maybePop(),
        child: Navigator(
          key: toolsNavigator,
          onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: ToolsPage())),
        ),
      );
}

/// Coloured tile that marks a tool.
class ToolIcon extends StatelessWidget {
  const ToolIcon(this.tool, {super.key, this.size = 46});
  final Tool tool;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (ink, pad) =
        _groupInk(tool.group, Theme.of(context).brightness == Brightness.dark);
    return Container(
      width: size,
      height: size,
      decoration:
          BoxDecoration(color: pad, borderRadius: BorderRadius.circular(8)),
      child: Icon(toolIcon(tool), color: ink, size: size * .54),
    );
  }
}

/// All tools, grouped by what happens to the document.
class ToolsPage extends ConsumerWidget {
  const ToolsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 760;
      final edge = wide ? 48.0 : 20.0;
      final room = (box.maxWidth - edge * 2).clamp(0.0, 1180.0);
      final columns = wide ? 4 : (box.maxWidth / 230).floor().clamp(2, 4);
      const gap = 14.0;
      final width = (room - gap * (columns - 1)) / columns;
      return ListView(
        padding: EdgeInsets.fromLTRB(edge, wide ? 40 : 20, edge, 32),
        children: [
          Text(tr('Alat dokumen', 'Document tools'),
              style: wide
                  ? theme.textTheme.headlineMedium
                  : theme.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(tr('Semua alat bekerja di perangkat ini, tanpa internet.', 'All tools work on this device, without internet.'),
              style: theme.textTheme.bodyLarge?.copyWith(color: muted)),
          for (final group in ToolGroup.values) ...[
            SizedBox(height: wide ? 32 : 24),
            Text(group.label, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(spacing: gap, runSpacing: gap, children: [
              for (final tool in Tool.values.where((t) => t.group == group))
                SizedBox(
                  width: width,
                  child: _ToolCard(
                      tool: tool,
                      wide: wide,
                      onTap: () => openTool(context, ref, tool)),
                ),
            ]),
          ],
        ],
      );
    });
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard(
      {required this.tool, required this.wide, required this.onTap});
  final Tool tool;
  final bool wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (_, pad) =
        _groupInk(tool.group, theme.brightness == Brightness.dark);
    final icon = ToolIcon(tool, size: wide ? 46 : 38);
    final label = Text(tool.label,
        style: wide ? theme.textTheme.titleMedium : theme.textTheme.titleSmall);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: pad.withValues(alpha: .55),
        child: wide
            ? Container(
                constraints: const BoxConstraints(minHeight: 168),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const SizedBox(height: 16),
                    label,
                    const SizedBox(height: 5),
                    Text(_summary(tool),
                        style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  icon,
                  const SizedBox(width: 10),
                  Expanded(child: label),
                ]),
              ),
      ),
    );
  }
}
