import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../core/l10n.dart';

abstract interface class KeyStore {
  Future<String?> read(String name);
  Future<void> write(String name, String value);
}

/// Android Keystore, Windows DPAPI, or Apple Keychain, depending on platform.
class SecureKeyStore implements KeyStore {
  const SecureKeyStore([this._storage = const FlutterSecureStorage()]);
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String name) => _storage.read(key: name);

  @override
  Future<void> write(String name, String value) =>
      _storage.write(key: name, value: value);
}

class VaultKeyMissingException implements Exception {
  const VaultKeyMissingException();
  @override
  String toString() =>
      tr('Kunci brankas tidak ditemukan di perangkat ini, sehingga dokumen '
      'tersimpan tidak bisa dibuka.', 'The vault key is missing on this device, so saved documents cannot be opened.');
}

class VaultKeyManager {
  const VaultKeyManager(this._store);
  static const _name = 'docnalar.vault.key.v1';
  final KeyStore _store;

  /// Creates a key only for an empty vault. A new key for existing files would
  /// hide the loss of the old one.
  Future<List<int>> load({required bool vaultIsEmpty}) async {
    final saved = await _store.read(_name);
    if (saved != null) return base64Decode(saved);
    if (!vaultIsEmpty) throw const VaultKeyMissingException();
    final random = Random.secure();
    final key = List<int>.generate(32, (_) => random.nextInt(256));
    await _store.write(_name, base64Encode(key));
    return key;
  }
}
