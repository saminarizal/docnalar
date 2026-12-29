import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'desktop.dart';
import '../core/l10n.dart';

/// Dashed area with a file button. Mentions dragging only where it works.
class DropZone extends ConsumerWidget {
  const DropZone({
    super.key,
    required this.onPick,
    required this.dropTitle,
    required this.title,
    required this.caption,
    this.hint,
  });

  final VoidCallback? onPick;
  final String dropTitle, title, caption;

  /// Shortcut shown on the button.
  final String? hint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ref.watch(dropSupportedProvider) ? dropTitle : title,
            style: theme.textTheme.titleLarge),
        const SizedBox(height: 6),
        Text(caption,
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
    final button = FilledButton.icon(
      onPressed: onPick,
      icon: const Icon(Icons.folder_open),
      label: Text(tr('Pilih berkas', 'Choose file')),
    );
    return CustomPaint(
      painter: _DashedBorder(theme.colorScheme.outline),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: LayoutBuilder(builder: (context, box) {
          final action =
              hint == null ? button : Tooltip(message: hint, child: button);
          return box.maxWidth < 400
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  words,
                  const SizedBox(height: 18),
                  action,
                ])
              : Row(children: [
                  Expanded(child: words),
                  const SizedBox(width: 20),
                  action,
                ]);
        }),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1), const Radius.circular(12)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final part in outline.computeMetrics()) {
      for (var d = 0.0; d < part.length; d += 13) {
        canvas.drawPath(part.extractPath(d, d + 7), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color;
}
