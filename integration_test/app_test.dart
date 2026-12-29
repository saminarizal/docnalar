import 'dart:io';
import 'dart:typed_data';

import 'package:docnalar/app/app.dart';
import 'package:docnalar/app/providers.dart';
import 'package:docnalar/core/crypto/key_store.dart';
import 'package:docnalar/core/database/app_database.dart';
import 'package:docnalar/core/files/file_gateway.dart';
import 'package:docnalar/core/l10n.dart';
import 'package:docnalar/features/document/data/document_opener.dart';
import 'package:docnalar/features/document/domain/redaction.dart';
import 'package:docnalar/features/editor/presentation/editor_controller.dart';
import 'package:docnalar/features/editor/presentation/editor_panel.dart';
import 'package:docnalar/features/vault/data/encrypted_vault_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

/// Runs on a device or simulator with the real database, PDF engine and
/// system key store.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PDF to watermarked copy in the encrypted vault', (tester) async {
    appLanguage = AppLanguage.id;
    await pdfrxFlutterInitialize();
    final support = await getApplicationSupportDirectory();
    final dir = await Directory(support.path)
        .create(recursive: true)
        .then((d) => d.createTemp('integration'));
    final db = AppDatabase.file(File(p.join(dir.path, 'test.db')));
    final vault = EncryptedVaultRepository(db,
        const VaultKeyManager(SecureKeyStore()), Directory(p.join(dir.path, 'v')));

    await tester.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        fileGatewayProvider.overrideWithValue(FileGateway(dir)),
        vaultRepositoryProvider.overrideWithValue(vault),
      ],
      child: const DocNalarApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Pilih berkas'), findsOneWidget);

    final original = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text('CONTOH 0000')))
      ..addPage(pw.Page(build: (_) => pw.Text('HALAMAN DUA')));
    final editor = ProviderScope.containerOf(
            tester.element(find.byType(AppShell)))
        .read(editorProvider.notifier);
    await editor.open(
        PickedDocument('contoh.pdf', Uint8List.fromList(await original.save())));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(EditorPanel), findsOneWidget);
    expect(find.text('1 dari 2'), findsOneWidget);

    editor.addRedaction(const Redaction(.1, .1, .5, .2));
    await editor.saveToVault();
    final saved = (await vault.list()).single;
    expect(saved.pageCount, 2);
    final pdf = await vault.read(saved.id);
    expect(DocumentOpener.isPdf(pdf), isTrue);
    final reopened = await PdfDocument.openData(pdf);
    expect(reopened.pages, hasLength(2));
    await reopened.dispose();
    await vault.delete(saved.id);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
