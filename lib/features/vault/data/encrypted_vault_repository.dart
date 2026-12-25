import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm;
import 'package:path/path.dart' as p;

import '../../../core/crypto/key_store.dart';
import '../../../core/crypto/vault_cipher.dart';
import '../../../core/database/app_database.dart';
import '../domain/vault_repository.dart';

class EncryptedVaultRepository implements VaultRepository {
  EncryptedVaultRepository(this._db, this._keys, this._folder);

  final AppDatabase _db;
  final VaultKeyManager _keys;
  final Directory _folder;
  Future<VaultCipher>? _cipher;

  Future<VaultCipher> _open() {
    return _cipher ??= () async {
      final rows = await _db.select(_db.vaultRecords).get();
      return VaultCipher(await _keys.load(vaultIsEmpty: rows.isEmpty));
    }()
        .onError((Object e, StackTrace s) {
      _cipher = null; // allow a retry
      Error.throwWithStackTrace(e, s);
    });
  }

  File _file(String id) => File(p.join(_folder.path, '$id.dnv'));

  static String _newId() {
    final r = Random.secure();
    return List.generate(
        16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  Future<List<VaultDocument>> list() async {
    final rows = await (_db.select(_db.vaultRecords)
          ..orderBy([(t) => OrderingTerm.desc(t.savedAt)]))
        .get();
    if (rows.isEmpty) return const [];
    final cipher = await _open();
    return [
      for (final row in rows)
        _fromJson(
          row,
          jsonDecode(utf8.decode(await cipher.decrypt(row.details,
              context: 'details:${row.id}'))) as Map<String, Object?>,
        ),
    ];
  }

  @override
  Future<VaultDocument> save({
    required Uint8List pdf,
    required String title,
    required String documentType,
    required String purpose,
    required String recipient,
    required int pageCount,
    DateTime? validUntil,
  }) async {
    final cipher = await _open();
    final id = _newId();
    final savedAt = DateTime.now();
    final details = await cipher.encrypt(
      utf8.encode(jsonEncode({
        'title': title,
        'documentType': documentType,
        'purpose': purpose,
        'recipient': recipient,
        'pageCount': pageCount,
        'validUntil': validUntil?.toIso8601String(),
      })),
      context: 'details:$id',
    );
    final sealed = await cipher.encrypt(pdf, context: 'file:$id');

    await _folder.create(recursive: true);
    final target = _file(id);
    // Write aside and rename, so a crash never leaves half a document.
    final partial = File('${target.path}.part');
    await partial.writeAsBytes(sealed, flush: true);
    await partial.rename(target.path);
    try {
      await _db.into(_db.vaultRecords).insert(VaultRecordsCompanion.insert(
            id: id,
            savedAt: savedAt,
            sizeBytes: pdf.length,
            details: details,
          ));
    } on Object {
      await target.delete();
      rethrow;
    }
    return VaultDocument(
      id: id,
      title: title,
      documentType: documentType,
      purpose: purpose,
      recipient: recipient,
      pageCount: pageCount,
      savedAt: savedAt,
      sizeBytes: pdf.length,
      validUntil: validUntil,
    );
  }

  @override
  Future<Uint8List> read(String id) async {
    final file = _file(id);
    if (!await file.exists()) throw const VaultCorruptedException();
    return (await _open())
        .decrypt(await file.readAsBytes(), context: 'file:$id');
  }

  @override
  Future<void> delete(String id) async {
    final file = _file(id);
    if (await file.exists()) await file.delete();
    await (_db.delete(_db.vaultRecords)..where((t) => t.id.equals(id))).go();
  }

  VaultDocument _fromJson(VaultRecord row, Map<String, Object?> d) {
    final until = d['validUntil'] as String?;
    return VaultDocument(
      id: row.id,
      title: d['title']! as String,
      documentType: d['documentType']! as String,
      purpose: d['purpose']! as String,
      recipient: d['recipient']! as String,
      pageCount: d['pageCount']! as int,
      savedAt: row.savedAt,
      sizeBytes: row.sizeBytes,
      validUntil: until == null ? null : DateTime.parse(until),
    );
  }
}
