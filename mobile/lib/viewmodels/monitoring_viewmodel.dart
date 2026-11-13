import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/local/entities/child_local_entity.dart';
import '../data/local/entities/cry_event_local_entity.dart';
import '../data/repository/child_repository.dart';
import '../data/repository/event_repository.dart';
import '../data/repository/settings_repository.dart';
import '../models/baby_cry_event_payload.dart';
import '../models/baby_cry_reason.dart';
import '../services/baby_cry_device_adapter.dart';
import '../services/notification_service.dart';

enum EventFilter { all, unassigned, assigned }

class MonitoringViewModel extends ChangeNotifier {
  MonitoringViewModel(
    this._eventsRepository,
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
    _subscriptions.add(_adapter.events.listen(_handlePayload));
  }

  final EventRepository _eventsRepository;
  final SettingsRepository _settingsRepository;
  final BabyCryDeviceAdapter _adapter;
  final NotificationService _notificationService;
  final List<StreamSubscription<Object?>> _subscriptions = [];

  List<CryEventLocalEntity> events = const [];
  List<ChildLocalEntity> childrenList = const [];
  EventFilter filter = EventFilter.all;
  bool notificationsEnabled = false;
  String? permissionMessage;

  CryEventLocalEntity? latestEventFor(int? childId) =>
      events.where((event) => event.childId == childId).firstOrNull;
  List<CryEventLocalEntity> get filteredEvents => switch (filter) {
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

  Future<void> assign(CryEventLocalEntity event, int? childId) =>
      _eventsRepository.assign(event.id, childId);
  Future<void> markRead(CryEventLocalEntity event) =>
      _eventsRepository.markRead(event.id);

  Future<void> _handlePayload(BabyCryEventPayload payload) async {
    if (!payload.isCry) return;
    try {
      final event = await _eventsRepository.addCry(payload);
      if (event == null ||
          !await _settingsRepository.getNotificationsEnabled()) {
        return;
      }
      await _notificationService.showCryAlert(
        eventId: event.id,
        sourceName:
            childrenList
                .where((child) => child.id == event.childId)
                .firstOrNull
                ?.name ??
            event.deviceNameSnapshot,
        reason: BabyCryReasonLabel.fromCode(event.reason),
      );
    } catch (e) {
      debugPrint('[MonitoringVM] Lỗi lưu hoặc thông báo sự kiện: $e');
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
