import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/data/repository/child_repository.dart';
import 'package:esp32_setup/data/repository/device_repository.dart';
import 'package:esp32_setup/data/repository/event_repository.dart';
import 'package:esp32_setup/models/baby_cry_event_payload.dart';
import 'package:esp32_setup/models/baby_cry_reason.dart';
import 'package:esp32_setup/models/esp_device.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late ChildRepository children;
  late DeviceRepository devices;
  late EventRepository events;

  setUp(() {
    database = AppDatabase.memory();
    children = ChildRepository(database);
    devices = DeviceRepository(database);
    events = EventRepository(database, devices);
  });

  tearDown(() => database.close());

  test('lưu, chống trùng và gán lại sự kiện', () async {
    final childId = await children.save(name: 'Bé An');
    await devices.saveProvisioned(
      device: const EspDevice(
        id: 'BC:TEST:01',
        name: 'BabyCry Test',
        rssi: -40,
      ),
      ssid: 'Home',
      ip: '192.168.1.10',
    );
    final payload = BabyCryEventPayload(
      sourceEventId: 'event-1',
      deviceIdentifier: 'BC:TEST:01',
      isCry: true,
      reason: BabyCryReason.hungry,
      confidence: 0.91,
      occurredAt: DateTime(2026, 8, 9, 10),
    );

    expect(await events.addCry(payload), isTrue);
    expect(await events.addCry(payload), isFalse);
    final event = (await events.watchAll().first).single;
    await events.assign(event.id, childId);
    expect((await events.watchAll().first).single.childId, childId);

    await events.assign(event.id, null);
    expect((await events.watchAll().first).single.childId, isNull);
  });

  test('xóa trẻ và thiết bị vẫn giữ lịch sử dưới dạng chưa gán', () async {
    final childId = await children.save(name: 'Bé Bình');
    final deviceId = await devices.saveProvisioned(
      device: const EspDevice(
        id: 'BC:TEST:02',
        name: 'BabyCry Room',
        rssi: -40,
      ),
      ssid: 'Home',
      ip: '192.168.1.11',
    );
    await events.addCry(
      BabyCryEventPayload(
        sourceEventId: 'event-2',
        deviceIdentifier: 'BC:TEST:02',
        isCry: true,
        reason: BabyCryReason.tired,
        confidence: 0.8,
        occurredAt: DateTime.now(),
      ),
    );
    var event = (await events.watchAll().first).single;
    await events.assign(event.id, childId);
    await children.delete(childId);
    await devices.forget(deviceId);

    event = (await events.watchAll().first).single;
    expect(event.childId, isNull);
    expect(event.deviceId, isNull);
    expect(event.deviceNameSnapshot, 'BabyCry Room');
  });
}
