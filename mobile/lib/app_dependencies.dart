import 'data/database/app_database.dart';
import 'data/repository/child_repository.dart';
import 'data/repository/device_repository.dart';
import 'data/repository/event_repository.dart';
import 'data/repository/settings_repository.dart';
import 'services/baby_cry_device_adapter.dart';
import 'services/real_baby_cry_device_adapter.dart';
import 'services/notification_service.dart';
import 'viewmodels/navigation_viewmodel.dart';

class AppDependencies {
  AppDependencies._({
    required this.database,
    required this.children,
    required this.devices,
    required this.events,
    required this.settings,
    required this.adapter,
    required this.notifications,
    required this.navigation,
  });

  final AppDatabase database;
  final ChildRepository children;
  final DeviceRepository devices;
  final EventRepository events;
  final SettingsRepository settings;
  final BabyCryDeviceAdapter adapter;
  final NotificationService notifications;
  final NavigationViewModel navigation;

  static Future<AppDependencies> create({
    AppDatabase? database,
    BabyCryDeviceAdapter? adapter,
    NotificationService? notifications,
  }) async {
    final db = database ?? AppDatabase();
    final childRepository = ChildRepository(db);
    final deviceRepository = DeviceRepository(db);
    final navigation = NavigationViewModel();
    final notificationService = notifications ?? LocalNotificationService();
    await notificationService.initialize(onTap: () => navigation.goTo(1));
    return AppDependencies._(
      database: db,
      children: childRepository,
      devices: deviceRepository,
      events: EventRepository(db, deviceRepository),
      settings: SettingsRepository(db),
      adapter: adapter ?? RealBabyCryDeviceAdapter(),
      notifications: notificationService,
      navigation: navigation,
    );
  }

  Future<void> dispose() async {
    adapter.dispose();
    navigation.dispose();
    await database.close();
  }
}
