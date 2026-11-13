import 'package:drift/drift.dart';

import '../../models/baby_cry_event_payload.dart';
import '../../models/baby_cry_reason.dart';
import '../database/app_database.dart';
import '../local/entities/cry_event_local_entity.dart';
import 'device_repository.dart';

class EventRepository {
  EventRepository(this._db, this._devices);

  final AppDatabase _db;
  final DeviceRepository _devices;

  Stream<List<CryEventLocalEntity>> watchAll() =>
      (_db.select(_db.cryEvents)..orderBy([
            (row) => OrderingTerm.desc(row.occurredAt),
            (row) => OrderingTerm.desc(row.id),
          ]))
          .watch();

  Future<CryEventLocalEntity?> addCry(BabyCryEventPayload payload) async {
    if (!payload.isCry) return null;
    return _db.transaction(() async {
      final settings = await (_db.select(
        _db.appSettings,
      )..where((row) => row.id.equals(1))).getSingle();
      final device = await _devices.findByIdentifier(payload.deviceIdentifier);
      return _db
          .into(_db.cryEvents)
          .insertReturningOrNull(
            CryEventsCompanion.insert(
              sourceEventId: payload.sourceEventId,
              deviceId: Value(device?.id),
              deviceIdentifier: payload.deviceIdentifier,
              deviceNameSnapshot:
                  device?.displayName ??
                  payload.deviceName ??
                  payload.deviceIdentifier,
              childId: Value(settings.selectedChildId),
              reason: (payload.reason ?? BabyCryReason.other).code,
              confidence: payload.confidence.clamp(0, 1),
              occurredAt: payload.occurredAt,
            ),
            mode: InsertMode.insertOrIgnore,
          );
    });
  }

  Future<void> assign(int eventId, int? childId) =>
      (_db.update(_db.cryEvents)..where((row) => row.id.equals(eventId))).write(
        CryEventsCompanion(childId: Value(childId), isRead: const Value(true)),
      );

  Future<void> markRead(int eventId) =>
      (_db.update(_db.cryEvents)..where((row) => row.id.equals(eventId))).write(
        const CryEventsCompanion(isRead: Value(true)),
      );
}
