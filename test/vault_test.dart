import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:docnalar/core/crypto/key_store.dart';
import 'package:docnalar/core/crypto/vault_cipher.dart';
import 'package:docnalar/core/database/app_database.dart';
import 'package:docnalar/features/vault/data/encrypted_vault_repository.dart';
import 'package:docnalar/features/vault/domain/vault_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryKeyStore implements KeyStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String name) async => values[name];
  @override
  Future<void> write(String name, String value) async => values[name] = value;
}

void main() {
  final cipher = VaultCipher(List.filled(32, 7));
  final clear = Uint8List.fromList(utf8.encode('NIK 3171000000000000'));

  group('cipher', () {
    test('round trip, with a fresh nonce each time', () async {
      final a = await cipher.encrypt(clear, context: 'x');
      final b = await cipher.encrypt(clear, context: 'x');
      expect(a, isNot(b));
      expect(await cipher.decrypt(a, context: 'x'), clear);
    });

    test('rejects tampering, another record, another key, short input',
        () async {
      final sealed = await cipher.encrypt(clear, context: 'x');
      final bad = Uint8List.fromList(sealed)..[20] ^= 1;
      final fails = throwsA(isA<VaultCorruptedException>());
      await expectLater(cipher.decrypt(bad, context: 'x'), fails);
      await expectLater(cipher.decrypt(sealed, context: 'y'), fails);
      await expectLater(
          VaultCipher(List.filled(32, 8)).decrypt(sealed, context: 'x'), fails);
      await expectLater(cipher.decrypt(Uint8List(3), context: 'x'), fails);
    });
  });

  group('repository', () {
    late Directory dir;
    late AppDatabase db;
    late MemoryKeyStore keys;
    late EncryptedVaultRepository repo;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('docnalar_test');
      db = AppDatabase(NativeDatabase.memory());
      keys = MemoryKeyStore();
      repo = EncryptedVaultRepository(db, VaultKeyManager(keys), dir);
    });
    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    Future<VaultDocument> save() => repo.save(
          pdf: clear,
          title: 'KTP Budi.pdf',
          documentType: 'KTP',
          purpose: 'LAMARAN PEKERJAAN',
          recipient: 'PT Contoh',
          pageCount: 1,
          validUntil: DateTime(2026, 12, 31),
        );

    test('saves, lists, reads and deletes', () async {
      final doc = await save();
      final listed = (await repo.list()).single;
      expect(listed.title, 'KTP Budi.pdf');
      expect(listed.validUntil, DateTime(2026, 12, 31));
      expect(listed.isExpired(DateTime(2026, 12, 31, 23)), isFalse);
      expect(listed.isExpired(DateTime(2027)), isTrue);
      expect(await repo.read(doc.id), clear);
      await repo.delete(doc.id);
      expect(await repo.list(), isEmpty);
      expect(dir.listSync(), isEmpty);
    });

    test('neither file nor database holds readable personal data', () async {
      await save();
      final file = dir.listSync().whereType<File>().single;
      final row = await db.select(db.vaultRecords).getSingle();
      for (final bytes in [file.readAsBytesSync(), row.details]) {
        final raw = latin1.decode(bytes);
        expect(raw, isNot(contains('3171')));
        expect(raw, isNot(contains('Budi')));
        expect(raw, isNot(contains('Contoh')));
      }
    });

    test('a lost key is reported, never replaced', () async {
      await save();
      keys.values.clear();
      final reopened = EncryptedVaultRepository(db, VaultKeyManager(keys), dir);
      await expectLater(
          reopened.list(), throwsA(isA<VaultKeyMissingException>()));
      expect(keys.values, isEmpty);
    });
  });
}
