import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../document/domain/redaction.dart';
import '../../watermark/domain/watermark_style.dart';
import '../../watermark/presentation/watermark_painter.dart';
import 'editor_controller.dart';
import '../../../core/l10n.dart';

class PageCanvas extends ConsumerStatefulWidget {
  const PageCanvas({super.key});

  @override
  ConsumerState<PageCanvas> createState() => _PageCanvasState();
}

class _PageCanvasState extends ConsumerState<PageCanvas> {
  final _zoom = TransformationController();
  WatermarkStyle _startStyle = const WatermarkStyle();
  Offset _start = Offset.zero;
  Redaction? _draft;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _onStart(ScaleStartDetails d) {
    _start = d.localFocalPoint;
    _startStyle = ref.read(editorProvider).style;
  }

  void _onUpdate(ScaleUpdateDetails d, Size size, CanvasTool tool) {
    final now = d.localFocalPoint;
    if (tool == CanvasTool.redact) {
      setState(() => _draft = Redaction.fromCorners(
            _start.dx / size.width,
            _start.dy / size.height,
            now.dx / size.width,
            now.dy / size.height,
          ));
      return;
    }
    // One finger moves; two fingers also resize and rotate.
    ref.read(editorProvider.notifier).setStyle(_startStyle.copyWith(
          centerX: _startStyle.centerX + (now.dx - _start.dx) / size.width,
          centerY: _startStyle.centerY + (now.dy - _start.dy) / size.height,
          scale: _startStyle.scale * d.scale,
          angleDegrees: _startStyle.angleDegrees + d.rotation * 180 / math.pi,
        ));
  }

  void _onEnd(ScaleEndDetails _) {
    final draft = _draft;
    if (draft == null) return;
    setState(() => _draft = null);
    ref.read(editorProvider.notifier).addRedaction(draft);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(editorProvider);
    final source = state.source;
    if (source == null) return const SizedBox.shrink();
    final controller = ref.read(editorProvider.notifier);
    final image = ref.watch(pageImageProvider((source, state.page)));
    final editing = state.tool != CanvasTool.view;

    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Column(children: [
        Expanded(
          child: image.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (img) => InteractiveViewer(
              transformationController: _zoom,
              panEnabled: !editing,
              scaleEnabled: !editing,
              maxScale: 6,
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: img.width / img.height,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                              color: Color(0x2E101A3C),
                              blurRadius: 24,
                              offset: Offset(0, 8)),
                        ],
                      ),
                      child: LayoutBuilder(builder: (context, box) {
                      final size = box.biggest;
                      final page = CustomPaint(
                        foregroundPainter: OverlayPainter(
                          lines: state.content.lines,
                          style: state.style,
                          redactions: state.pageRedactions,
                          draft: _draft,
                        ),
                        child: RawImage(image: img, fit: BoxFit.fill),
                      );
                      if (!editing) return page;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onScaleStart: _onStart,
                        onScaleUpdate: (d) => _onUpdate(d, size, state.tool),
                        onScaleEnd: _onEnd,
                        child: page,
                      );
                    })),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (source.pageCount > 1)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
              tooltip: tr('Halaman sebelumnya', 'Previous page'),
              onPressed: state.page > 0
                  ? () => controller.goTo(state.page - 1)
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text(tr('${state.page + 1} dari ${source.pageCount}', '${state.page + 1} of ${source.pageCount}')),
            IconButton(
              tooltip: tr('Halaman berikutnya', 'Next page'),
              onPressed: state.page + 1 < source.pageCount
                  ? () => controller.goTo(state.page + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ]),
      ]),
    );
  }
}
