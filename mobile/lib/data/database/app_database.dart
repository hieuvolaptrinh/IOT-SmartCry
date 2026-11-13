import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../local/entities/app_settings_local_entity.dart';
import '../local/entities/child_local_entity.dart';
import '../local/entities/cry_event_local_entity.dart';
import '../local/entities/device_local_entity.dart';

part 'app_database.g.dart';

@UseRowClass(ChildLocalEntity)
class Children extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 80)();
  DateTimeColumn get dateOfBirth => dateTime().nullable()();
  TextColumn get gender => text().nullable()();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@UseRowClass(DeviceLocalEntity)
class Devices extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get bleIdentifier => text().unique()();
  TextColumn get originalName => text()();
  TextColumn get customName => text().nullable()();
  TextColumn get ssid => text().nullable()();
  TextColumn get assignedIp => text().nullable()();
  BoolColumn get isProvisioned =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get lastSeenAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

@UseRowClass(CryEventLocalEntity)
class CryEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get sourceEventId => text().unique()();
  IntColumn get deviceId => integer().nullable().references(
    Devices,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get deviceIdentifier => text()();
  TextColumn get deviceNameSnapshot => text()();
  IntColumn get childId => integer().nullable().references(
    Children,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get reason => text()();
  RealColumn get confidence => real()();
  DateTimeColumn get occurredAt => dateTime()();
  BoolColumn get isRead => boolean().withDefault(const Constant(false))();
}

@UseRowClass(AppSettingsLocalEntity)
class AppSettings extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  BoolColumn get notificationsEnabled =>
      boolean().withDefault(const Constant(false))();
  IntColumn get selectedChildId => integer().nullable().references(
    Children,
    #id,
    onDelete: KeyAction.setNull,
  )();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [Children, Devices, CryEvents, AppSettings])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.forTesting(super.executor);

  static AppDatabase memory() =>
      AppDatabase.forTesting(NativeDatabase.memory());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await into(appSettings).insert(
        const AppSettingsCompanion(id: Value(1)),
        mode: InsertMode.insertOrIgnore,
      );
    },
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.addColumn(appSettings, appSettings.selectedChildId);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      await into(appSettings).insert(
        const AppSettingsCompanion(id: Value(1)),
        mode: InsertMode.insertOrIgnore,
      );
    },
  );
}

LazyDatabase _openConnection() => LazyDatabase(() async {
  final directory = await getApplicationDocumentsDirectory();
  return NativeDatabase.createInBackground(
    File(p.join(directory.path, 'babycry.sqlite')),
  );
});
