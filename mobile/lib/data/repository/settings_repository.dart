import 'package:drift/drift.dart';

import '../database/app_database.dart';

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  Stream<bool> watchNotificationsEnabled() =>
      (_db.select(_db.appSettings)..where((row) => row.id.equals(1)))
          .watchSingle()
          .map((row) => row.notificationsEnabled);

  Future<bool> getNotificationsEnabled() async => (await (_db.select(
    _db.appSettings,
  )..where((row) => row.id.equals(1))).getSingle()).notificationsEnabled;

  Future<void> setNotificationsEnabled(bool enabled) =>
      (_db.update(_db.appSettings)..where((row) => row.id.equals(1))).write(
        AppSettingsCompanion(notificationsEnabled: Value(enabled)),
      );
}
