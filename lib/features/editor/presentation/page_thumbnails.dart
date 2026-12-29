import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../document/domain/document_source.dart';
import '../../watermark/presentation/watermark_painter.dart';
import 'editor_controller.dart';
import '../../../core/l10n.dart';

final _thumbnailProvider = FutureProvider.autoDispose
    .family<ui.Image, (DocumentSource, int)>((ref, key) async {
  final image = await key.$1.renderPage(key.$2, longEdge: 320);
  ref.onDispose(image.dispose);
  return image;
});

/// Pages of the open document, with their watermark and redactions.
class PageThumbnails extends ConsumerWidget {
  const PageThumbnails({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final source = state.source;
    if (source == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        itemCount: source.pageCount,
        itemBuilder: (context, i) {
          final size = source.pageSize(i);
          final selected = i == state.page;
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Semantics(
              button: true,
              selected: selected,
              label: tr('Halaman ${i + 1}', 'Page ${i + 1}'),
              child: InkWell(
                onTap: () => ref.read(editorProvider.notifier).goTo(i),
                child: Column(children: [
                  Container(
                    foregroundDecoration: BoxDecoration(
                      border: Border.all(
                        color: selected ? scheme.primary : scheme.outlineVariant,
                        width: selected ? 3 : 1,
                      ),
                    ),
                    color: Colors.white,
                    child: AspectRatio(
                      aspectRatio: size.width / size.height,
                      child: ref
                          .watch(_thumbnailProvider((source, i)))
                          .maybeWhen(
                            data: (image) => CustomPaint(
                              foregroundPainter: OverlayPainter(
                                lines: state.content.lines,
                                style: state.style,
                                redactions: state.redactions[i] ?? const [],
                              ),
                              child: RawImage(image: image, fit: BoxFit.fill),
                            ),
                            orElse: () => const SizedBox.expand(),
                          ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  ExcludeSemantics(
                    child: Text('${i + 1}',
                        style: TextStyle(
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w400)),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );
  }
}
