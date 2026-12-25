import 'dart:typed_data';

class VaultDocument {
  const VaultDocument({
    required this.id,
    required this.title,
    required this.documentType,
    required this.purpose,
    required this.recipient,
    required this.pageCount,
    required this.savedAt,
    required this.sizeBytes,
    this.validUntil,
  });

  final String id;
  final String title;
  final String documentType;
  final String purpose;
  final String recipient;
  final int pageCount;
  final DateTime savedAt;
  final int sizeBytes;
  final DateTime? validUntil;

  bool isExpired(DateTime now) =>
      validUntil != null &&
      DateTime(now.year, now.month, now.day).isAfter(validUntil!);
}

/// Holds watermarked results only. Originals are never stored.
abstract interface class VaultRepository {
  Future<List<VaultDocument>> list();

  Future<VaultDocument> save({
    required Uint8List pdf,
    required String title,
    required String documentType,
    required String purpose,
    required String recipient,
    required int pageCount,
    DateTime? validUntil,
  });

  Future<Uint8List> read(String id);
  Future<void> delete(String id);
}
