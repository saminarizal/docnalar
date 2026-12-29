import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/brand_mark.dart';
import '../../../app/desktop.dart';
import '../../../app/providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 760;
        final edge = wide ? 48.0 : 20.0;
        final text = Theme.of(context).textTheme;
        final sections = [
          _Section(
            title: 'Tampilan',
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
                  ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
                ],
                selected: {ref.watch(themeModeProvider)},
                onSelectionChanged: (s) =>
                    ref.read(themeModeProvider.notifier).choose(s.first),
              ),
            ),
          ),
          if (isDesktop)
            _Section(
              title: 'Pintasan keyboard',
              child: Column(children: [
                for (final (keys, action) in [
                  ('$shortcutKey + O', 'Buka dokumen'),
                  ('$shortcutKey + S', 'Simpan hasil'),
                  ('$shortcutKey + 1 sampai 4', 'Pindah halaman'),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Expanded(child: Text(action)),
                      Text(keys,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
              ]),
            ),
          const _Section(
            title: 'Privasi',
            child: Text(
              'DocNalar memproses dokumen di perangkat ini dan tidak '
              'membutuhkan akun. Dokumen asli tidak disimpan. Hasil yang Anda '
              'masukkan ke brankas dienkripsi dengan AES-256-GCM, dan kuncinya '
              'disimpan oleh sistem operasi. Jika aplikasi atau datanya '
              'dihapus, isi brankas ikut hilang.',
              style: TextStyle(height: 1.55),
            ),
          ),
          _Section(
            title: 'Tentang',
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: const Color(0xFF14265E),
                    borderRadius: BorderRadius.circular(10)),
                child: const BrandMark(size: 36),
              ),
              const SizedBox(width: 14),
              const Expanded(child: Text('DocNalar 0.3.0')),
              TextButton(
                onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'DocNalar',
                    applicationVersion: '0.3.0'),
                child: const Text('Lisensi'),
              ),
            ]),
          ),
        ];
        return ListView(
          padding: EdgeInsets.fromLTRB(edge, wide ? 40 : 20, edge, 32),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Pengaturan',
                        style: wide ? text.headlineMedium : text.headlineSmall),
                    const SizedBox(height: 8),
                    for (final (i, s) in sections.indexed) ...[
                      if (i > 0) const Divider(),
                      s,
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      });
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      );
}
