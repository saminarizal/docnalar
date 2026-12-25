import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'app_database.g.dart';

/// Titles and recipients are personal data, so [details] is encrypted.
class VaultRecords extends Table {
  TextColumn get id => text()();
  DateTimeColumn get savedAt => dateTime()();
  IntColumn get sizeBytes => integer()();
  BlobColumn get details => blob()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Preferences extends Table {
  TextColumn get name => text()();
  TextColumn get content => text()();

  @override
  Set<Column<Object>> get primaryKey => {name};
}

@DriftDatabase(tables: [VaultRecords, Preferences])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  AppDatabase.file(File file) : super(NativeDatabase.createInBackground(file));

  @override
  int get schemaVersion => 1;

  Future<String?> preference(String name) async {
    final row = await (select(preferences)..where((t) => t.name.equals(name)))
        .getSingleOrNull();
    return row?.content;
  }

  Future<void> setPreference(String name, String content) =>
      into(preferences).insertOnConflictUpdate(
          PreferencesCompanion.insert(name: name, content: content));
}
