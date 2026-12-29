import 'dart:io';
import 'package:docnalar/features/document/data/document_opener.dart';
import 'package:docnalar/features/tools/data/document_compressor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(pdfrxInitialize);
  for (final f in Directory('.').listSync().whereType<File>().where((f) => f.path.contains('u-'))) {
    test(f.path, () async {
      final bytes = f.readAsBytesSync();
      final source = await DocumentOpener().open(bytes);
      final clock = Stopwatch()..start();
      const c = DocumentCompressor();
      final plan = await c.measure(source, original: bytes, isPdf: true);
      print('HASIL ${f.path} asli ${bytes.length} ukur ${clock.elapsedMilliseconds}ms saran ${plan.recommended?.level}');
      for (final o in plan.options) {
        clock.reset();
        final r = await c.compressAt(source, original: bytes, isPdf: true, level: o.level);
        print('HASIL   ${o.title} perkiraan ${o.bytes} nyata ${r.bytes.length} ${clock.elapsedMilliseconds}ms');
        File('${f.path.replaceAll('.pdf', '')}-L${o.level}.out').writeAsBytesSync(r.bytes);
      }
    }, timeout: const Timeout(Duration(minutes: 10)));
  }
}
