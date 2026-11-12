import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';
import '../data/repository/child_repository.dart';
import '../data/repository/device_repository.dart';
import '../data/repository/event_repository.dart';
import '../models/esp_device.dart';
import '../services/baby_cry_device_adapter.dart';

class HomeViewModel extends ChangeNotifier {
  HomeViewModel(
    ChildRepository children,
    DeviceRepository devices,
    EventRepository events,
    this._adapter,
  ) {
    _subscriptions.add(
      children.watchAll().listen((value) {
        childrenList = value;
        childCount = value.length;
        if (selectedChildId == null && value.isNotEmpty) {
          selectedChildId = value.first.id;
        } else if (value.every((c) => c.id != selectedChildId)) {
          selectedChildId = value.isNotEmpty ? value.first.id : null;
        }
        notifyListeners();
      }),
    );
    _subscriptions.add(
      devices.watchAll().listen((value) {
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
  final List<StreamSubscription<Object?>> _subscriptions = [];
  int childCount = 0;
  List<ChildrenData> childrenList = const [];
  int? selectedChildId;
  List<Device> savedDevices = const [];
  List<CryEvent> cryEvents = const [];

  ChildrenData? get selectedChild =>
      childrenList.where((c) => c.id == selectedChildId).firstOrNull ??
      childrenList.firstOrNull;

  void selectChild(int? id) {
    selectedChildId = id;
    notifyListeners();
  }

  String childName(int? id) =>
      childrenList.where((c) => c.id == id).firstOrNull?.name ?? 'Chưa gán';

  int get deviceCount => savedDevices.length;
  int get unreadCount => cryEvents.where((event) => !event.isRead).length;
  int get unassignedCount =>
      cryEvents.where((event) => event.childId == null).length;
  CryEvent? get latestEvent => cryEvents.firstOrNull;
  bool get isConnected => _adapter.connectedIdentifier != null;
  Device? get connectedDevice {
    final connectedId = _adapter.connectedIdentifier;
    if (connectedId == null) return null;
    return savedDevices
        .where((device) => device.bleIdentifier == connectedId)
        .firstOrNull ??
        savedDevices.firstOrNull;
  }

  Future<void> toggleConnection() async {
    if (isConnected) {
      await _adapter.disconnect();
    } else {
      try {
        final scanned = await _adapter.scan();
        final savedBleIds = savedDevices.map((d) => d.bleIdentifier).toSet();
        final target = scanned.where((d) => savedBleIds.contains(d.id)).firstOrNull ??
            scanned.where((d) => d.isCompatible).firstOrNull ??
            (savedDevices.isNotEmpty
                ? EspDevice(
                    id: savedDevices.first.bleIdentifier,
                    name: savedDevices.first.displayName,
                    rssi: -50,
                  )
                : const EspDevice(
                    id: 'BC:01:32:A1',
                    name: 'CrySense',
                    rssi: -50,
                  ));
        await _adapter.connect(target);
      } catch (_) {
        // Ignored in preview
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
