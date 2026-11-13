import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/data/repository/device_repository.dart';
import 'package:esp32_setup/models/esp_device.dart';
import 'package:esp32_setup/viewmodels/configuration_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

void main() {
  test('chỉ lưu thiết bị sau khi kết nối BLE thành công', () async {
    final database = AppDatabase.memory();
    final devices = DeviceRepository(database);
    const device = EspDevice(
      id: 'BC:00:00:32:00:A1',
      name: 'SmartCry',
      rssi: -46,
    );
    const incompatible = EspDevice(
      id: 'BC:00:00:32:00:B7',
      name: 'Thiết bị khác',
      isCompatible: false,
    );
    final adapter = TestDeviceAdapter(
      discoveredDevices: [device, incompatible],
    );
    final vm = ConfigurationViewModel(devices, adapter);
    addTearDown(() async {
      vm.dispose();
      adapter.dispose();
      await database.close();
    });

    await vm.scan();
    expect(vm.discoveredDevices, [device, incompatible]);
    await vm.selectAndConnect(incompatible);
    expect(await devices.watchAll().first, isEmpty);

    await vm.selectAndConnect(device);
    final saved = (await devices.watchAll().first).single;
    expect(saved.bleIdentifier, device.id);
    expect(saved.originalName, device.name);
    expect(vm.isSetupComplete, isTrue);

    await vm.disconnect();
    expect(vm.isSetupComplete, isFalse);
    expect((await devices.watchAll().first).single.bleIdentifier, device.id);
  });
}
