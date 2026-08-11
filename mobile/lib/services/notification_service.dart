import 'package:flutter_local_notifications/flutter_local_notifications.dart';

abstract interface class NotificationService {
  Future<void> initialize({required void Function() onTap});
  Future<bool> requestPermission();
  Future<bool> hasPermission();
  Future<void> showCryAlert({
    required String deviceName,
    required String reason,
    required double confidence,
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
    required String deviceName,
    required String reason,
    required double confidence,
  }) async {
    try {
      await _plugin.show(
        DateTime.now().millisecondsSinceEpoch.remainder(1 << 31),
        'BabyCry phát hiện trẻ đang khóc',
        '$deviceName: $reason • ${(confidence * 100).round()}% tin cậy',
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'babycry_alerts',
            'Cảnh báo BabyCry',
            channelDescription: 'Thông báo khi BabyCry phát hiện tiếng khóc',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        payload: 'monitoring',
      );
    } catch (_) {
      // Keep event persistence working even when notifications are unavailable.
    }
  }
}
