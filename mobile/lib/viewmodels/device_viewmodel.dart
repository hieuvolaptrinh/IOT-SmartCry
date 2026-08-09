import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/esp_device.dart';

class DeviceViewModel extends ChangeNotifier {
  DeviceConnectionState _state = DeviceConnectionState.idle;
  List<EspDevice> _devices = const [];
  EspDevice? _connectedDevice;
  String? _errorMessage;
  int _scanGeneration = 0;

  DeviceConnectionState get state => _state;
  List<EspDevice> get devices => List.unmodifiable(_devices);
  EspDevice? get connectedDevice => _connectedDevice;
  String? get errorMessage => _errorMessage;
  bool get isScanning => _state == DeviceConnectionState.scanning;
  bool get isConnecting => _state == DeviceConnectionState.connecting;
  bool get isConnected =>
      _state == DeviceConnectionState.connected && _connectedDevice != null;

  Future<void> scan() async {
    if (isScanning || isConnecting) return;
    final generation = ++_scanGeneration;
    _devices = const [];
    _errorMessage = null;
    _state = DeviceConnectionState.scanning;
    notifyListeners();

    await Future<void>.delayed(AppConfig.mockScanDelay);
    if (generation != _scanGeneration) return;

    _devices = const [
      EspDevice(
        id: 'D4:8A:FC:01:32:A1',
        name: 'ESP32-Setup-01',
        rssi: -48,
      ),
      EspDevice(
        id: 'D4:8A:FC:01:32:B7',
        name: 'ESP32-Lab-02',
        rssi: -67,
        mockConnectionFails: true,
      ),
      EspDevice(
        id: 'C8:F0:9E:77:10:22',
        name: 'Thiết bị BLE khác',
        rssi: -79,
        isCompatible: false,
      ),
    ];
    _state = isConnected
        ? DeviceConnectionState.connected
        : DeviceConnectionState.idle;
    notifyListeners();
  }

  void stopScan() {
    if (!isScanning) return;
    _scanGeneration++;
    _state = isConnected
        ? DeviceConnectionState.connected
        : DeviceConnectionState.idle;
    notifyListeners();
  }

  Future<void> connect(EspDevice device) async {
    if (isConnecting || isScanning || !device.isCompatible) return;
    _errorMessage = null;
    _state = DeviceConnectionState.connecting;
    notifyListeners();

    await Future<void>.delayed(AppConfig.mockConnectDelay);
    if (device.mockConnectionFails) {
      _connectedDevice = null;
      _state = DeviceConnectionState.error;
      _errorMessage = 'Không thể kết nối thiết bị mẫu này. Hãy thử thiết bị khác.';
    } else {
      _connectedDevice = device;
      _state = DeviceConnectionState.connected;
    }
    notifyListeners();
  }

  void disconnect() {
    _scanGeneration++;
    _connectedDevice = null;
    _errorMessage = null;
    _state = DeviceConnectionState.idle;
    notifyListeners();
  }

  void clearError() {
    _errorMessage = null;
    if (_state == DeviceConnectionState.error) {
      _state = DeviceConnectionState.idle;
    }
    notifyListeners();
  }
}
