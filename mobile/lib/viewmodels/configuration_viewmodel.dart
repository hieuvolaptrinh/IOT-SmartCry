import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';
import '../data/repository/device_repository.dart';
import '../models/esp_device.dart';
import '../services/baby_cry_device_adapter.dart';

class ConfigurationViewModel extends ChangeNotifier {
  ConfigurationViewModel(this._repository, this._adapter) {
    _devicesSubscription = _repository.watchAll().listen((value) {
      savedDevices = value;
      notifyListeners();
    });
    _connectionSubscription = _adapter.connectionChanges.listen((_) {
      notifyListeners();
    });
  }

  final DeviceRepository _repository;
  final BabyCryDeviceAdapter _adapter;
  late final StreamSubscription<List<Device>> _devicesSubscription;
  late final StreamSubscription<String?> _connectionSubscription;
  bool _disposed = false;

  List<Device> savedDevices = const [];
  List<EspDevice> discoveredDevices = const [];
  EspDevice? setupDevice;
  bool isScanning = false;
  bool isConnecting = false;
  bool isProvisioning = false;
  String? errorMessage;
  String? provisionedIp;

  String? get connectedIdentifier => _adapter.connectedIdentifier;
  bool isDeviceConnected(Device device) =>
      device.bleIdentifier == connectedIdentifier;
  bool get canProvision =>
      setupDevice != null && setupDevice?.id == connectedIdentifier;

  Future<void> scan() async {
    if (isScanning) return;
    isScanning = true;
    errorMessage = null;
    discoveredDevices = const [];
    notifyListeners();
    try {
      discoveredDevices = await _adapter.scan();
    } catch (_) {
      errorMessage = 'Không thể quét thiết bị BabyCry.';
    } finally {
      isScanning = false;
      notifyListeners();
    }
  }

  Future<void> selectAndConnect(EspDevice device) async {
    if (isConnecting || !device.isCompatible) return;
    isConnecting = true;
    errorMessage = null;
    provisionedIp = null;
    notifyListeners();
    try {
      await _adapter.connect(device);
      setupDevice = device;
    } catch (error) {
      errorMessage = error.toString().replaceFirst('Bad state: ', '');
    } finally {
      isConnecting = false;
      notifyListeners();
    }
  }

  Future<void> connectSaved(Device device) => selectAndConnect(
    EspDevice(id: device.bleIdentifier, name: device.displayName, rssi: -50),
  );

  Future<void> disconnect() async {
    await _adapter.disconnect();
    setupDevice = null;
    notifyListeners();
  }

  Future<bool> provision({
    required String ssid,
    required String password,
  }) async {
    if (isProvisioning) return false;
    final device = setupDevice;
    if (device == null || device.id != connectedIdentifier) {
      errorMessage = 'Hãy kết nối thiết bị trước.';
      notifyListeners();
      return false;
    }
    if (ssid.trim().isEmpty) {
      errorMessage = 'Tên Wi-Fi không được để trống.';
      notifyListeners();
      return false;
    }
    isProvisioning = true;
    errorMessage = null;
    provisionedIp = null;
    notifyListeners();
    try {
      final ip = await _adapter.provisionWifi(ssid: ssid, password: password);
      if (_disposed ||
          setupDevice != device ||
          connectedIdentifier != device.id) {
        return false;
      }
      await _repository.saveProvisioned(
        device: device,
        ssid: ssid.trim(),
        ip: ip,
      );
      if (_disposed ||
          setupDevice != device ||
          connectedIdentifier != device.id) {
        return false;
      }
      provisionedIp = ip;
      return true;
    } catch (error) {
      if (!_disposed && setupDevice == device) {
        errorMessage = error.toString().replaceFirst('Bad state: ', '');
      }
      return false;
    } finally {
      isProvisioning = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> rename(Device device, String name) =>
      _repository.rename(device.id, name);

  Future<void> forget(Device device) async {
    if (isDeviceConnected(device)) await disconnect();
    await _repository.forget(device.id);
  }

  void clearSetup() {
    discoveredDevices = const [];
    setupDevice = null;
    provisionedIp = null;
    errorMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _devicesSubscription.cancel();
    _connectionSubscription.cancel();
    super.dispose();
  }
}
