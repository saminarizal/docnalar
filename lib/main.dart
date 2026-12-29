import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'core/crypto/key_store.dart';
import 'core/database/app_database.dart';
import 'core/files/file_gateway.dart';
import 'core/l10n.dart';
import 'features/vault/data/encrypted_vault_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();

  final support = await getApplicationSupportDirectory();
  await support.create(recursive: true);
  final files = FileGateway(await getTemporaryDirectory());
  await files.clearShared();
  final database = AppDatabase.file(File(p.join(support.path, 'docnalar.db')));

  appLanguage = AppLanguage.values.asNameMap()[
          await database.preference(LanguageController.preference)] ??
      appLanguage;

  runApp(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(database),
      fileGatewayProvider.overrideWithValue(files),
      vaultRepositoryProvider.overrideWithValue(EncryptedVaultRepository(
        database,
        const VaultKeyManager(SecureKeyStore()),
        Directory(p.join(support.path, 'vault')),
      )),
    ],
    child: const DocNalarApp(),
  ));
}
