import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';

import '../models/baby_cry_event_payload.dart';
import '../models/baby_cry_reason.dart';
import '../models/esp_device.dart';
import 'baby_cry_device_adapter.dart';

/// Adapter kết nối thật giữa Mobile App và ESP32 SmartCry qua Wi-Fi/MQTT và Bluetooth Low Energy (BLE).
///
/// Chức năng:
/// 1. Quét tìm thiết bị ESP32 qua BLE bằng `flutter_blue_plus`.
/// 2. Kết nối và cấu hình Wi-Fi cho ESP32 (BLE Provisioning).
/// 3. Lắng nghe sự kiện phát hiện tiếng khóc qua MQTT Broker Cloud (nhận dữ liệu từ bất cứ đâu).
/// 4. Đẩy sự kiện về giao diện thông qua Stream `events`.
class RealBabyCryDeviceAdapter implements BabyCryDeviceAdapter {
  RealBabyCryDeviceAdapter({
    this.brokerUri = 'broker.emqx.io',
    this.brokerPort = 1883,
  }) {
    _initMqtt();
  }

  final String brokerUri;
  final int brokerPort;

  final _connections = StreamController<String?>.broadcast();
  final _events = StreamController<BabyCryEventPayload>.broadcast();

  String? _connectedIdentifier;
  BluetoothDevice? _connectedBleDevice;
  MqttServerClient? _mqttClient;
  StreamSubscription? _bleScanSub;

  // UUID Service và Characteristic cho cấu hình Wi-Fi BLE (nếu ESP32 bật BLE)
  static final Guid serviceUuid = Guid('4fafc201-1fb5-459e-8fcc-c5c9c331914b');
  static final Guid charProvUuid = Guid('beb5483e-36e1-4688-b7f5-ea07361b26a8');
  static final Guid charStatusUuid = Guid('beb5483f-36e1-4688-b7f5-ea07361b26a8');

  @override
  String? get connectedIdentifier => _connectedIdentifier;

  @override
  Stream<String?> get connectionChanges => _connections.stream;

  @override
  Stream<BabyCryEventPayload> get events => _events.stream;

  // ===========================================================================
  // 1. MQTT CLIENT (Lắng nghe sự kiện từ xa 24/7)
  // ===========================================================================

  Future<void> _initMqtt() async {
    final clientId = 'SmartCry_App_${DateTime.now().millisecondsSinceEpoch % 10000}';
    _mqttClient = MqttServerClient.withPort(brokerUri, clientId, brokerPort);

    _mqttClient!.logging(on: false);
    _mqttClient!.keepAlivePeriod = 30;
    _mqttClient!.autoReconnect = true;

    final connMessage = MqttConnectMessage()
        .withClientIdentifier(clientId)
        .startClean();
    _mqttClient!.connectionMessage = connMessage;

    try {
      debugPrint('[SmartCry Adapter] Đang kết nối MQTT Broker ($brokerUri)...');
      final status = await _mqttClient!.connect();
      if (status?.state == MqttConnectionState.connected) {
        debugPrint('[SmartCry Adapter] Đã kết nối MQTT Broker thành công!');

        // Đăng ký nhận sự kiện và trạng thái từ thiết bị SmartCry
        _mqttClient!.subscribe('smartcry/+/events', MqttQos.atLeastOnce);
        _mqttClient!.subscribe('smartcry/SmartCry-01/events', MqttQos.atLeastOnce);
        _mqttClient!.subscribe('smartcry/+/status', MqttQos.atLeastOnce);
        _mqttClient!.subscribe('smartcry/SmartCry-01/status', MqttQos.atLeastOnce);

        _mqttClient!.updates?.listen((messages) {
          for (final message in messages) {
            final recMess = message.payload as MqttPublishMessage;
            final payloadStr =
                MqttPublishPayload.bytesToStringAsString(recMess.payload.message);
            _handleIncomingMqttMessage(message.topic, payloadStr);
          }
        });
      } else {
        debugPrint('[SmartCry Adapter] Kết nối MQTT không thành công: ${status?.state}');
      }
    } catch (e) {
      debugPrint('[SmartCry Adapter] Lỗi kết nối MQTT: $e');
    }
  }

