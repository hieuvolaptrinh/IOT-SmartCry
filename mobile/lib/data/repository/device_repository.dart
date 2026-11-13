import 'package:drift/drift.dart';

import '../../models/esp_device.dart';
import '../database/app_database.dart';

class DeviceRepository {
  DeviceRepository(this._db);

  final AppDatabase _db;

  Stream<List<Device>> watchAll() => (_db.select(
    _db.devices,
  )..orderBy([(row) => OrderingTerm.desc(row.updatedAt)])).watch();

  Future<Device?> findByIdentifier(String identifier) => (_db.select(
    _db.devices,
  )..where((row) => row.bleIdentifier.equals(identifier))).getSingleOrNull();

  Future<int> saveDevice({
    required EspDevice device,
  }) async {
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
    return _db.into(_db.devices).insert(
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

  Future<int> saveProvisioned({
    required EspDevice device,
    required String ssid,
    required String ip,
  }) async {
    final existing = await findByIdentifier(device.id);
    final now = DateTime.now();
    if (existing != null) {
      await (_db.update(
        _db.devices,
      )..where((row) => row.id.equals(existing.id))).write(
        DevicesCompanion(
          originalName: Value(device.name),
          ssid: Value(ssid),
          assignedIp: Value(ip),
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
            ssid: Value(ssid),
            assignedIp: Value(ip),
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

extension DeviceDisplayName on Device {
  String get displayName =>
      customName?.trim().isNotEmpty == true ? customName!.trim() : originalName;
}
