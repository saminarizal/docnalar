import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../editor/presentation/editor_page.dart' show shareOrigin, showMessage;
import '../../watermark/domain/watermark_content.dart' show formatDateId;
import '../domain/vault_repository.dart';

class VaultPage extends ConsumerWidget {
  const VaultPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: Text('Brankas', style: text.headlineSmall),
      ),
      Expanded(
        child: ref.watch(vaultProvider).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('$e', textAlign: TextAlign.center),
                ),
              ),
              data: (docs) => docs.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Belum ada dokumen. Hasil watermark yang Anda simpan '
                          'ke brankas muncul di sini dalam bentuk terenkripsi.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: docs.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) => _VaultTile(docs[i]),
                    ),
            ),
      ),
    ]);
  }
}

class _VaultTile extends ConsumerWidget {
  const _VaultTile(this.doc);
  final VaultDocument doc;

  Future<void> _run(BuildContext context, Future<String?> Function() work) async {
    try {
      final message = await work();
      if (message != null && context.mounted) showMessage(context, message);
    } on Object catch (e) {
      if (context.mounted) showMessage(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(vaultRepositoryProvider);
    final files = ref.read(fileGatewayProvider);
    final expired = doc.isExpired(DateTime.now());
    final until = doc.validUntil;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      title: Text(doc.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text([
        '${doc.documentType}, ${doc.pageCount} halaman',
        'Untuk ${doc.recipient}',
        if (until != null)
          expired
              ? 'Kedaluwarsa sejak ${formatDateId(until)}'
              : 'Berlaku hingga ${formatDateId(until)}',
      ].join('\n')),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        tooltip: 'Tindakan',
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'share', child: Text('Bagikan')),
          PopupMenuItem(value: 'save', child: Text('Simpan salinan')),
          PopupMenuItem(value: 'delete', child: Text('Hapus')),
        ],
        onSelected: (choice) => _run(context, () async {
          switch (choice) {
            case 'share':
              final origin = shareOrigin(context);
              await files.share(doc.title, await repo.read(doc.id),
                  origin: origin);
              return null;
            case 'save':
              return await files.saveAs(doc.title, await repo.read(doc.id))
                  ? 'Salinan tersimpan.'
                  : null;
            default:
              if (!await _confirmDelete(context)) return null;
              await ref.read(vaultProvider.notifier).delete(doc.id);
              return 'Dokumen dihapus.';
          }
        }),
      ),
    );
  }

  Future<bool> _confirmDelete(BuildContext context) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Hapus dokumen ini?'),
          content: const Text(
              'Dokumen dihapus dari brankas dan tidak bisa dikembalikan.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Batal')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Hapus')),
          ],
        ),
      ) ??
      false;
}
