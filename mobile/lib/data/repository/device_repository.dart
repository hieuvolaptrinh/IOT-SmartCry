import 'package:drift/drift.dart';

import '../../models/esp_device.dart';
import '../database/app_database.dart';
import '../local/entities/device_local_entity.dart';

class DeviceRepository {
  DeviceRepository(this._db);

  final AppDatabase _db;

  Stream<List<DeviceLocalEntity>> watchAll() => (_db.select(
    _db.devices,
  )..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])).watch();

  Future<DeviceLocalEntity?> findByIdentifier(String identifier) => (_db.select(
    _db.devices,
  )..where((row) => row.bleIdentifier.equals(identifier))).getSingleOrNull();

  Future<int> saveDevice({required EspDevice device}) async {
    final existing = await findByIdentifier(device.id);
    final now = DateTime.now();
    if (existing != null) {
      await (_db.update(
        _db.devices,
      )..where((row) => row.id.equals(existing.id))).write(
        DevicesCompanion(
          originalName: Value(device.name),
          isProvisioned: const Value(true),
          lastSeenAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      return existing.id;
    }
    return _db
        .into(_db.devices)
        .insert(
          DevicesCompanion.insert(
            bleIdentifier: device.id,
            originalName: device.name,
            isProvisioned: const Value(true),
            lastSeenAt: Value(now),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> rename(int id, String name) =>
      (_db.update(_db.devices)..where((row) => row.id.equals(id))).write(
        DevicesCompanion(
          customName: Value(name.trim().isEmpty ? null : name.trim()),
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<void> forget(int id) =>
      (_db.delete(_db.devices)..where((row) => row.id.equals(id))).go();
}
