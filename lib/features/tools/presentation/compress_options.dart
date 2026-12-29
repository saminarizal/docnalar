import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n.dart';
import '../domain/compression_plan.dart';
import 'tools_controller.dart';

const _limits = [100, 200, 300, 500, 1024, 2048, 5120];

/// "about", because long documents are measured from a few pages.
String _about(CompressionPlan plan, int bytes) =>
    '${plan.exact ? '' : '± '}${formatBytes(bytes)}';

/// False when the file is best left as it is.
bool canCompress(ToolsState s) =>
    s.plan == null || s.plan!.options.isNotEmpty;

String compressAction(ToolsState s) {
  final chosen = s.chosenSize;
  if (chosen != null) {
    final size = _about(s.plan!, chosen.bytes);
    return tr('Kompres menjadi $size', 'Compress to $size');
  }
  final size = formatBytes(s.targetKb * 1024);
  return tr('Kompres sampai di bawah $size', 'Compress to under $size');
}

/// The sizes this file can get, with the advised one marked, and a maximum
/// size for upload forms that ask for one.
class CompressOptions extends StatelessWidget {
  const CompressOptions(
      {super.key, required this.state, required this.controller});

  final ToolsState state;
  final ToolsController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final plan = state.plan;
    if (plan == null && state.isBusy) return const SizedBox.shrink();
    if (plan != null && plan.options.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 20),
        child: Text(
          tr('Berkas ini sudah padat (${formatBytes(plan.originalBytes)}). Sebaiknya kirim apa adanya, karena kompresi tidak akan membuatnya lebih kecil.',
              'This file is already compact (${formatBytes(plan.originalBytes)}). Send it as it is, because compressing would not make it smaller.'),
          style: const TextStyle(height: 1.5),
        ),
      );
    }

    final limits = [
      for (final kb in _limits)
        if (plan == null || kb * 1024 < plan.originalBytes) kb,
    ];
    final tooSmall = plan != null &&
        state.level == null &&
        !plan.canReach(state.targetKb * 1024);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (plan != null) ...[
        const SizedBox(height: 20),
        Text(tr('Pilih ukuran hasil', 'Choose the resulting size'),
            style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        for (final o in plan.options)
          _SizeTile(
            option: o,
            size: _about(plan, o.bytes),
            saved: plan.savedPercent(o),
            advised: o == plan.recommended,
            selected: o.level == state.level,
            onTap: state.isBusy ? null : () => controller.setLevel(o.level),
          ),
      ],
      const SizedBox(height: 20),
      Text(
          plan == null
              ? tr('Ukuran maksimal', 'Maximum size')
              : tr('Atau tentukan ukuran maksimal', 'Or set a maximum size'),
          style: theme.textTheme.titleMedium),
      if (plan != null) ...[
        const SizedBox(height: 4),
        Text(tr(
            'Untuk formulir yang membatasi ukuran unggahan. Berkas ini bisa mencapai ${_about(plan, plan.smallestBytes!)}.',
            'For forms that limit the upload size. This file can get down to ${_about(plan, plan.smallestBytes!)}.')),
      ],
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final kb in limits)
          ChoiceChip(
            label: Text(kb >= 1024 ? '${kb ~/ 1024} MB' : '$kb KB'),
            showCheckmark: false,
            selected: state.level == null && state.targetKb == kb,
            onSelected: state.isBusy || !(plan?.canReach(kb * 1024) ?? true)
                ? null
                : (_) => controller.setTarget(kb),
          ),
      ]),
      const SizedBox(height: 12),
      TextFormField(
        // A new file starts with an empty field.
        key: ObjectKey(state.files.first),
        enabled: !state.isBusy,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(5),
        ],
        decoration: InputDecoration(
          labelText: tr('Ukuran lain', 'Other size'),
          suffixText: 'KB',
          helperMaxLines: 3,
          helperText: tooSmall
              ? tr('Terlalu kecil untuk berkas ini. Hasilnya akan sekitar ${formatBytes(plan.smallestBytes!)}.',
                  'Too small for this file. The result will be about ${formatBytes(plan.smallestBytes!)}.')
              : null,
        ),
        onChanged: (v) {
          final kb = int.tryParse(v) ?? 0;
          if (kb >= 20) controller.setTarget(kb);
        },
      ),
    ]);
  }
}

class _SizeTile extends StatelessWidget {
  const _SizeTile({
    required this.option,
    required this.size,
    required this.saved,
    required this.advised,
    required this.selected,
    required this.onTap,
  });

  final SizeOption option;
  final String size;
  final int saved;
  final bool advised, selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 2 : 1),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MergeSemantics(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: selected,
          child: Material(
            color: selected ? scheme.primaryContainer : Colors.transparent,
            shape: shape,
            child: InkWell(
              customBorder: shape,
              onTap: onTap,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      color:
                          selected ? scheme.primary : scheme.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(option.title, style: text.titleSmall),
                            if (advised)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(tr('Disarankan', 'Recommended'),
                                    style: text.labelSmall
                                        ?.copyWith(color: scheme.onPrimary)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(option.note, style: text.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(size, style: text.titleMedium),
                      Text(tr('hemat $saved%', '$saved% smaller'),
                          style: text.bodySmall),
                    ],
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
