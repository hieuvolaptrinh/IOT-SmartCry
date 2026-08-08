import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/config/app_config.dart';

class AppDatabase extends GeneratedDatabase {
  AppDatabase() : super(_openConnection());

  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 9;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (_) => customStatement(_createUsersTableSql),
      onUpgrade: (_, from, to) async {
        if (from < 9) {
          await customStatement(_createUsersTableSql);
          await customStatement(
            'DROP TABLE IF EXISTS van_han_ai_interpretations',
          );
          await customStatement('DROP TABLE IF EXISTS van_han_timeline_cache');
        }
      },
    );
  }
}

const _createUsersTableSql = '''
CREATE TABLE IF NOT EXISTS users (
  id TEXT NOT NULL PRIMARY KEY,
  user_name TEXT NULL,
  email TEXT NULL,
  full_name TEXT NOT NULL,
  avatar_url TEXT NULL,
  role TEXT NULL,
  updated_at TEXT NOT NULL
)
''';

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File(p.join(directory.path, AppConfig.databaseName));
    return NativeDatabase.createInBackground(file);
  });
}
