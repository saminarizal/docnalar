import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:docnalar/app/app.dart';
import 'package:docnalar/app/desktop.dart';
import 'package:docnalar/app/providers.dart';
import 'package:docnalar/core/crypto/key_store.dart';
import 'package:docnalar/core/database/app_database.dart';
import 'package:docnalar/core/files/file_gateway.dart';
import 'package:docnalar/core/l10n.dart';
import 'package:docnalar/features/document/domain/redaction.dart';
import 'package:docnalar/features/editor/presentation/editor_controller.dart';
import 'package:docnalar/features/tools/domain/tool.dart';
import 'package:docnalar/features/tools/presentation/tools_controller.dart';
import 'package:docnalar/features/vault/data/encrypted_vault_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' show pdfrxInitialize;

import 'tools_test.dart' show photo;
import 'vault_test.dart' show MemoryKeyStore;

/// Draws the real screens with the real fonts into the folder named by
/// DOCNALAR_SHOTS. Skipped in normal test runs.
final _folder = Platform.environment['DOCNALAR_SHOTS'];

Future<void> _loadFonts() async {
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<Object?>;
  for (final entry in manifest.cast<Map<String, Object?>>()) {
    final loader = FontLoader(entry['family']! as String);
    for (final font in (entry['fonts']! as List<Object?>).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
}

Future<Uint8List> _letter() async {
  final doc = pw.Document();
  for (var i = 1; i <= 3; i++) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Surat Keterangan Kerja (contoh)',
                style: const pw.TextStyle(fontSize: 22)),
            pw.SizedBox(height: 18),
            pw.Text('Nomor: 000/CONTOH/$i'),
            pw.SizedBox(height: 18),
            pw.Text('Surat ini dibuat sebagai dokumen contoh dan tidak memuat '
                    'data orang sungguhan. ' *
                9),
            pw.SizedBox(height: 18),
            pw.Text('Nama: Nama Contoh'),
            pw.Text('Nomor pegawai: 0000 1111 2222'),
          ]),
    ));
  }
  return doc.save();
}

/// A phone scan: twelve heavy photo pages.
Future<Uint8List> _scan() async {
  final doc = pw.Document();
  for (var i = 0; i < 12; i++) {
    final jpeg = img.encodeJpg(photo(1700, 2400, seed: i), quality: 98);
    doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(jpeg))));
  }
  return doc.save();
}

void main() {
  for (final (name, size, dark) in const [
    ('desktop', Size(1360, 860), false),
    ('desktop-gelap', Size(1360, 860), true),
    ('desktop-kecil', Size(1024, 680), false),
    ('tablet', Size(834, 1112), false),
    ('ponsel', Size(390, 844), false),
  ]) {
    testWidgets('screens: $name', skip: _folder == null, (tester) async {
      debugDisableShadows = false;
      appLanguage =
          name.startsWith('desktop') ? AppLanguage.en : AppLanguage.id;
      await tester.runAsync(_loadFonts);
      await tester.runAsync(pdfrxInitialize);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      final dir = Directory.systemTemp.createTempSync('shots');
      final vault = EncryptedVaultRepository(
          db, VaultKeyManager(MemoryKeyStore()), dir);
      await tester.runAsync(() => db.setPreference('theme', dark ? 'dark' : 'light'));
      final root = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: root,
        child: ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            fileGatewayProvider.overrideWithValue(FileGateway(dir)),
            vaultRepositoryProvider.overrideWithValue(vault),
            dropSupportedProvider.overrideWithValue(false),
          ],
          child: const DocNalarApp(),
        ),
      ));
      Future<void> settle() async {
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 120)));
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      Future<void> shot(String screen) async {
        await settle();
        expect(tester.takeException(), isNull);
        final box =
            root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await box.toImage();
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$_folder/$name-$screen.png')
              .writeAsBytesSync(png!.buffer.asUint8List());
          image.dispose();
        });
      }

      final container =
          ProviderScope.containerOf(tester.element(find.byType(AppShell)));
      final tabs = container.read(shellTabProvider.notifier);
      await shot('1-awal');
      tabs.open(2);
      await shot('2-brankas-kosong');

      final editor = container.read(editorProvider.notifier);
      await tester.runAsync(() async {
        await editor.open(PickedDocument(tr('Surat kerja contoh.pdf', 'Sample letter.pdf'), await _letter()));
        editor.setContent(container.read(editorProvider).content.copyWith(
            recipient: 'PT Contoh Indonesia',
            validUntil: DateTime(2027, 1, 31)));
        editor.addRedaction(const Redaction(.1, .39, .55, .415));
        await editor.saveToVault();
        await editor.saveToVault();
      });
      tabs.open(0);
      await shot('3-editor');
      tabs.open(1);
      await shot('4-alat');
      tabs.open(2);
      await shot('5-brankas');
      tabs.open(3);
      await shot('6-pengaturan');
      tabs.open(1);
      await settle();
      await tester.tap(find.text(tr('Kompres', 'Compress')));
      await tester.runAsync(() async => container
          .read(toolsProvider.notifier)
          .add([PickedDocument(tr('Pindaian contoh.pdf', 'Sample scan.pdf'), await _scan())]));
      await shot('7-kompres');
      await tester.runAsync(() async {
        final c = container.read(toolsProvider.notifier);
        final file = PickedDocument(tr('Surat kerja contoh.pdf', 'Sample letter.pdf'), await _letter());
        c.start(Tool.merge);
        await c.add([file, PickedDocument(tr('Lampiran contoh.pdf', 'Sample attachment.pdf'), file.bytes)]);
        await c.run();
      });
      await shot('8-gabung');

      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(db.close);
      await tester.pump(const Duration(seconds: 1));
      debugDisableShadows = true;
    });
  }
}
