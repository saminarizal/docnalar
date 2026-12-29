import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/desktop.dart';
import '../../../app/providers.dart';
import '../../editor/presentation/editor_page.dart' show shareOrigin, showMessage;
import '../../tools/domain/compression_plan.dart' show formatBytes;
import '../../watermark/domain/watermark_content.dart' show DocumentType, formatDateUi;
import '../domain/vault_repository.dart';
import '../../../core/l10n.dart';

class VaultPage extends ConsumerStatefulWidget {
  const VaultPage({super.key});

  @override
  ConsumerState<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends ConsumerState<VaultPage> {
  String _query = '';

  bool _matches(VaultDocument d) =>
      '${d.title} ${d.recipient} ${DocumentType.labelOf(d.documentType)} ${d.purpose}'
          .toLowerCase()
          .contains(_query.toLowerCase().trim());

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final wide = box.maxWidth >= 760;
        final theme = Theme.of(context);
        final docs = ref.watch(vaultProvider);
        final edge = wide ? 48.0 : 20.0;
        final title = Text(trLabel('Brankas'),
            style: wide
                ? theme.textTheme.headlineMedium
                : theme.textTheme.headlineSmall);
        final search = TextField(
          decoration: InputDecoration(
            hintText: tr('Cari judul atau penerima', 'Search title or recipient'),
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
                        child: Text(tr('Tidak ada dokumen yang cocok dengan '
                            '"${_query.trim()}".', 'No document matches "${_query.trim()}".')));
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
            Text(tr('Brankas masih kosong', 'The vault is empty'), style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              tr('Hasil watermark yang Anda simpan ke brankas muncul di sini dan '
              'dienkripsi di perangkat ini.', 'Watermarked results you save to the vault appear here, encrypted on this device.'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => ref.read(shellTabProvider.notifier).open(0),
              child: Text(tr('Lindungi dokumen', 'Protect a document')),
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
      Text(tr('Dokumen', 'Document'), style: style),
      Text(tr('Penerima', 'Recipient'), style: style),
      Text(tr('Masa berlaku', 'Validity'), style: style),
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
            tr('${DocumentType.labelOf(doc.documentType)}, ${doc.pageCount} halaman, '
            '${formatBytes(doc.sizeBytes)}', '${DocumentType.labelOf(doc.documentType)}, ${plural(doc.pageCount, 'page')}, ${formatBytes(doc.sizeBytes)}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: muted),
      ]),
      Text(doc.recipient, maxLines: 2, overflow: TextOverflow.ellipsis),
      if (until == null)
        Text(tr('Tanpa batas', 'No expiry'), style: muted)
      else
        Text(
          expired
              ? tr('Habis ${formatDateUi(until)}', 'Expired ${formatDateUi(until)}')
              : tr('Sampai ${formatDateUi(until)}', 'Until ${formatDateUi(until)}'),
          style: TextStyle(
              color: expired ? scheme.error : null,
              fontWeight: expired ? FontWeight.w600 : null),
        ),
      Row(children: [
        IconButton(
            tooltip: tr('Simpan salinan', 'Save a copy'),
            onPressed: () => run('save'),
            icon: const Icon(Icons.download)),
        IconButton(
            tooltip: tr('Bagikan', 'Share'),
            onPressed: () => run('share'),
            icon: const Icon(Icons.ios_share)),
        IconButton(
            tooltip: tr('Hapus', 'Delete'),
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
        tr('${DocumentType.labelOf(doc.documentType)}, ${doc.pageCount} halaman', '${DocumentType.labelOf(doc.documentType)}, ${plural(doc.pageCount, 'page')}'),
        tr('Untuk ${doc.recipient}', 'For ${doc.recipient}'),
        if (until != null)
          expired
              ? tr('Kedaluwarsa sejak ${formatDateUi(until)}', 'Expired ${formatDateUi(until)}')
              : tr('Berlaku hingga ${formatDateUi(until)}', 'Valid until ${formatDateUi(until)}'),
      ].join('\n')),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        tooltip: tr('Tindakan', 'Actions'),
        itemBuilder: (_) => [
          PopupMenuItem(value: 'share', child: Text(tr('Bagikan', 'Share'))),
          PopupMenuItem(value: 'save', child: Text(tr('Simpan salinan', 'Save a copy'))),
          PopupMenuItem(value: 'delete', child: Text(tr('Hapus', 'Delete'))),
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
          message = tr('Salinan tersimpan.', 'Copy saved.');
        }
      default:
        if (await _confirmDelete(context)) {
          await vault.delete(doc.id);
          message = tr('Dokumen dihapus.', 'Document deleted.');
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
        title: Text(tr('Hapus dokumen ini?', 'Delete this document?')),
        content: Text(
            tr('Dokumen dihapus dari brankas dan tidak bisa dikembalikan.', 'It is removed from the vault and cannot be recovered.')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Batal', 'Cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('Hapus', 'Delete'))),
        ],
      ),
    ) ??
    false;