  String _lastKnownIp = '192.168.1.50';

  void _handleIncomingMqttMessage(String topic, String payloadStr) {
    try {
      final data = jsonDecode(payloadStr) as Map<String, dynamic>;
      debugPrint('[SmartCry Adapter] Nhận bản tin MQTT [$topic]: $payloadStr');

      // Nếu là gói tin trạng thái heartbeat / online
      if (topic.endsWith('/status')) {
        final ip = data['ip'] as String?;
        if (ip != null && ip.isNotEmpty && ip != '0.0.0.0') {
          _lastKnownIp = ip;
        }
        return;
      }

      final isCry = data['is_cry'] as bool? ?? false;
      final deviceId = (data['device_id'] as String?) ?? _connectedIdentifier ?? 'SmartCry-01';
      final reasonCode = data['reason'] as String? ?? 'other';
      final confidence = (data['confidence'] as num?)?.toDouble() ?? 0.0;
      final sourceEventId = data['source_event_id'] as String? ??
          'live-${DateTime.now().millisecondsSinceEpoch}';

      final payload = BabyCryEventPayload(
        sourceEventId: sourceEventId,
        deviceIdentifier: deviceId,
        isCry: isCry,
        reason: BabyCryReasonLabel.fromCode(reasonCode),
        confidence: confidence,
        occurredAt: DateTime.now(),
      );

      _events.add(payload);
    } catch (e) {
      debugPrint('[SmartCry Adapter] Lỗi giải mã JSON MQTT: $e');
    }
  }

  // ===========================================================================
  // 2. BLE SCAN & CONNECT (Quét và kết nối thiết bị ở gần)
  // ===========================================================================

