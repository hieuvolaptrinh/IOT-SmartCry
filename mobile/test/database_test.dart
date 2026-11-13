import 'package:drift/native.dart';
import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/data/local/entities/cry_event_local_entity.dart';
import 'package:esp32_setup/data/repository/child_repository.dart';
import 'package:esp32_setup/data/repository/device_repository.dart';
import 'package:esp32_setup/data/repository/event_repository.dart';
import 'package:esp32_setup/data/repository/settings_repository.dart';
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

  test('nâng schema v1 giữ cài đặt đã lưu', () async {
    await database.close();
    final executor = NativeDatabase.memory(
      setup: (sqlite) {
        sqlite.execute(
          'CREATE TABLE children (id INTEGER PRIMARY KEY);'
          'CREATE TABLE app_settings (id INTEGER PRIMARY KEY, '
          'notifications_enabled INTEGER NOT NULL DEFAULT 0);'
          'INSERT INTO app_settings VALUES (1, 1);'
          'INSERT INTO children VALUES (2);'
          'PRAGMA user_version = 1;',
        );
      },
    );
    database = AppDatabase.forTesting(executor);
    final settings = SettingsRepository(database);

    expect(await settings.getNotificationsEnabled(), isTrue);
    expect(await settings.watchSelectedChildId().first, isNull);
    await settings.selectChild(2);
    expect(await settings.watchSelectedChildId().first, 2);
    await (database.delete(
      database.children,
    )..where((row) => row.id.equals(2))).go();
    expect(await settings.watchSelectedChildId().first, isNull);
  });

  test('lưu, chống trùng và gán lại sự kiện', () async {
    final childId = await children.save(name: 'Bé An');
    await devices.saveDevice(
      device: const EspDevice(
        id: 'BC:TEST:01',
        name: 'BabyCry Test',
        rssi: -40,
      ),
    );
    final payload = BabyCryEventPayload(
      sourceEventId: 'event-1',
      deviceIdentifier: 'BC:TEST:01',
      isCry: true,
      reason: BabyCryReason.hungry,
      confidence: 0.91,
      occurredAt: DateTime(2026, 8, 9, 10),
    );

    final results = await Future.wait([
      events.addCry(payload),
      events.addCry(payload),
    ]);
    expect(results.nonNulls, hasLength(1));
    final event = (await events.watchAll().first).single;
    await events.assign(event.id, childId);
    expect((await events.watchAll().first).single.childId, childId);

    await events.assign(event.id, null);
    expect((await events.watchAll().first).single.childId, isNull);
  });

  test('chỉ gán sự kiện mới cho bé được chọn trong Drift', () async {
    final settings = SettingsRepository(database);
    final an = await children.save(name: 'Bé An');
    final binh = await children.save(name: 'Bé Bình');
    Future<CryEventLocalEntity?> receive(String id) => events.addCry(
      BabyCryEventPayload(
        sourceEventId: id,
        deviceIdentifier: 'BC:TEST:01',
        isCry: true,
        reason: BabyCryReason.hungry,
        occurredAt: DateTime.now(),
      ),
    );

    expect((await receive('unassigned'))?.childId, isNull);
    await settings.selectChild(an);
    expect((await receive('an'))?.childId, an);
    await settings.selectChild(binh);
    expect((await receive('binh'))?.childId, binh);
    expect(
      (await events.watchAll().first)
          .singleWhere((event) => event.sourceEventId == 'an')
          .childId,
      an,
    );

    await children.delete(binh);
    expect(await settings.watchSelectedChildId().first, isNull);
    expect((await receive('after-delete'))?.childId, isNull);
  });

  test('xóa trẻ và thiết bị vẫn giữ lịch sử dưới dạng chưa gán', () async {
    final childId = await children.save(name: 'Bé Bình');
    final deviceId = await devices.saveDevice(
      device: const EspDevice(
        id: 'BC:TEST:02',
        name: 'BabyCry Room',
        rssi: -40,
      ),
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
