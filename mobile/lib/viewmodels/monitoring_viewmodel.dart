import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/database/app_database.dart';
import '../data/repository/child_repository.dart';
import '../data/repository/device_repository.dart';
import '../data/repository/event_repository.dart';
import '../data/repository/settings_repository.dart';
import '../models/baby_cry_event_payload.dart';
import '../models/baby_cry_reason.dart';
import '../services/baby_cry_device_adapter.dart';
import '../services/notification_service.dart';

enum EventFilter { unassigned, all, assigned }

class MonitoringViewModel extends ChangeNotifier {
  MonitoringViewModel(
    this._eventsRepository,
    this._devicesRepository,
    this._settingsRepository,
    this._adapter,
    this._notificationService,
    ChildRepository children,
  ) {
    _subscriptions.add(
      _eventsRepository.watchAll().listen((value) {
        events = value;
        notifyListeners();
      }),
    );
    _subscriptions.add(
      children.watchAll().listen((value) {
        childrenList = value;
        notifyListeners();
      }),
    );
    _subscriptions.add(
      _settingsRepository.watchNotificationsEnabled().listen((value) {
        notificationsEnabled = value;
        notifyListeners();
      }),
    );
    _subscriptions.add(
      _adapter.connectionChanges.listen((_) => notifyListeners()),
    );
    _subscriptions.add(_adapter.events.listen(_handlePayload));
  }

  final EventRepository _eventsRepository;
  final DeviceRepository _devicesRepository;
  final SettingsRepository _settingsRepository;
  final BabyCryDeviceAdapter _adapter;
  final NotificationService _notificationService;
  final List<StreamSubscription<Object?>> _subscriptions = [];

  List<CryEvent> events = const [];
  List<ChildrenData> childrenList = const [];
  EventFilter filter = EventFilter.unassigned;
  BabyCryEventPayload? livePayload;
  bool notificationsEnabled = false;
  String? permissionMessage;

  bool get isConnected => _adapter.connectedIdentifier != null;
  List<CryEvent> get filteredEvents => switch (filter) {
    EventFilter.unassigned =>
      events.where((event) => event.childId == null).toList(),
    EventFilter.assigned =>
      events.where((event) => event.childId != null).toList(),
    EventFilter.all => events,
  };

  String childName(int? id) => id == null
      ? 'Chưa gán'
      : childrenList.where((child) => child.id == id).firstOrNull?.name ??
            'Hồ sơ đã xóa';

  void setFilter(EventFilter value) {
    filter = value;
    notifyListeners();
  }

  Future<void> toggleNotifications(bool enabled) async {
    permissionMessage = null;
    if (enabled) {
      final allowed = await _notificationService.requestPermission();
      if (!allowed) {
        permissionMessage = 'Hệ thống chưa cấp quyền thông báo cho BabyCry.';
        await _settingsRepository.setNotificationsEnabled(false);
        notifyListeners();
        return;
      }
    }
    await _settingsRepository.setNotificationsEnabled(enabled);
  }

  void simulateCry() => _adapter.simulateCry();
  Future<void> testSpeaker() => _adapter.testSpeaker();
  Future<void> assign(CryEvent event, int? childId) =>
      _eventsRepository.assign(event.id, childId);
  Future<void> markRead(CryEvent event) => _eventsRepository.markRead(event.id);

  Future<void> _handlePayload(BabyCryEventPayload payload) async {
    livePayload = payload;
    notifyListeners();
    if (!payload.isCry) return;
    final inserted = await _eventsRepository.addCry(payload);
    debugPrint('[MonitoringVM] Sự kiện tiếng khóc được lưu vào DB: $inserted');
    if (!inserted || !notificationsEnabled) return;

    final device = await _devicesRepository.findByIdentifier(
      payload.deviceIdentifier,
    );
    try {
      await _notificationService.showCryAlert(
        deviceName: device?.displayName ?? payload.deviceIdentifier,
        reason: (payload.reason ?? BabyCryReason.other).label,
        confidence: payload.confidence,
      );
    } catch (e) {
      debugPrint('[MonitoringVM] Lỗi hiển thị thông báo: $e');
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
