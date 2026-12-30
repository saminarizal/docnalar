import 'dart:io';

import 'package:docnalar/app/version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the app shows the version it is released as', () {
    final version = RegExp(r'^version: ([\d.]+)\+', multiLine: true)
        .firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(appVersion, version);
    // The number is written in one place only.
    for (final f in Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('version.dart'))) {
      expect(f.readAsStringSync(), isNot(contains(RegExp(r"DocNalar \d+\.\d"))),
          reason: f.path);
    }
  });
}
