import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/baby_cry_event_payload.dart';
import '../models/baby_cry_reason.dart';
import '../models/esp_device.dart';
import 'baby_cry_device_adapter.dart';
import 'notification_service.dart';

/// Adapter kết nối trực tiếp giữa Mobile App và ESP32 SmartCry qua Bluetooth Low Energy (BLE).
///
/// BLE Only Mode - Đơn giản, nhanh, tiết kiệm pin:
/// 1. Quét tìm thiết bị ESP32 qua BLE bằng `flutter_blue_plus`
/// 2. Kết nối trực tiếp qua BLE (không cần WiFi)
/// 3. Nhận sự kiện phát hiện tiếng khóc realtime qua BLE Notification
/// 4. Hoạt động hoàn toàn offline
///
/// Ưu điểm:
/// - Kết nối siêu nhanh (3-5 giây)
/// - Không cần nhập mật khẩu WiFi
/// - Tiết kiệm pin ESP32 (BLE dùng ít năng lượng hơn WiFi 70%)
/// - Đơn giản, ít lỗi
class RealBabyCryDeviceAdapter implements BabyCryDeviceAdapter {
  final _backgroundMonitoring = AndroidBleMonitoringService();
  final _connections = StreamController<String?>.broadcast();
  final _events = StreamController<BabyCryEventPayload>.broadcast();

  String? _connectedIdentifier;
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _controlChar;
  StreamSubscription? _cryEventSub;
  StreamSubscription? _statusSub;
  StreamSubscription? _deviceConnectionSub;

  // Regex kiểm tra địa chỉ Bluetooth hợp lệ (6 octet, phân cách bởi : hoặc -)
  static final _validBleAddress = RegExp(
    r'^([0-9A-Fa-f]{2}[:\-]){5}[0-9A-Fa-f]{2}$',
  );
  static final _validPeripheralId = RegExp(
    r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  /// Yêu cầu quyền Bluetooth & Location runtime trên Android
  Future<bool> _requestPermissions() async {
    try {
      // flutter_blue_plus >= 1.31.0 tự xin quyền khi gọi turnOn hoặc startScan
      // Nhưng cần đảm bảo Bluetooth adapter đã bật
      if (await FlutterBluePlus.adapterState
              .firstWhere((state) => state != BluetoothAdapterState.unknown)
              .timeout(const Duration(seconds: 5)) !=
          BluetoothAdapterState.on) {
        debugPrint('[SmartCry BLE] Đang bật Bluetooth...');
        if (defaultTargetPlatform != TargetPlatform.android) return false;
        try {
          await FlutterBluePlus.turnOn();
        } catch (_) {
          debugPrint('[SmartCry BLE] Không thể bật Bluetooth tự động');
          return false;
        }
      }
      return true;
    } catch (e) {
      debugPrint('[SmartCry BLE] Lỗi kiểm tra quyền: $e');
      return false;
    }
  }

  @override
  String? get connectedIdentifier => _connectedIdentifier;

  @override
  Stream<String?> get connectionChanges => _connections.stream;

  @override
  Stream<BabyCryEventPayload> get events => _events.stream;

  // ===========================================================================
  // BLE SCAN & CONNECT
  // ===========================================================================

  @override
  Future<List<EspDevice>> scan() async {
    final results = <EspDevice>[];

    // Yêu cầu quyền trước khi quét
    if (!await _requestPermissions()) {
      debugPrint('[SmartCry BLE] Bluetooth chưa sẵn sàng hoặc thiếu quyền');
      return [];
    }

    try {
      debugPrint('[SmartCry BLE] Bắt đầu quét thiết bị SmartCry...');

      // Dừng scan cũ nếu có
      if (FlutterBluePlus.isScanningNow) {
        await FlutterBluePlus.stopScan();
      }

      // Thu thập kết quả qua stream (đáng tin cậy hơn lastScanResults)
      final allResults = <ScanResult>[];
      final subscription = FlutterBluePlus.onScanResults.listen((scanResults) {
        allResults.addAll(scanResults);
      });

      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 5),
        androidUsesFineLocation: true,
      );

      // Chờ quét hoàn tất
      await FlutterBluePlus.isScanning.where((val) => !val).first;
      await subscription.cancel();

      // Loại bỏ trùng lặp theo remoteId
      final uniqueResults = <String, ScanResult>{};
      for (final r in allResults) {
        uniqueResults[r.device.remoteId.str] = r;
      }

      // Debug: log tất cả thiết bị BLE tìm thấy
      debugPrint('[SmartCry BLE] Tổng thiết bị BLE tìm thấy: ${uniqueResults.length}');
      for (final r in uniqueResults.values) {
        final advName = r.advertisementData.advName;
        final pName = r.device.platformName;
        final svcUuids = r.advertisementData.serviceUuids.map((u) => u.toString()).toList();
        debugPrint(
          '[SmartCry BLE]   -> "${advName.isNotEmpty ? advName : pName}" '
          '(${r.device.remoteId.str}) RSSI:${r.rssi} services:$svcUuids',
        );
      }

      for (final r in uniqueResults.values) {
        final advName = r.advertisementData.advName;
        final name = advName.isNotEmpty ? advName : r.device.platformName;
        final nameLower = name.toLowerCase();

        final hasSmartCryService = r.advertisementData.serviceUuids.any(
          (u) => u.toString().toLowerCase().contains('181a'),
        );

        // Nhận diện thiết bị SmartCry: tên chứa "smartcry", "crysense", "cry"
        // hoặc có service UUID 0x181A
        final isSmartCry = nameLower.contains('smartcry') ||
            nameLower.contains('crysense') ||
            nameLower.contains('cry') ||
            hasSmartCryService;

        // Hiển thị tất cả thiết bị BLE, đánh dấu SmartCry là "tương thích"
        final displayName = name.isNotEmpty ? name : 'Không tên (${r.device.remoteId.str})';
        results.add(
          EspDevice(
            id: r.device.remoteId.str,
            name: displayName,
            rssi: r.rssi,
            isCompatible: isSmartCry,
          ),
        );
      }

      // Sắp xếp: thiết bị tương thích lên đầu, sau đó theo RSSI mạnh nhất
      results.sort((a, b) {
        if (a.isCompatible != b.isCompatible) {
          return a.isCompatible ? -1 : 1;
        }
        return (b.rssi ?? -127).compareTo(a.rssi ?? -127);
      });
    } catch (e) {
      debugPrint('[SmartCry BLE] Lỗi khi quét BLE: $e');
    }

