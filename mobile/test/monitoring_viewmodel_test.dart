import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/data/repository/child_repository.dart';
import 'package:esp32_setup/data/repository/device_repository.dart';
import 'package:esp32_setup/data/repository/event_repository.dart';
import 'package:esp32_setup/data/repository/settings_repository.dart';
import 'package:esp32_setup/models/baby_cry_event_payload.dart';
import 'package:esp32_setup/models/baby_cry_reason.dart';
import 'package:esp32_setup/models/esp_device.dart';
import 'package:esp32_setup/viewmodels/monitoring_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

void main() {
  test('chỉ gửi notification khi người dùng bật và payload là cry', () async {
    final database = AppDatabase.memory();
    final children = ChildRepository(database);
    final devices = DeviceRepository(database);
    final events = EventRepository(database, devices);
    final settings = SettingsRepository(database);
    final adapter = TestDeviceAdapter();
    final notifications = FakeNotificationService();
    final vm = MonitoringViewModel(
      events,
      settings,
      adapter,
      notifications,
      children,
    );
    const device = EspDevice(
      id: 'BC:NOTIFY:01',
      name: 'BabyCry Alert',
      rssi: -40,
    );
    await devices.saveDevice(device: device);
    await adapter.connect(device);
    await vm.toggleNotifications(true);
    await settings.selectChild(await children.save(name: 'Bé An'));
    await Future<void>.delayed(const Duration(milliseconds: 30));

    BabyCryEventPayload event(String id, {bool isCry = true}) =>
        BabyCryEventPayload(
          sourceEventId: id,
          deviceIdentifier: device.id,
          isCry: isCry,
          occurredAt: DateTime.now(),
          reason: BabyCryReason.hungry,
        );

    adapter.emit(event('quiet', isCry: false));
    adapter.emit(event('cry-1'));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(notifications.shownCount, 1);
    expect(notifications.lastSourceName, 'Bé An');
    expect(notifications.lastReason, BabyCryReason.hungry);
    expect((await events.watchAll().first).single.sourceEventId, 'cry-1');

    await vm.toggleNotifications(false);
    adapter.emit(event('cry-2'));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(notifications.shownCount, 1, reason: 'đã tắt thông báo');

    vm.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    adapter.dispose();
    await database.close();
  });
}
