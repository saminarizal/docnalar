import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database/app_database.dart';
import '../core/files/file_gateway.dart';
import '../core/l10n.dart';
import '../features/document/data/document_exporter.dart';
import '../features/document/data/document_opener.dart';
import '../features/vault/domain/vault_repository.dart';

/// These three depend on platform folders and are supplied in main().
final databaseProvider = Provider<AppDatabase>(
    (ref) => throw UnimplementedError('databaseProvider'));
final fileGatewayProvider = Provider<FileGateway>(
    (ref) => throw UnimplementedError('fileGatewayProvider'));
final vaultRepositoryProvider = Provider<VaultRepository>(
    (ref) => throw UnimplementedError('vaultRepositoryProvider'));

final documentOpenerProvider = Provider((ref) => const DocumentOpener());
final documentExporterProvider = Provider((ref) => const DocumentExporter());

final themeModeProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

class ThemeModeController extends Notifier<ThemeMode> {
  static const _name = 'theme';

  @override
  ThemeMode build() {
    _restore();
    return ThemeMode.system;
  }

  Future<void> _restore() async {
    final saved = await ref.read(databaseProvider).preference(_name);
    if (!ref.mounted || saved == null) return;
    state = ThemeMode.values.asNameMap()[saved] ?? ThemeMode.system;
  }

  Future<void> choose(ThemeMode mode) async {
    state = mode;
    await ref.read(databaseProvider).setPreference(_name, mode.name);
  }
}

final languageProvider =
    NotifierProvider<LanguageController, AppLanguage>(LanguageController.new);

class LanguageController extends Notifier<AppLanguage> {
  static const preference = 'language';

  @override
  AppLanguage build() => appLanguage;

  Future<void> choose(AppLanguage language) async {
    appLanguage = language;
    state = language;
    await ref.read(databaseProvider).setPreference(preference, language.name);
  }
}

final vaultProvider =
    AsyncNotifierProvider<VaultController, List<VaultDocument>>(
        VaultController.new);

class VaultController extends AsyncNotifier<List<VaultDocument>> {
  @override
  Future<List<VaultDocument>> build() =>
      ref.watch(vaultRepositoryProvider).list();

  Future<void> delete(String id) async {
    await ref.read(vaultRepositoryProvider).delete(id);
    ref.invalidateSelf();
  }
}
