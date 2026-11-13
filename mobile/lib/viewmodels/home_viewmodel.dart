import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/local/entities/child_local_entity.dart';
import '../data/local/entities/cry_event_local_entity.dart';
import '../data/local/entities/device_local_entity.dart';
import '../data/repository/child_repository.dart';
import '../data/repository/device_repository.dart';
import '../data/repository/event_repository.dart';
import '../data/repository/settings_repository.dart';
import '../models/esp_device.dart';
import '../services/baby_cry_device_adapter.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel(
    ChildRepository children,
    this._devices,
    EventRepository events,
    this._adapter,
    this._settings,
  ) {
    _subscriptions.add(
      children.watchAll().listen((value) {
        childrenList = value;
        childCount = value.length;
        notifyListeners();
      }),
    );
    _subscriptions.add(
      _settings.watchSelectedChildId().listen((id) {
        selectedChildId = id;
        notifyListeners();
      }),
    );
    _subscriptions.add(
      _devices.watchAll().listen((value) {
        savedDevices = value;
        notifyListeners();
      }),
    );
    _subscriptions.add(
      events.watchAll().listen((value) {
        cryEvents = value;
        notifyListeners();
      }),
    );
    _subscriptions.add(
      _adapter.connectionChanges.listen((_) => notifyListeners()),
    );
  }

  final BabyCryDeviceAdapter _adapter;
  final DeviceRepository _devices;
  final SettingsRepository _settings;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  int childCount = 0;
  List<ChildLocalEntity> childrenList = const [];
  int? selectedChildId;
  List<DeviceLocalEntity> savedDevices = const [];
  List<CryEventLocalEntity> cryEvents = const [];
  bool isConnecting = false;
  String? connectionError;

  ChildLocalEntity? get selectedChild =>
      childrenList.where((c) => c.id == selectedChildId).firstOrNull;

  Future<void> selectChild(int? id) => _settings.selectChild(id);

  String childName(int? id) =>
      childrenList.where((c) => c.id == id).firstOrNull?.name ?? 'Chưa gán';

  int get deviceCount => savedDevices.length;
  int get unreadCount => cryEvents.where((event) => !event.isRead).length;
  int get unassignedCount =>
      cryEvents.where((event) => event.childId == null).length;
  CryEventLocalEntity? get latestEvent =>
      cryEvents.where((event) => event.childId == selectedChildId).firstOrNull;
  bool get isConnected => _adapter.connectedIdentifier != null;
  DeviceLocalEntity? get connectedDevice {
    final connectedId = _adapter.connectedIdentifier;
    if (connectedId == null) return null;
    return savedDevices
        .where((device) => device.bleIdentifier == connectedId)
        .firstOrNull;
  }

  Future<void> toggleConnection() async {
    if (isConnecting) return;
    connectionError = null;
    if (isConnected) {
      await _adapter.disconnect();
      notifyListeners();
      return;
    }

    isConnecting = true;
    notifyListeners();
    try {
      final scanned = (await _adapter.scan()).where((d) => d.isCompatible);
      final savedBleIds = savedDevices.map((d) => d.bleIdentifier).toSet();
      final saved = savedDevices.firstOrNull;
      final target =
          scanned.where((d) => savedBleIds.contains(d.id)).firstOrNull ??
          scanned.firstOrNull ??
          (saved == null
              ? null
              : EspDevice(id: saved.bleIdentifier, name: saved.originalName));
      if (target == null) {
        connectionError = 'Không tìm thấy thiết bị SmartCry qua Bluetooth.';
      } else {
        await _adapter.connect(target);
        await _devices.saveDevice(device: target);
      }
    } catch (_) {
      connectionError =
          'Không thể kết nối SmartCry. Hãy kiểm tra Bluetooth và thử lại.';
    } finally {
      isConnecting = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
