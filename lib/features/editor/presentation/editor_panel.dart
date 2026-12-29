import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/desktop.dart';
import '../../watermark/domain/watermark_content.dart';
import '../../watermark/domain/watermark_style.dart';
import 'editor_controller.dart';
import '../../../core/l10n.dart';

const _inks = {
  0xFF1F3A8A: 'Biru',
  0xFFB42318: 'Merah',
  0xFF166534: 'Hijau',
  0xFF3F3F46: 'Abu-abu',
};

class EditorPanel extends ConsumerWidget {
  const EditorPanel({super.key, this.scroll, this.showHandle = false});

  final ScrollController? scroll;
  final bool showHandle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final c = ref.read(editorProvider.notifier);
    final content = state.content;
    final style = state.style;
    const gap = SizedBox(height: 16);

    final heading = Theme.of(context).textTheme.titleMedium;

    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (showHandle)
          Center(
            child: Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        SegmentedButton<CanvasTool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: CanvasTool.view, label: Text(tr('Lihat', 'View'))),
            ButtonSegment(value: CanvasTool.watermark, label: Text(tr('Geser', 'Move'))),
            ButtonSegment(value: CanvasTool.redact, label: Text(tr('Sensor', 'Redact'))),
          ],
          selected: {state.tool},
          onSelectionChanged: (s) => c.setTool(s.first),
        ),
        const SizedBox(height: 8),
        Text(
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            switch (state.tool) {
          CanvasTool.view => isDesktop
              ? tr('Putar roda tetikus di atas halaman untuk memperbesar.', 'Scroll the mouse wheel over the page to zoom.')
              : tr('Cubit halaman untuk memperbesar.', 'Pinch the page to zoom.'),
          CanvasTool.watermark => isDesktop
              ? tr('Seret untuk memindahkan watermark.', 'Drag to move the watermark.')
              : tr('Seret untuk memindahkan watermark. Cubit untuk mengubah '
                  'ukuran.', 'Drag to move the watermark. Pinch to resize it.'),
          CanvasTool.redact =>
            tr('Seret di atas bagian yang ingin ditutup. Bagian itu dihapus '
                'permanen dari hasil.', 'Drag over anything you want covered. It is removed from the result for good.'),
        }),
        if (state.tool == CanvasTool.redact)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: state.pageRedactions.isEmpty ? null : c.undoRedaction,
              icon: const Icon(Icons.undo),
              label: Text(tr('Urungkan sensor terakhir', 'Undo last redaction')),
            ),
          ),
        const Divider(height: 36),
        Text(tr('Isi watermark', 'Watermark text'), style: heading),
        gap,
        DropdownButtonFormField<DocumentType>(
          initialValue: state.documentType,
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyLarge,
          decoration: InputDecoration(labelText: tr('Jenis dokumen', 'Document type')),
          items: [
            for (final t in DocumentType.values)
              DropdownMenuItem(value: t, child: Text(t.label)),
          ],
          onChanged: (t) => c.setType(t!),
        ),
        gap,
        DropdownButtonFormField<Purpose>(
          initialValue: content.purpose,
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyLarge,
          decoration: InputDecoration(labelText: tr('Tujuan penggunaan', 'Purpose')),
          items: [
            for (final p in Purpose.values)
              DropdownMenuItem(value: p, child: Text(p.label)),
          ],
          onChanged: (p) => c.setContent(content.copyWith(purpose: p)),
        ),
        if (content.purpose == Purpose.custom) ...[
          gap,
          TextFormField(
            initialValue: content.customPurpose,
            maxLength: 60,
            decoration: InputDecoration(labelText: tr('Tulis tujuannya', 'Describe the purpose')),
            onChanged: (v) => c.setContent(
                ref.read(editorProvider).content.copyWith(customPurpose: v)),
          ),
        ],
        gap,
        TextFormField(
          initialValue: content.recipient,
          maxLength: 60,
          decoration: InputDecoration(
            labelText: tr('Nama penerima', 'Recipient'),
            hintText: 'PT Contoh Indonesia',
          ),
          onChanged: (v) => c.setContent(
              ref.read(editorProvider).content.copyWith(recipient: v)),
        ),
        const SizedBox(height: 4),
        _DateRow(
          label: tr('Dibuat', 'Created'),
          value: content.createdOn,
          onPicked: (d) => c.setContent(content.copyWith(createdOn: d)),
        ),
        _DateRow(
          label: tr('Berlaku hingga', 'Valid until'),
          value: content.validUntil,
          onPicked: (d) => c.setContent(content.copyWith(validUntil: d)),
          onClear: () => c.setContent(content.copyWith(clearValidUntil: true)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Larang penggunaan lain', 'Forbid other use')),
          value: content.forbidOtherUse,
          onChanged: (v) => c.setContent(content.copyWith(forbidOtherUse: v)),
        ),
        const Divider(height: 36),
        Text(tr('Tampilan', 'Appearance'), style: heading),
        const SizedBox(height: 4),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Ulangi di seluruh halaman', 'Repeat across the page')),
          subtitle: Text(tr('Lebih sulit dipotong dari gambar', 'Harder to crop out')),
          value: style.tiled,
          onChanged: (v) => c.setStyle(style.copyWith(tiled: v)),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final ink in _inks.entries)
            ChoiceChip(
              avatar: CircleAvatar(backgroundColor: Color(ink.key)),
              label: Text(trLabel(ink.value)),
              showCheckmark: false,
              selected: style.color == ink.key,
              onSelected: (_) => c.setStyle(style.copyWith(color: ink.key)),
            ),
        ]),
        gap,
        _SliderRow(tr('Kepekatan', 'Strength'), style.opacity, WatermarkStyle.minOpacity,
            WatermarkStyle.maxOpacity, (v) => c.setStyle(style.copyWith(opacity: v))),
        _SliderRow(tr('Ukuran', 'Size'), style.scale, WatermarkStyle.minScale,
            WatermarkStyle.maxScale, (v) => c.setStyle(style.copyWith(scale: v))),
        _SliderRow(tr('Kemiringan', 'Angle'), style.angleDegrees, -90, 90,
            (v) => c.setStyle(style.copyWith(angleDegrees: v))),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow(this.label, this.value, this.min, this.max, this.onChanged);
  final String label;
  final double value, min, max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(width: 92, child: Text(label)),
        Expanded(
          child: Semantics(
            label: label,
            child: Slider(value: value, min: min, max: max, onChanged: onChanged),
          ),
        ),
      ]);
}

class _DateRow extends StatelessWidget {
  const _DateRow({
    required this.label,
    required this.value,
    required this.onPicked,
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPicked;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        subtitle: Text(value == null ? tr('Tanpa batas', 'No expiry') : formatDateUi(value!)),
        trailing: value != null && onClear != null
            ? IconButton(
                tooltip: tr('Hapus masa berlaku', 'Remove expiry date'),
                icon: const Icon(Icons.clear),
                onPressed: onClear,
              )
            : const Icon(Icons.calendar_today_outlined),
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value ?? DateTime.now(),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked != null) onPicked(picked);
        },
      );
}
