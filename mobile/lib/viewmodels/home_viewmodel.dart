import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';
import '../data/repository/child_repository.dart';
import '../data/repository/device_repository.dart';
import '../data/repository/event_repository.dart';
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
        childCount = value.length;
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
  List<Device> savedDevices = const [];
  List<CryEvent> cryEvents = const [];

  int get deviceCount => savedDevices.length;
  int get unreadCount => cryEvents.where((event) => !event.isRead).length;
  int get unassignedCount =>
      cryEvents.where((event) => event.childId == null).length;
  CryEvent? get latestEvent => cryEvents.firstOrNull;
  bool get isConnected => _adapter.connectedIdentifier != null;
  Device? get connectedDevice => savedDevices
      .where((device) => device.bleIdentifier == _adapter.connectedIdentifier)
      .firstOrNull;

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
