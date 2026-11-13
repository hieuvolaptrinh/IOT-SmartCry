import 'dart:async';
import 'dart:math';

import '../config/app_config.dart';
import '../models/baby_cry_event_payload.dart';
import '../models/baby_cry_reason.dart';
import '../models/esp_device.dart';
import 'baby_cry_device_adapter.dart';

class MockBabyCryDeviceAdapter implements BabyCryDeviceAdapter {
  final _connections = StreamController<String?>.broadcast();
  final _events = StreamController<BabyCryEventPayload>.broadcast();
  final _random = Random();
  String? _connectedIdentifier;
  int _eventSequence = 0;

  @override
  String? get connectedIdentifier => _connectedIdentifier;
  @override
  Stream<String?> get connectionChanges => _connections.stream;
  @override
  Stream<BabyCryEventPayload> get events => _events.stream;

  @override
  Future<List<EspDevice>> scan() async {
    await Future<void>.delayed(AppConfig.mockScanDelay);
    return const [
      EspDevice(id: 'BC:01:32:A1', name: 'BabyCry Nursery', rssi: -46),
      EspDevice(id: 'BC:01:32:B7', name: 'BabyCry Portable', rssi: -64),
      EspDevice(
        id: 'C8:F0:9E:77:10:22',
        name: 'Thiết bị BLE khác',
        rssi: -79,
        isCompatible: false,
      ),
    ];
  }

  @override
  Future<void> connect(EspDevice device) async {
    if (!device.isCompatible) throw StateError('Thiết bị không tương thích.');
    await Future<void>.delayed(AppConfig.mockConnectDelay);
    _connectedIdentifier = device.id;
    _connections.add(device.id);
    _events.add(
      BabyCryEventPayload(
        sourceEventId: 'live-${++_eventSequence}',
        deviceIdentifier: device.id,
        isCry: false,
        occurredAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> disconnect() async {
    _connectedIdentifier = null;
    _connections.add(null);
  }

  @override
  Future<String> provisionWifi({
    required String ssid,
    required String password,
  }) async {
    if (_connectedIdentifier == null) {
      throw StateError('Chưa kết nối thiết bị.');
    }
    await Future<void>.delayed(AppConfig.mockProvisionDelay);
    if (ssid.trim().toLowerCase() == AppConfig.mockFailureSsid) {
      throw StateError('Thiết bị không thể kết nối Wi-Fi.');
    }
    return '192.168.1.${100 + _random.nextInt(50)}';
  }

  @override
  void simulateCry() {
    final deviceId = _connectedIdentifier;
    if (deviceId == null) return;
    final reasons = BabyCryReason.values;
    _events.add(
      BabyCryEventPayload(
        sourceEventId:
            'mock-${DateTime.now().microsecondsSinceEpoch}-${++_eventSequence}',
        deviceIdentifier: deviceId,
        isCry: true,
        reason: reasons[_random.nextInt(reasons.length)],
        confidence: 0.72 + _random.nextDouble() * 0.25,
        occurredAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> testSpeaker() async {}

  @override
  Future<void> rebootDevice() async {}

  @override
  void dispose() {
    _connections.close();
    _events.close();
  }
}
