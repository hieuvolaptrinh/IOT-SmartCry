import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../models/baby_cry_event_payload.dart';
import '../models/baby_cry_reason.dart';
import '../models/esp_device.dart';
import 'baby_cry_device_adapter.dart';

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
  RealBabyCryDeviceAdapter({String? brokerUri, int? brokerPort});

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

  /// Yêu cầu quyền Bluetooth & Location runtime trên Android
  Future<bool> _requestPermissions() async {
    try {
      // flutter_blue_plus >= 1.31.0 tự xin quyền khi gọi turnOn hoặc startScan
      // Nhưng cần đảm bảo Bluetooth adapter đã bật
      if (await FlutterBluePlus.adapterState.first !=
          BluetoothAdapterState.on) {
        debugPrint('[SmartCry BLE] Đang bật Bluetooth...');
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
        return b.rssi.compareTo(a.rssi);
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
    if (!_validBleAddress.hasMatch(device.id)) {
      throw StateError(
        'Địa chỉ Bluetooth không hợp lệ: ${device.id}. '
        'Vui lòng quên thiết bị cũ và quét lại.',
      );
    }

    try {
      debugPrint('[SmartCry BLE] Đang kết nối ${device.name}...');

      _connectedDevice = BluetoothDevice.fromId(device.id);

      // Kết nối BLE
      await _connectedDevice!.connect(
        timeout: const Duration(seconds: 15),
        license: License.nonprofit,
      );

      debugPrint('[SmartCry BLE] ✅ Đã kết nối ${device.name}');

      // Lắng nghe trạng thái ngắt kết nối
      _deviceConnectionSub?.cancel();
      _deviceConnectionSub = _connectedDevice!.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          debugPrint('[SmartCry BLE] ⚠️ Thiết bị bị ngắt kết nối ngoài ý muốn!');
          _connectedIdentifier = null;
          _connections.add(null);
        }
      });

      // Discover services & characteristics
      final services = await _connectedDevice!.discoverServices();

      for (final service in services) {
        final serviceStr = service.uuid.str128.toLowerCase();
        if (serviceStr.contains('181a')) {
          debugPrint('[SmartCry BLE] ✅ Tìm thấy SmartCry GATT Service: ${service.uuid}');

          for (final char in service.characteristics) {
            final charStr = char.uuid.str128.toLowerCase();

            if (charStr.contains('2a6e')) {
              // Bật notification cho sự kiện khóc
              await char.setNotifyValue(true);
              _cryEventSub = char.onValueReceived.listen(_handleCryEvent);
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

      _connectedIdentifier = device.id;
      _connections.add(device.id);

      debugPrint('[SmartCry BLE] 🎉 Kết nối hoàn tất! Sẵn sàng nhận cảnh báo.');
    } catch (e) {
      debugPrint('[SmartCry BLE] ❌ Lỗi kết nối: $e');
      rethrow;
    }
  }

  void _handleCryEvent(List<int> value) {
    try {
      final jsonStr = utf8.decode(value);
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;

      debugPrint('[SmartCry BLE] 🔔 Nhận được CRY EVENT: $jsonStr');

      final payload = BabyCryEventPayload(
        sourceEventId: data['event_id'] as String,
        deviceIdentifier: data['device_id'] as String,
        isCry: data['is_cry'] as bool,
        reason: BabyCryReasonLabel.fromCode(data['reason'] as String),
        confidence: (data['confidence'] as num).toDouble(),
        occurredAt: DateTime.fromMillisecondsSinceEpoch(
          (data['timestamp'] as num).toInt() * 1000,
        ),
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
    await _deviceConnectionSub?.cancel();
    _deviceConnectionSub = null;
    await _cryEventSub?.cancel();
    await _statusSub?.cancel();
    _controlChar = null;

    if (_connectedDevice != null) {
      try {
        await _connectedDevice!.disconnect();
        debugPrint('[SmartCry BLE] Đã ngắt kết nối');
      } catch (e) {
        debugPrint('[SmartCry BLE] Lỗi ngắt kết nối: $e');
      }
    }

    _connectedDevice = null;
    _connectedIdentifier = null;

    _connections.add(null);
  }

  // ===========================================================================
  // WiFi PROVISIONING (không cần trong BLE Only mode)
  // ===========================================================================

  @override
  Future<String> provisionWifi({
    required String ssid,
    required String password,
  }) async {
    // BLE Only mode không cần WiFi provisioning
    throw UnsupportedError(
      'SmartCry đang chạy ở chế độ BLE Only, không cần cấu hình WiFi.\n'
      'Thiết bị kết nối trực tiếp qua Bluetooth.',
    );
  }

  // ===========================================================================
  // TEST / SIMULATE CRY & REMOTE CONTROL
  // ===========================================================================

  @override
  void simulateCry() {
    final deviceId = _connectedIdentifier ?? 'SmartCry-01';

    // Nếu đang kết nối với ESP32 qua BLE, gửi lệnh test_cry xuống mạch
    if (_controlChar != null) {
      try {
        final payload = utf8.encode(jsonEncode({'cmd': 'test_cry'}));
        _controlChar!.write(payload, withoutResponse: false);
        debugPrint('[SmartCry BLE] 🚀 Đã gửi lệnh test_cry xuống mạch ESP32!');
        return;
      } catch (e) {
        debugPrint('[SmartCry BLE] Gửi lệnh test_cry xuống ESP32 lỗi: $e');
      }
    }

    debugPrint('[SmartCry BLE] Giả lập sự kiện test cry cục bộ');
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
  Future<void> testSpeaker() async {
    if (_controlChar != null) {
      try {
        final payload = utf8.encode(jsonEncode({'cmd': 'test_speaker'}));
        await _controlChar!.write(payload, withoutResponse: false);
        debugPrint('[SmartCry BLE] 🔊 Đã gửi lệnh test_speaker xuống loa mạch ESP32!');
      } catch (e) {
        debugPrint('[SmartCry BLE] Gửi lệnh test_speaker xuống ESP32 lỗi: $e');
      }
    } else {
      debugPrint('[SmartCry BLE] Chưa kết nối Bluetooth để test loa mạch.');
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
    _cryEventSub?.cancel();
    _statusSub?.cancel();
    _connectedDevice?.disconnect();
    _connections.close();
    _events.close();
  }
}
