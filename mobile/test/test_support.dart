import 'package:esp32_setup/services/notification_service.dart';

class FakeNotificationService implements NotificationService {
  bool permissionGranted = true;
  int shownCount = 0;
  void Function()? onTap;

  @override
  Future<void> initialize({required void Function() onTap}) async {
    this.onTap = onTap;
  }

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> showCryAlert({
    required String deviceName,
    required String reason,
    required double confidence,
  }) async {
    shownCount++;
  }
}
