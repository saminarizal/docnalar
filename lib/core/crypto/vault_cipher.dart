import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import '../../core/l10n.dart';

class VaultCorruptedException implements Exception {
  const VaultCorruptedException();
  @override
  String toString() => tr('Data brankas rusak atau kuncinya tidak cocok.', 'The vault data is damaged or its key does not match.');
}

/// AES-256-GCM. Layout: "DNV1" | nonce (12) | ciphertext | tag (16).
///
/// [context] is authenticated but not stored, so a record cannot be swapped
/// with another one without detection.
class VaultCipher {
  VaultCipher(List<int> key) : _key = Uint8List.fromList(key) {
    if (_key.length != 32) throw ArgumentError('Key must be 32 bytes');
  }

  static const _magic = [0x44, 0x4E, 0x56, 0x31];
  final Uint8List _key;

  Future<Uint8List> encrypt(Uint8List clear, {required String context}) =>
      _encrypt(_key, clear, context);

  Future<Uint8List> decrypt(Uint8List sealed, {required String context}) =>
      _decrypt(_key, sealed, context);

  static Future<Uint8List> _encrypt(
          Uint8List key, Uint8List clear, String context) =>
      Isolate.run(() async {
        final box = await AesGcm.with256bits().encrypt(
          clear,
          secretKey: SecretKey(key),
          aad: utf8.encode(context),
        );
        return (BytesBuilder(copy: false)
              ..add(_magic)
              ..add(box.concatenation()))
            .takeBytes();
      });

  static Future<Uint8List> _decrypt(
          Uint8List key, Uint8List sealed, String context) =>
      Isolate.run(() async {
        if (sealed.length < _magic.length + 28) {
          throw const VaultCorruptedException();
        }
        for (var i = 0; i < _magic.length; i++) {
          if (sealed[i] != _magic[i]) throw const VaultCorruptedException();
        }
        try {
          final box = SecretBox.fromConcatenation(
            Uint8List.sublistView(sealed, _magic.length),
            nonceLength: 12,
            macLength: 16,
          );
          return Uint8List.fromList(await AesGcm.with256bits().decrypt(
            box,
            secretKey: SecretKey(key),
            aad: utf8.encode(context),
          ));
        } on SecretBoxAuthenticationError {
          throw const VaultCorruptedException();
        }
      });
}
