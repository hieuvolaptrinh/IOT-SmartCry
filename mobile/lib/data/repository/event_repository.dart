import 'package:drift/drift.dart';

import '../../models/baby_cry_event_payload.dart';
import '../../models/baby_cry_reason.dart';
import '../database/app_database.dart';
import 'device_repository.dart';

class EventRepository {
  EventRepository(this._db, this._devices);

  final AppDatabase _db;
  final DeviceRepository _devices;

  Stream<List<CryEvent>> watchAll() => (_db.select(
    _db.cryEvents,
  )..orderBy([(row) => OrderingTerm.desc(row.occurredAt)])).watch();

  Future<bool> addCry(BabyCryEventPayload payload) async {
    final duplicate =
        await (_db.select(_db.cryEvents)
              ..where((row) => row.sourceEventId.equals(payload.sourceEventId)))
            .getSingleOrNull();
    if (duplicate != null || !payload.isCry) return false;
    final device = await _devices.findByIdentifier(payload.deviceIdentifier);
    try {
      await _db
          .into(_db.cryEvents)
          .insert(
            CryEventsCompanion.insert(
              sourceEventId: payload.sourceEventId,
              deviceId: Value(device?.id),
              deviceIdentifier: payload.deviceIdentifier,
              deviceNameSnapshot: device?.displayName ?? payload.deviceIdentifier,
              reason: (payload.reason ?? BabyCryReason.other).code,
              confidence: payload.confidence.clamp(0, 1),
              occurredAt: payload.occurredAt,
            ),
            mode: InsertMode.insertOrIgnore,
          );
      return true;
    } catch (e) {
      return false;
    }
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
