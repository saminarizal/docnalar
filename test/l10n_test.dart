import 'package:docnalar/core/l10n.dart';
import 'package:docnalar/features/tools/domain/compression_plan.dart';
import 'package:docnalar/features/tools/domain/tool.dart';
import 'package:docnalar/features/watermark/domain/watermark_content.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => appLanguage = defaultLanguage());

  test('every tool, document type and purpose has an English label', () {
    List<String> labels() => [
          for (final g in ToolGroup.values) g.label,
          for (final t in Tool.values) ...[t.label, t.action, t.description],
          for (final d in DocumentType.values) d.label,
          for (final p in Purpose.values) p.label,
        ];
    appLanguage = AppLanguage.id;
    for (final label in labels()) {
      expect(englishLabels, contains(label));
    }
    appLanguage = AppLanguage.en;
    expect(labels(), everyElement(isNot(matches(RegExp(r'\b(ke|dan|atau|dari|yang)\b')))));
  });

  test('watermarks stay in Indonesian; dates and sizes follow the language', () {
    final content = WatermarkContent(
        createdOn: DateTime(2026, 12, 29), recipient: 'PT Contoh');
    appLanguage = AppLanguage.en;
    expect(content.lines.first, 'KHUSUS UNTUK LAMARAN PEKERJAAN');
    expect(formatDateUi(DateTime(2026, 5, 1)), '1 May 2026');
    expect(formatBytes(1572864), '1.5 MB');
    expect(plural(1, 'page'), '1 page');
    appLanguage = AppLanguage.id;
    expect(formatDateUi(DateTime(2026, 5, 1)), '1 Mei 2026');
    expect(formatBytes(1572864), '1,5 MB');
  });

  test('vault entries from before 0.3.0 still show their type', () {
    appLanguage = AppLanguage.en;
    expect(DocumentType.labelOf('Paspor'), 'Passport');
    expect(DocumentType.labelOf('passport'), 'Passport');
  });
}
