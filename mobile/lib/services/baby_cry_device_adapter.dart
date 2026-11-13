import '../models/baby_cry_event_payload.dart';
import '../models/esp_device.dart';

abstract interface class BabyCryDeviceAdapter {
  String? get connectedIdentifier;
  Stream<String?> get connectionChanges;
  Stream<BabyCryEventPayload> get events;

  Future<List<EspDevice>> scan();
  Future<void> connect(EspDevice device);
  Future<void> disconnect();
  Future<void> rebootDevice();
  void dispose();
}
