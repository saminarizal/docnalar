import 'package:docnalar/core/files/file_gateway.dart';
import 'package:docnalar/core/l10n.dart';
import 'package:docnalar/features/watermark/domain/watermark_content.dart';
import 'package:docnalar/features/watermark/domain/watermark_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final created = DateTime(2026, 12, 25);

  test('matches the example in the product brief', () {
    final content = WatermarkContent(
      createdOn: created,
      recipient: ' pt contoh   indonesia ',
      validUntil: DateTime(2026, 12, 31),
    );
    expect(content.lines, [
      'KHUSUS UNTUK LAMARAN PEKERJAAN',
      'PT CONTOH INDONESIA',
      'DIBUAT: 25 DESEMBER 2026',
      'BERLAKU HINGGA: 31 DESEMBER 2026',
      'DILARANG DIGUNAKAN UNTUK TUJUAN LAIN',
    ]);
    expect(content.problems, isEmpty);
  });

  test('reports missing and contradictory input', () {
    final content = WatermarkContent(
      createdOn: created,
      purpose: Purpose.custom,
      customPurpose: '  ',
      validUntil: DateTime(2026, 12, 24),
    );
    expect(content.problems, ContentProblem.values);
  });

  test('same-day validity is allowed', () {
    final content = WatermarkContent(
        createdOn: created, recipient: 'A', validUntil: created);
    expect(content.problems, isEmpty);
  });

  test('opacity stays within the readable range', () {
    expect(const WatermarkStyle().copyWith(opacity: 1).opacity,
        WatermarkStyle.maxOpacity);
  });

  test('export names are safe on every file system', () {
    appLanguage = AppLanguage.id;
    addTearDown(() => appLanguage = defaultLanguage());
    expect(exportFileName('KTP: saya/2026?.jpg', 'LAMARAN PEKERJAAN'),
        isNot(matches(RegExp(r'[\\/:*?"<>|]'))));
    expect(exportFileName('???.pdf', 'SEWA'), 'Dokumen - SEWA.pdf');
  });
}
