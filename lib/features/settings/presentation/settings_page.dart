import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Pengaturan', style: text.headlineSmall),
      const SizedBox(height: 24),
      Text('Tampilan', style: text.titleMedium),
      const SizedBox(height: 12),
      Align(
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
      const SizedBox(height: 32),
      Text('Privasi', style: text.titleMedium),
      const SizedBox(height: 8),
      const Text(
        'DocNalar memproses dokumen di perangkat ini dan tidak membutuhkan '
        'akun. Dokumen asli tidak disimpan. Hasil yang Anda masukkan ke '
        'brankas dienkripsi dengan AES-256-GCM, dan kuncinya disimpan oleh '
        'sistem operasi. Jika aplikasi atau datanya dihapus, isi brankas ikut '
        'hilang.',
      ),
      const SizedBox(height: 32),
      const Align(
        alignment: Alignment.centerLeft,
        child: AboutListTile(
          applicationName: 'DocNalar',
          applicationVersion: '0.1.1',
          child: Text('Tentang dan lisensi'),
        ),
      ),
    ]);
  }
}
