import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/version.dart';
import '../../../app/brand_mark.dart';
import '../../../app/desktop.dart';
import '../../../app/providers.dart';
import '../../../core/l10n.dart';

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
            title: tr('Tampilan', 'Appearance'),
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: ThemeMode.system, label: Text(tr('Sistem', 'System'))),
                  ButtonSegment(value: ThemeMode.light, label: Text(tr('Terang', 'Light'))),
                  ButtonSegment(value: ThemeMode.dark, label: Text(tr('Gelap', 'Dark'))),
                ],
                selected: {ref.watch(themeModeProvider)},
                onSelectionChanged: (s) =>
                    ref.read(themeModeProvider.notifier).choose(s.first),
              ),
            ),
          ),
          _Section(
            title: tr('Bahasa', 'Language'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<AppLanguage>(
                  showSelectedIcon: false,
                  segments: [
                    for (final l in AppLanguage.values)
                      ButtonSegment(value: l, label: Text(l.label)),
                  ],
                  selected: {ref.watch(languageProvider)},
                  onSelectionChanged: (s) =>
                      ref.read(languageProvider.notifier).choose(s.first),
                ),
                const SizedBox(height: 10),
                Text(tr('Teks watermark tetap berbahasa Indonesia.',
                    'Watermark text stays in Indonesian.')),
              ],
            ),
          ),
          if (isDesktop)
            _Section(
              title: tr('Pintasan keyboard', 'Keyboard shortcuts'),
              child: Column(children: [
                for (final (keys, action) in [
                  ('$shortcutKey + O', tr('Buka dokumen', 'Open a document')),
                  ('$shortcutKey + S', tr('Simpan hasil', 'Save the result')),
                  (tr('$shortcutKey + 1 sampai 4', '$shortcutKey + 1 to 4'), tr('Pindah halaman', 'Switch pages')),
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
          _Section(
            title: tr('Privasi', 'Privacy'),
            child: Text(
              tr('DocNalar memproses dokumen di perangkat ini dan tidak '
              'membutuhkan akun. Dokumen asli tidak disimpan. Hasil yang Anda '
              'masukkan ke brankas dienkripsi dengan AES-256-GCM, dan kuncinya '
              'disimpan oleh sistem operasi. Jika aplikasi atau datanya '
              'dihapus, isi brankas ikut hilang.', 'DocNalar processes documents on this device and needs no account. Originals are not kept. Results you put in the vault are encrypted with AES-256-GCM, and the operating system holds the key. If you remove the app or its data, the vault is lost too.'),
              style: TextStyle(height: 1.55),
            ),
          ),
          _Section(
            title: tr('Tentang', 'About'),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                    color: const Color(0xFF14265E),
                    borderRadius: BorderRadius.circular(10)),
                child: const BrandMark(size: 36),
              ),
              const SizedBox(width: 14),
              const Expanded(child: Text('DocNalar $appVersion')),
              TextButton(
                onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'DocNalar',
                    applicationVersion: appVersion),
                child: Text(tr('Lisensi', 'Licences')),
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
                    Text(trLabel('Pengaturan'),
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