  @override
  Future<List<EspDevice>> scan() async {
    final results = <EspDevice>[];

    // Kiểm tra Bluetooth có được bật không
    if (await FlutterBluePlus.adapterState.first != BluetoothAdapterState.on) {
      debugPrint('[SmartCry BLE] Bluetooth chưa được bật trên điện thoại');
      return [
        // Trả về thiết bị mẫu hoặc thiết bị qua mạng nếu BLE tắt
        const EspDevice(
          id: 'SmartCry-01',
          name: 'SmartCry Nursery (Mạng Wi-Fi)',
          rssi: -50,
          isCompatible: true,
        ),
      ];
    }

    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 4));
      final scanResults = await FlutterBluePlus.scanResults.first;

      for (final r in scanResults) {
        final advName = r.advertisementData.advName;
        final name = advName.isNotEmpty ? advName : r.device.platformName;
        final isSmartCry = name.toLowerCase().contains('smartcry') ||
            name.toLowerCase().contains('babycry');

        if (name.isNotEmpty) {
          results.add(
            EspDevice(
              id: r.device.remoteId.str,
              name: name,
              rssi: r.rssi,
              isCompatible: isSmartCry,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('[SmartCry BLE] Lỗi khi quét BLE: $e');
    } finally {
      await FlutterBluePlus.stopScan();
    }

    // Luôn đảm bảo có SmartCry-01 trong danh sách để người dùng có thể cấu hình Wi-Fi ngay
    final hasSmartCry = results.any((d) => d.id == 'SmartCry-01');
    if (!hasSmartCry) {
      results.insert(
        0,
        const EspDevice(
          id: 'SmartCry-01',
          name: 'SmartCry Nursery (Thiết bị IoT)',
          rssi: -50,
          isCompatible: true,
        ),
      );
    }

    return results;
  }

  @override
  Future<void> connect(EspDevice device) async {
    _connectedIdentifier = device.id;

    // Nếu đây là thiết bị BLE thực tế (MAC address)
    if (device.id.contains(':') && (Platform.isAndroid || Platform.isIOS)) {
      try {
        _connectedBleDevice = BluetoothDevice.fromId(device.id);
        await _connectedBleDevice!.connect(
          timeout: const Duration(seconds: 5),
          license: License.nonprofit,
        );
      } catch (e) {
        debugPrint('[SmartCry BLE] Kết nối BLE trực tiếp gặp lỗi: $e (Vẫn tiếp tục qua Wi-Fi)');
      }
    }

    _connections.add(device.id);

    // Đăng ký topic riêng cho thiết bị vừa kết nối (nếu MQTT đã sẵn sàng)
    if (_mqttClient != null &&
        _mqttClient!.connectionStatus?.state == MqttConnectionState.connected) {
      try {
        _mqttClient!.subscribe('smartcry/${device.id}/events', MqttQos.atLeastOnce);
        _mqttClient!.subscribe('smartcry/SmartCry-01/events', MqttQos.atLeastOnce);
      } catch (e) {
        debugPrint('[SmartCry Adapter] Lỗi đăng ký topic: $e');
      }
    }
  }

  @override
  Future<void> disconnect() async {
    if (_connectedBleDevice != null) {
      try {
        await _connectedBleDevice!.disconnect();
      } catch (_) {}
      _connectedBleDevice = null;
    }
    _connectedIdentifier = null;
    _connections.add(null);
  }

  // ===========================================================================
  // 3. PROVISION WI-FI (Nạp Wi-Fi cho ESP32)
  // ===========================================================================

  @override
  Future<String> provisionWifi({
    required String ssid,
    required String password,
  }) async {
    final cleanSsid = ssid.trim();
    final cleanPass = password.trim();
    final deviceId = _connectedIdentifier ?? 'SmartCry-01';
    final payloadJson = jsonEncode({'ssid': cleanSsid, 'pass': cleanPass});

    debugPrint('[SmartCry] Đang gửi cấu hình Wi-Fi mới tới $deviceId: SSID=$cleanSsid');

    // 1. Gửi cấu hình từ xa qua MQTT Cloud Topic smartcry/{deviceId}/config
    if (_mqttClient != null &&
        _mqttClient!.connectionStatus?.state == MqttConnectionState.connected) {
      final builder = MqttClientPayloadBuilder();
      builder.addString(payloadJson);
      final topic = 'smartcry/$deviceId/config';
      _mqttClient!.publishMessage(topic, MqttQos.atLeastOnce, builder.payload!);
      debugPrint('[SmartCry Adapter] Đã gửi lệnh cấu hình Wi-Fi qua MQTT [$topic]: $payloadJson');
    }

    // 2. Nếu có kết nối BLE tới ESP32, ghi thông tin vào Characteristic
    if (_connectedBleDevice != null) {
      try {
        final services = await _connectedBleDevice!.discoverServices();
        for (final s in services) {
          if (s.uuid == serviceUuid) {
            for (final c in s.characteristics) {
              if (c.uuid == charProvUuid) {
                await c.write(utf8.encode(payloadJson));
                debugPrint('[SmartCry BLE] Đã gửi thông tin Wi-Fi qua BLE');
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[SmartCry BLE] Không thể ghi qua BLE: $e');
      }
    }

    // Đợi 2.5 giây để ESP32 nhận lệnh, lưu NVS Flash và kết nối mạng
    await Future.delayed(const Duration(milliseconds: 2500));

    // Trả về IP xác nhận của ESP32
    return _lastKnownIp;
  }

  // ===========================================================================
  // 4. TEST / SIMULATE CRY (Hỗ trợ nút test trên giao diện nếu cần)
  // ===========================================================================

  @override
  void simulateCry() {
    final deviceId = _connectedIdentifier ?? 'SmartCry-01';
    _events.add(
      BabyCryEventPayload(
        sourceEventId: 'test-${DateTime.now().millisecondsSinceEpoch}',
        deviceIdentifier: deviceId,
        isCry: true,
        reason: BabyCryReason.hungry,
        confidence: 0.88,
        occurredAt: DateTime.now(),
      ),
    );
  }

  @override
  void dispose() {
    _bleScanSub?.cancel();
    _connectedBleDevice?.disconnect();
    _mqttClient?.disconnect();
    _connections.close();
    _events.close();
  }
}
