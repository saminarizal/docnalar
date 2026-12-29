import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/desktop.dart';
import '../../../app/providers.dart';
import '../../editor/presentation/editor_page.dart' show shareOrigin, showMessage;
import '../../tools/domain/compression_plan.dart' show formatBytes;
import '../../watermark/domain/watermark_content.dart' show formatDateId;
import '../domain/vault_repository.dart';

class VaultPage extends ConsumerStatefulWidget {
  const VaultPage({super.key});

  @override
  ConsumerState<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends ConsumerState<VaultPage> {
  String _query = '';

  bool _matches(VaultDocument d) =>
      '${d.title} ${d.recipient} ${d.documentType} ${d.purpose}'
          .toLowerCase()
          .contains(_query.toLowerCase().trim());

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 760;
        final theme = Theme.of(context);
        final docs = ref.watch(vaultProvider);
        final edge = wide ? 48.0 : 20.0;
        final title = Text('Brankas',
            style: wide
                ? theme.textTheme.headlineMedium
                : theme.textTheme.headlineSmall);
        final search = TextField(
          decoration: const InputDecoration(
            hintText: 'Cari judul atau penerima',
            prefixIcon: Icon(Icons.search),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v),
        );
        final any = docs.value?.isNotEmpty ?? false;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding:
                  EdgeInsets.fromLTRB(edge, wide ? 40 : 20, edge, wide ? 24 : 8),
              child: wide
                  ? Row(children: [
                      Expanded(child: title),
                      if (any) SizedBox(width: 320, child: search),
                    ])
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          title,
                          if (any) ...[const SizedBox(height: 12), search],
                        ]),
            ),
            Expanded(
              child: docs.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('$e', textAlign: TextAlign.center),
                  ),
                ),
                data: (all) {
                  if (all.isEmpty) return const _EmptyVault();
                  final shown = all.where(_matches).toList();
                  if (shown.isEmpty) {
                    return Center(
                        child: Text('Tidak ada dokumen yang cocok dengan '
                            '"${_query.trim()}".'));
                  }
                  if (!wide) {
                    return ListView.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) => _VaultTile(shown[i]),
                    );
                  }
                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(edge, 0, edge, 32),
                    child: Material(
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        side: BorderSide(
                            color: theme.colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(children: [
                        const _VaultHeader(),
                        for (final d in shown) ...[
                          const Divider(height: 1),
                          _VaultRow(d),
                        ],
                      ]),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      });
}

class _EmptyVault extends ConsumerWidget {
  const _EmptyVault();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  shape: BoxShape.circle),
              child: Icon(Icons.lock_outline,
                  size: 38, color: theme.colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 20),
            Text('Brankas masih kosong', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
              'Hasil watermark yang Anda simpan ke brankas muncul di sini dan '
              'dienkripsi di perangkat ini.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => ref.read(shellTabProvider.notifier).open(0),
              child: const Text('Lindungi dokumen'),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Column widths shared by the header and the rows.
class _Columns extends StatelessWidget {
  const _Columns({required this.cells});
  final List<Widget> cells;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
        child: Row(children: [
          Expanded(flex: 5, child: cells[0]),
          const SizedBox(width: 16),
          Expanded(flex: 3, child: cells[1]),
          const SizedBox(width: 16),
          Expanded(flex: 3, child: cells[2]),
          const SizedBox(width: 16),
          SizedBox(width: 144, child: cells[3]),
        ]),
      );
}

class _VaultHeader extends StatelessWidget {
  const _VaultHeader();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant);
    return _Columns(cells: [
      Text('Dokumen', style: style),
      Text('Penerima', style: style),
      Text('Masa berlaku', style: style),
      const SizedBox(),
    ]);
  }
}

class _VaultRow extends ConsumerWidget {
  const _VaultRow(this.doc);
  final VaultDocument doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted =
        theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final expired = doc.isExpired(DateTime.now());
    final until = doc.validUntil;
    void run(String action) => _vaultAction(context, ref, doc, action);
    return _Columns(cells: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(doc.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall),
        const SizedBox(height: 3),
        Text(
            '${doc.documentType}, ${doc.pageCount} halaman, '
            '${formatBytes(doc.sizeBytes)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted),
      ]),
      Text(doc.recipient, maxLines: 2, overflow: TextOverflow.ellipsis),
      if (until == null)
        Text('Tanpa batas', style: muted)
      else
        Text(
          expired
              ? 'Habis ${formatDateId(until)}'
              : 'Sampai ${formatDateId(until)}',
          style: TextStyle(
              color: expired ? scheme.error : null,
              fontWeight: expired ? FontWeight.w600 : null),
        ),
      Row(children: [
        IconButton(
            tooltip: 'Simpan salinan',
            onPressed: () => run('save'),
            icon: const Icon(Icons.download)),
        IconButton(
            tooltip: 'Bagikan',
            onPressed: () => run('share'),
            icon: const Icon(Icons.ios_share)),
        IconButton(
            tooltip: 'Hapus',
            onPressed: () => run('delete'),
            icon: const Icon(Icons.delete_outline)),
      ]),
    ]);
  }
}

class _VaultTile extends ConsumerWidget {
  const _VaultTile(this.doc);
  final VaultDocument doc;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
        onSelected: (choice) => _vaultAction(context, ref, doc, choice),
      ),
    );
  }
}

Future<void> _vaultAction(BuildContext context, WidgetRef ref,
    VaultDocument doc, String action) async {
  final repo = ref.read(vaultRepositoryProvider);
  final files = ref.read(fileGatewayProvider);
  final vault = ref.read(vaultProvider.notifier);
  final origin = shareOrigin(context);
  String? message;
  try {
    switch (action) {
      case 'share':
        await files.share(doc.title, await repo.read(doc.id), origin: origin);
      case 'save':
        if (await files.saveAs(doc.title, await repo.read(doc.id))) {
          message = 'Salinan tersimpan.';
        }
      default:
        if (await _confirmDelete(context)) {
          await vault.delete(doc.id);
          message = 'Dokumen dihapus.';
        }
    }
  } on Object catch (e) {
    message = '$e';
  }
  if (message != null && context.mounted) showMessage(context, message);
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
