import 'dart:io';

import 'package:docnalar/app/app.dart';
import 'package:docnalar/app/desktop.dart';
import 'package:docnalar/app/providers.dart';
import 'package:docnalar/core/crypto/key_store.dart';
import 'package:docnalar/core/database/app_database.dart';
import 'package:docnalar/core/files/file_gateway.dart';
import 'package:docnalar/core/l10n.dart';
import 'package:docnalar/features/editor/presentation/editor_controller.dart';
import 'package:docnalar/features/editor/presentation/editor_panel.dart';
import 'package:docnalar/features/tools/presentation/tools_controller.dart';
import 'package:docnalar/features/vault/data/encrypted_vault_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'export_test.dart' show redPng;
import 'vault_test.dart' show MemoryKeyStore;

void main() {
  for (final (name, size) in const [
    ('phone portrait', Size(360, 740)),
    ('phone landscape', Size(740, 360)),
    ('tablet', Size(834, 1112)),
    ('desktop', Size(1440, 900)),
  ]) {
    testWidgets('start and editor fit on $name', (tester) async {
      // Desktops start in English, phones and tablets in Indonesian.
      appLanguage = name == 'desktop' ? AppLanguage.en : AppLanguage.id;
      addTearDown(() => appLanguage = AppLanguage.id);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      final files = FileGateway(Directory.systemTemp);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          fileGatewayProvider.overrideWithValue(files),
          vaultRepositoryProvider.overrideWithValue(EncryptedVaultRepository(
              db, VaultKeyManager(MemoryKeyStore()), Directory.systemTemp)),
          dropSupportedProvider.overrideWithValue(false),
        ],
        child: const DocNalarApp(),
      ));
      await tester.pump();
      expect(find.text(tr('Pilih berkas', 'Choose file')), findsOneWidget);

      final container =
          ProviderScope.containerOf(tester.element(find.byType(AppShell)));
      await tester.runAsync(() => container
          .read(editorProvider.notifier)
          .open(PickedDocument('ktp.png', redPng())));
      await tester.pump();
      expect(find.byType(EditorPanel), findsOneWidget);
      expect(find.text(tr('Simpan', 'Save')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(tr('Alat', 'Tools')).first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(tr('Gabungkan PDF', 'Merge PDF')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(tr('Kompres', 'Compress')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(() => container
          .read(toolsProvider.notifier)
          .add([PickedDocument('foto.png', redPng())]));
      await tester.pump();
      expect(find.text(tr('Ukuran maksimal', 'Maximum size')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
