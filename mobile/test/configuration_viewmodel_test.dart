import 'dart:async';

import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/data/repository/device_repository.dart';
import 'package:esp32_setup/services/mock_baby_cry_device_adapter.dart';
import 'package:esp32_setup/viewmodels/configuration_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('chỉ lưu và báo thành công sau khi nhận IP xác nhận', () async {
    final database = AppDatabase.memory();
    final adapter = _WaitingDeviceAdapter();
    final vm = ConfigurationViewModel(DeviceRepository(database), adapter);
    addTearDown(() async {
      vm.dispose();
      adapter.dispose();
      await database.close();
    });

    await vm.scan();
    await vm.selectAndConnect(vm.discoveredDevices.first);
    final attempt = vm.provision(ssid: 'Home WiFi', password: 'secret');

    expect(vm.isProvisioning, isTrue);
    expect(vm.provisionedIp, isNull);
    expect(await database.select(database.devices).get(), isEmpty);
    expect(await vm.provision(ssid: 'Other WiFi', password: 'secret'), isFalse);

    adapter.response.complete('192.168.1.27');
    expect(await attempt, isTrue);
    expect(vm.isProvisioning, isFalse);
    expect(vm.provisionedIp, '192.168.1.27');
    expect(
      (await database.select(database.devices).get()).single.ssid,
      'Home WiFi',
    );
  });

  test('quét, kết nối và xử lý provision thất bại/thành công', () async {
    final database = AppDatabase.memory();
    final devices = DeviceRepository(database);
    final adapter = MockBabyCryDeviceAdapter();
    final vm = ConfigurationViewModel(devices, adapter);

    await vm.scan();
    expect(vm.discoveredDevices, isNotEmpty);
    await vm.selectAndConnect(vm.discoveredDevices.first);
    expect(vm.canProvision, isTrue);

    expect(await vm.provision(ssid: '', password: ''), isFalse);
    expect(vm.errorMessage, 'Tên Wi-Fi không được để trống.');
    expect(await vm.provision(ssid: 'demo-fail', password: 'secret'), isFalse);
    expect(vm.errorMessage, contains('không thể kết nối Wi-Fi'));

    expect(await vm.provision(ssid: 'Home WiFi', password: 'secret'), isTrue);
    expect(vm.provisionedIp, isNotNull);
    expect(
      (await database.select(database.devices).get()).single.ssid,
      'Home WiFi',
    );

    vm.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    adapter.dispose();
    await database.close();
  });
}

class _WaitingDeviceAdapter extends MockBabyCryDeviceAdapter {
  final response = Completer<String>();

  @override
  Future<String> provisionWifi({
    required String ssid,
    required String password,
  }) => response.future;
}
