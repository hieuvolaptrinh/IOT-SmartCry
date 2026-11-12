import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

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
/// 2. Gửi cấu hình Wi-Fi và nhận kết quả qua MQTT.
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
  static const _wifiResultFilter = 'smartcry/+/config/result';
  static const _wifiConfigTimeout = Duration(seconds: 65);
  final _random = Random.secure();
  Completer<bool>? _waitingForWifiSubscription;
  ({String topic, String id, Completer<Map<String, dynamic>?> result})?
  _pendingWifiConfig;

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
    final clientId =
        'SmartCry_App_${DateTime.now().millisecondsSinceEpoch % 10000}';
    _mqttClient = MqttServerClient.withPort(brokerUri, clientId, brokerPort);

    _mqttClient!.logging(on: false);
    _mqttClient!.keepAlivePeriod = 30;
    _mqttClient!.autoReconnect = true;
    _mqttClient!.onSubscribed = (topic) =>
        _completeWifiSubscription(topic, true);
    _mqttClient!.onSubscribeFail = (topic) =>
        _completeWifiSubscription(topic, false);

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
        _mqttClient!.subscribe(
          'smartcry/SmartCry-01/events',
          MqttQos.atLeastOnce,
        );
        _mqttClient!.subscribe('smartcry/+/status', MqttQos.atLeastOnce);
        _mqttClient!.subscribe(
          'smartcry/SmartCry-01/status',
          MqttQos.atLeastOnce,
        );
        _mqttClient!.subscribe(_wifiResultFilter, MqttQos.atLeastOnce);

        _mqttClient!.updates?.listen((messages) {
          for (final message in messages) {
            final recMess = message.payload as MqttPublishMessage;
            if (message.topic.endsWith('/config/result') &&
                recMess.header?.retain == true) {
              continue;
            }
            final payloadStr = MqttPublishPayload.bytesToStringAsString(
              recMess.payload.message,
            );
            _handleIncomingMqttMessage(message.topic, payloadStr);
          }
        });
      } else {
        debugPrint(
          '[SmartCry Adapter] Kết nối MQTT không thành công: ${status?.state}',
        );
      }
    } catch (e) {
      debugPrint('[SmartCry Adapter] Lỗi kết nối MQTT: $e');
    }
  }

  void _completeWifiSubscription(String topic, bool subscribed) {
    final waiting = _waitingForWifiSubscription;
    if (topic == _wifiResultFilter && waiting != null && !waiting.isCompleted) {
      waiting.complete(subscribed);
    }
  }

  void _cancelWifiRequest() {
    final waiting = _waitingForWifiSubscription;
    if (waiting != null && !waiting.isCompleted) waiting.complete(false);
    final result = _pendingWifiConfig?.result;
    if (result != null && !result.isCompleted) result.complete(null);
  }

  void _handleIncomingMqttMessage(String topic, String payloadStr) {
    try {
      final data = jsonDecode(payloadStr) as Map<String, dynamic>;
      if (topic.endsWith('/config/result')) {
        final pending = _pendingWifiConfig;
        if (pending != null &&
            topic == pending.topic &&
            data['request_id'] == pending.id &&
            data['success'] is bool &&
            !pending.result.isCompleted) {
          pending.result.complete(data);
        }
        return;
      }
      debugPrint('[SmartCry Adapter] Nhận bản tin MQTT [$topic]: $payloadStr');

      // Nếu là gói tin trạng thái heartbeat / online
      if (topic.endsWith('/status')) return;

      final isCry = data['is_cry'] as bool? ?? false;
      final deviceId =
          (data['device_id'] as String?) ??
          _connectedIdentifier ??
          'SmartCry-01';
      final reasonCode = data['reason'] as String? ?? 'other';
      final confidence = (data['confidence'] as num?)?.toDouble() ?? 0.0;
      final sourceEventId =
          data['source_event_id'] as String? ??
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
        final isSmartCry =
            name.toLowerCase().contains('smartcry') ||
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
    _cancelWifiRequest();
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
        debugPrint(
          '[SmartCry BLE] Kết nối BLE trực tiếp gặp lỗi: $e (Vẫn tiếp tục qua Wi-Fi)',
        );
      }
    }

    _connections.add(device.id);

    // Đăng ký topic riêng cho thiết bị vừa kết nối (nếu MQTT đã sẵn sàng)
    if (_mqttClient != null &&
        _mqttClient!.connectionStatus?.state == MqttConnectionState.connected) {
      try {
        _mqttClient!.subscribe(
          'smartcry/${device.id}/events',
          MqttQos.atLeastOnce,
        );
        _mqttClient!.subscribe(
          'smartcry/SmartCry-01/events',
          MqttQos.atLeastOnce,
        );
      } catch (e) {
        debugPrint('[SmartCry Adapter] Lỗi đăng ký topic: $e');
      }
    }
  }

  @override
  Future<void> disconnect() async {
    _cancelWifiRequest();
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
    final client = _mqttClient;
    final deviceId = _connectedIdentifier;
    if (deviceId == null) throw StateError('Hãy kết nối thiết bị trước.');
    if (client == null ||
        client.connectionStatus?.state != MqttConnectionState.connected) {
      throw StateError('App chưa kết nối MQTT. Hãy kiểm tra mạng và thử lại.');
    }
    if (_pendingWifiConfig != null) {
      throw StateError('Đang chờ kết quả của lần gửi trước.');
    }
    final id = List.generate(
      16,
      (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final result = Completer<Map<String, dynamic>?>();
    final topic = 'smartcry/$deviceId/config';
    _pendingWifiConfig = (topic: '$topic/result', id: id, result: result);

    try {
      if (client.getSubscriptionsStatus(_wifiResultFilter) !=
          MqttSubscriptionStatus.active) {
        final waiting = _waitingForWifiSubscription = Completer<bool>();
        try {
          client.subscribe(_wifiResultFilter, MqttQos.atLeastOnce);
          final subscribed = await waiting.future.timeout(
            const Duration(seconds: 5),
            onTimeout: () => false,
          );
          if (!subscribed && !result.isCompleted) {
            throw StateError('App chưa nhận được xác nhận đăng ký MQTT.');
          }
        } finally {
          _waitingForWifiSubscription = null;
        }
      }
      if (result.isCompleted || _connectedIdentifier != deviceId) {
        throw StateError('Đã ngắt kết nối thiết bị.');
      }
      final builder = MqttClientPayloadBuilder()
        ..addUTF8String(
          jsonEncode({'request_id': id, 'ssid': ssid.trim(), 'pass': password}),
        );
      client.publishMessage(topic, MqttQos.atLeastOnce, builder.payload!);

      final response = await result.future.timeout(
        _wifiConfigTimeout,
        onTimeout: () => throw StateError(
          'Chưa nhận được xác nhận từ ESP32. Hãy kiểm tra thiết bị đang online '
          'và mạng Wi-Fi mới có Internet, rồi thử lại.',
        ),
      );
      if (response == null) throw StateError('Đã ngắt kết nối thiết bị.');
      if (response['success'] != true) {
        throw StateError(switch (response['error']) {
          'busy' => 'ESP32 đang xử lý một cấu hình Wi-Fi khác.',
          'save_failed' => 'ESP32 không thể lưu cấu hình Wi-Fi.',
          'wifi_failed' =>
            'ESP32 không thể kết nối Wi-Fi mới. Hãy kiểm tra tên mạng và mật khẩu.',
          'mqtt_unavailable' =>
            'ESP32 đã vào Wi-Fi mới nhưng không kết nối được MQTT. Hãy kiểm tra Internet của mạng mới.',
          _ => 'ESP32 không thể xử lý cấu hình Wi-Fi.',
        });
      }
      final ip = response['ip'];
      if (ip is! String ||
          InternetAddress.tryParse(ip)?.type != InternetAddressType.IPv4 ||
          ip == '0.0.0.0') {
        throw StateError('ESP32 chưa xác nhận địa chỉ IP hợp lệ.');
      }
      return ip;
    } finally {
      _pendingWifiConfig = null;
    }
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
    _cancelWifiRequest();
    _bleScanSub?.cancel();
    _connectedBleDevice?.disconnect();
    _mqttClient?.disconnect();
    _connections.close();
    _events.close();
  }
}
