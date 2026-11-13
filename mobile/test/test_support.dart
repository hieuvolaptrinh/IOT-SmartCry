import 'dart:async';

import 'package:esp32_setup/models/baby_cry_event_payload.dart';
import 'package:esp32_setup/models/baby_cry_reason.dart';
import 'package:esp32_setup/models/esp_device.dart';
import 'package:esp32_setup/services/baby_cry_device_adapter.dart';
import 'package:esp32_setup/services/notification_service.dart';

class TestDeviceAdapter implements BabyCryDeviceAdapter {
  TestDeviceAdapter({this.discoveredDevices = const []});

  final List<EspDevice> discoveredDevices;
  final _connections = StreamController<String?>.broadcast();
  final _events = StreamController<BabyCryEventPayload>.broadcast();

  @override
  String? connectedIdentifier;

  @override
  Stream<String?> get connectionChanges => _connections.stream;

  @override
  Stream<BabyCryEventPayload> get events => _events.stream;

  @override
  Future<List<EspDevice>> scan() async => discoveredDevices;

  @override
  Future<void> connect(EspDevice device) async {
    connectedIdentifier = device.id;
    _connections.add(device.id);
  }

  @override
  Future<void> disconnect() async {
    connectedIdentifier = null;
    _connections.add(null);
  }

  void emit(BabyCryEventPayload event) => _events.add(event);

  @override
  Future<void> rebootDevice() async {}

  @override
  void dispose() {
    unawaited(_connections.close());
    unawaited(_events.close());
  }
}

class FakeNotificationService implements NotificationService {
  bool permissionGranted = true;
  int shownCount = 0;
  BabyCryReason? lastReason;
  String? lastSourceName;
  void Function()? onTap;

  @override
  Future<void> initialize({required void Function() onTap}) async {
    this.onTap = onTap;
  }

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> showCryAlert({
    required int eventId,
    required String sourceName,
    required BabyCryReason reason,
  }) async {
    shownCount++;
    lastReason = reason;
    lastSourceName = sourceName;
  }
}
