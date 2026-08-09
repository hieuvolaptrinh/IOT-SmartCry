import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/data/repository/child_repository.dart';
import 'package:esp32_setup/data/repository/device_repository.dart';
import 'package:esp32_setup/data/repository/event_repository.dart';
import 'package:esp32_setup/data/repository/settings_repository.dart';
import 'package:esp32_setup/models/esp_device.dart';
import 'package:esp32_setup/services/mock_baby_cry_device_adapter.dart';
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
    final adapter = MockBabyCryDeviceAdapter();
    final notifications = FakeNotificationService();
    final vm = MonitoringViewModel(
      events,
      devices,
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
    await devices.saveProvisioned(
      device: device,
      ssid: 'Home',
      ip: '192.168.1.20',
    );
    await adapter.connect(device);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(notifications.shownCount, 0, reason: 'non-cry không được cảnh báo');

    await vm.toggleNotifications(true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    adapter.simulateCry();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(notifications.shownCount, 1);

    await vm.toggleNotifications(false);
    adapter.simulateCry();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(notifications.shownCount, 1, reason: 'đã tắt thông báo');

    vm.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    adapter.dispose();
    await database.close();
  });
}