    if (results.isEmpty) {
      debugPrint(
        '[SmartCry BLE] Không tìm thấy thiết bị. Hãy đảm bảo ESP32 đã bật nguồn.',
      );
    }

    return results;
  }

  @override
  Future<void> connect(EspDevice device) async {
    // Validate địa chỉ Bluetooth trước khi kết nối
    final validId = defaultTargetPlatform == TargetPlatform.iOS
        ? _validPeripheralId.hasMatch(device.id)
        : _validBleAddress.hasMatch(device.id);
    if (!validId) {
      throw StateError(
        'Địa chỉ Bluetooth không hợp lệ: ${device.id}. '
        'Vui lòng quên thiết bị cũ và quét lại.',
      );
    }

    await disconnect();
    try {
      debugPrint('[SmartCry BLE] Đang kết nối ${device.name}...');

      final peripheral = BluetoothDevice.fromId(device.id);
      _connectedDevice = peripheral;

      // Kết nối BLE
      await peripheral.connect(
        timeout: const Duration(seconds: 15),
        license: License.nonprofit,
      );

      debugPrint('[SmartCry BLE] ✅ Đã kết nối ${device.name}');

      // Lắng nghe trạng thái ngắt kết nối
      _deviceConnectionSub = peripheral.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          debugPrint('[SmartCry BLE] ⚠️ Thiết bị bị ngắt kết nối ngoài ý muốn!');
          unawaited(disconnect());
        }
      });

      // Discover services & characteristics
      final services = await peripheral.discoverServices();
      final sessionId = DateTime.now().microsecondsSinceEpoch;

      for (final service in services) {
        final serviceStr = service.uuid.str128.toLowerCase();
        if (serviceStr.contains('181a')) {
          debugPrint('[SmartCry BLE] ✅ Tìm thấy SmartCry GATT Service: ${service.uuid}');

          for (final char in service.characteristics) {
            final charStr = char.uuid.str128.toLowerCase();

            if (charStr.contains('2a6e')) {
              // Bật notification cho sự kiện khóc
              _cryEventSub = char.onValueReceived.listen(
                (value) => _handleCryEvent(value, device.id, sessionId),
              );
              await char.setNotifyValue(true);
              debugPrint('[SmartCry BLE] ✅ Đã subscribe Cry Event Notification (${char.uuid})');
            } else if (charStr.contains('2a19')) {
              // Bật notification cho status (tùy chọn)
              await char.setNotifyValue(true);
              _statusSub = char.onValueReceived.listen(_handleStatus);
              debugPrint('[SmartCry BLE] ✅ Đã subscribe Status Notification (${char.uuid})');
            } else if (charStr.contains('2a3d')) {
              _controlChar = char;
              debugPrint('[SmartCry BLE] ✅ Tìm thấy Control Characteristic (${char.uuid})');
            }
          }
          break;
        }
      }

      if (_cryEventSub == null || !peripheral.isConnected) {
        throw StateError('Thiết bị chưa sẵn sàng gửi cảnh báo tiếng khóc.');
      }
      await _backgroundMonitoring.start();
      if (!peripheral.isConnected || _connectedDevice != peripheral) {
        await _backgroundMonitoring.stop();
        throw StateError('Thiết bị Bluetooth đã ngắt kết nối.');
      }
      _connectedIdentifier = device.id;
      _connections.add(device.id);

      debugPrint('[SmartCry BLE] 🎉 Kết nối hoàn tất! Sẵn sàng nhận cảnh báo.');
    } catch (e) {
      debugPrint('[SmartCry BLE] ❌ Lỗi kết nối: $e');
      await disconnect();
      rethrow;
    }
  }

  void _handleCryEvent(List<int> value, String bleId, int sessionId) {
    try {
      final jsonStr = utf8.decode(value);
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;

      debugPrint('[SmartCry BLE] 🔔 Nhận được CRY EVENT: $jsonStr');

      final receivedAt = DateTime.now();
      final seconds = (data['timestamp'] as num?)?.toInt();
      final clockIsValid = seconds != null &&
          seconds >= DateTime.utc(2024).millisecondsSinceEpoch ~/ 1000 &&
          seconds <= receivedAt.add(const Duration(minutes: 5))
                  .millisecondsSinceEpoch ~/ 1000;
      final eventId = data['event_id'] as String;
      final payload = BabyCryEventPayload(
        sourceEventId: clockIsValid
            ? '$bleId/$eventId'
            : '$bleId/$sessionId/$eventId',
        deviceIdentifier: bleId,
        deviceName: data['device_id'] as String?,
        isCry: data['is_cry'] as bool,
        reason: BabyCryReasonLabel.fromCode(data['reason'] as String),
        confidence: (data['confidence'] as num).toDouble(),
        occurredAt: clockIsValid
            ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000)
            : receivedAt,
      );

      _events.add(payload);
    } catch (e) {
      debugPrint('[SmartCry BLE] Lỗi parse cry event: $e');
    }
  }

  void _handleStatus(List<int> value) {
    try {
      final jsonStr = utf8.decode(value);
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      debugPrint(
        '[SmartCry BLE] 📊 Status: Pin ${data['battery_pct']}%, RSSI ${data['rssi']}dBm',
      );
    } catch (e) {
      debugPrint('[SmartCry BLE] Lỗi parse status: $e');
    }
  }

  @override
  Future<void> disconnect() async {
    final device = _connectedDevice;
    final connection = _deviceConnectionSub;
    final events = _cryEventSub;
    final status = _statusSub;
    _connectedDevice = null;
    _connectedIdentifier = null;
    _deviceConnectionSub = null;
    _cryEventSub = null;
    _statusSub = null;
    _controlChar = null;
    _connections.add(null);

    await connection?.cancel();
    await events?.cancel();
    await status?.cancel();
    if (device != null) {
      try {
        await _backgroundMonitoring.stop();
      } catch (e) {
        debugPrint('[SmartCry BLE] Lỗi dừng theo dõi nền: $e');
      }
      try {
        await device.disconnect();
        debugPrint('[SmartCry BLE] Đã ngắt kết nối');
      } catch (e) {
        debugPrint('[SmartCry BLE] Lỗi ngắt kết nối: $e');
      }
    }

  }

  @override
  Future<void> rebootDevice() async {
    if (_controlChar != null) {
      try {
        final payload = utf8.encode(jsonEncode({'cmd': 'reboot'}));
        await _controlChar!.write(payload, withoutResponse: false);
        debugPrint('[SmartCry BLE] 🚀 Đã gửi lệnh reboot xuống mạch ESP32!');
      } catch (e) {
        debugPrint('[SmartCry BLE] Gửi lệnh reboot xuống ESP32 lỗi: $e');
      }
    }
  }

  @override
  void dispose() {
    unawaited(disconnect().whenComplete(() {
      unawaited(_connections.close());
      unawaited(_events.close());
    }));
  }
}
