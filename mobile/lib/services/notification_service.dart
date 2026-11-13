import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/baby_cry_reason.dart';

abstract interface class NotificationService {
  Future<void> initialize({required void Function() onTap});
  Future<bool> requestPermission();
  Future<bool> hasPermission();
  Future<void> showCryAlert({
    required int eventId,
    required String sourceName,
    required BabyCryReason reason,
  });
}

class LocalNotificationService implements NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  @override
  Future<void> initialize({required void Function() onTap}) async {
    try {
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (_) => onTap(),
      );
      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchDetails?.notificationResponse?.payload == 'monitoring') {
        onTap();
      }
    } catch (_) {
      // Platform channels are intentionally unavailable in unit/widget tests.
    }
  }

  @override
  Future<bool> requestPermission() async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      final androidAllowed = await android?.requestNotificationsPermission();
      final iosAllowed = await ios?.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return androidAllowed ?? iosAllowed ?? true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> hasPermission() async {
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.areNotificationsEnabled() ?? true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> showCryAlert({
    required int eventId,
    required String sourceName,
    required BabyCryReason reason,
  }) async {
    final sound = switch (reason) {
      BabyCryReason.hungry => 'hungry',
      BabyCryReason.bellyPain => 'belly_pain',
      BabyCryReason.lonelyScared => 'lonely_scared',
      BabyCryReason.tiredDiscomfort => 'tired_discomfort',
      _ => null,
    };
    try {
      await _plugin.show(
        eventId.remainder(1 << 31),
        'BabyCry phát hiện tiếng khóc',
        '$sourceName · ${reason.label}',
        NotificationDetails(
          android: AndroidNotificationDetails(
            'babycry_cry_${sound ?? 'default'}',
            sound == null
                ? 'BabyCry · Cảnh báo tiếng khóc'
                : 'BabyCry · ${reason.label}',
            channelDescription: 'Cảnh báo tiếng khóc từ thiết bị BabyCry',
            importance: Importance.high,
            priority: Priority.high,
            sound: sound == null
                ? null
                : RawResourceAndroidNotificationSound(sound),
          ),
          iOS: DarwinNotificationDetails(
            presentSound: true,
            sound: sound == null ? null : '$sound.wav',
          ),
        ),
        payload: 'monitoring',
      );
    } catch (_) {
      // Keep event persistence working even when notifications are unavailable.
    }
  }
}

class AndroidBleMonitoringService {
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> start() async {
    await _android?.startForegroundService(
      1 << 30,
      'BabyCry đang theo dõi',
      'Đang lắng nghe cảnh báo Bluetooth từ SmartCry',
      notificationDetails: const AndroidNotificationDetails(
        'babycry_ble_monitoring',
        'Theo dõi thiết bị BabyCry',
        icon: '@mipmap/ic_launcher',
        importance: Importance.low,
        priority: Priority.low,
        playSound: false,
      ),
      payload: 'monitoring',
      startType: AndroidServiceStartType.startNotSticky,
      foregroundServiceTypes: {
        AndroidServiceForegroundType.foregroundServiceTypeConnectedDevice,
      },
    );
  }

  Future<void> stop() async => await _android?.stopForegroundService();
}
