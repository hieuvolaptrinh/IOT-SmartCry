import 'package:esp32_setup/app_dependencies.dart';
import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/main.dart';
import 'package:esp32_setup/models/baby_cry_event_payload.dart';
import 'package:esp32_setup/models/baby_cry_reason.dart';
import 'package:esp32_setup/models/esp_device.dart';
import 'package:esp32_setup/ui/pages/home_page.dart';
import 'package:esp32_setup/ui/pages/monitoring_page.dart';
import 'package:esp32_setup/viewmodels/home_viewmodel.dart';
import 'package:esp32_setup/viewmodels/monitoring_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'test_support.dart';

Future<AppDependencies> _dependencies({
  FakeNotificationService? notifications,
  TestDeviceAdapter? adapter,
}) => AppDependencies.create(
  database: AppDatabase.memory(),
  adapter: adapter ?? TestDeviceAdapter(),
  notifications: notifications ?? FakeNotificationService(),
);

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('BabyCry hiển thị đủ bốn tab', (tester) async {
    final dependencies = await _dependencies();
    await tester.pumpWidget(BabyCryBootstrap(dependencies: dependencies));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('Trang chủ'), findsOneWidget);
    expect(find.text('Theo dõi'), findsOneWidget);
    expect(find.text('Trẻ'), findsOneWidget);
    expect(find.text('Cấu hình'), findsOneWidget);
    await _unmount(tester);
    await dependencies.dispose();
  });

  testWidgets('thêm hồ sơ trẻ và hiển thị trong danh sách', (tester) async {
    final dependencies = await _dependencies();
    await tester.pumpWidget(BabyCryBootstrap(dependencies: dependencies));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trẻ'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add_child')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('child_name')), 'Bé An');
    await tester.tap(find.byKey(const ValueKey('save_child')));
    await tester.pumpAndSettle();

    expect(find.text('Bé An'), findsOneWidget);
    final children = await tester.runAsync(
      () => dependencies.database.select(dependencies.database.children).get(),
    );
    expect(children!.single.name, 'Bé An');
    await tester.tap(find.text('Theo dõi bé này'));
    await tester.pumpAndSettle();
    expect(find.text('Đang theo dõi'), findsOneWidget);
    final selectedId = await tester.runAsync(
      () => dependencies.settings.watchSelectedChildId().first,
    );
    expect(selectedId, children.single.id);
    await _unmount(tester);
    await dependencies.dispose();
  });

  testWidgets('quét, kết nối và lưu thiết bị BLE', (tester) async {
    const device = EspDevice(id: 'BC:00:00:32:00:A1', name: 'SmartCry Test');
    final dependencies = await _dependencies(
      adapter: TestDeviceAdapter(discoveredDevices: [device]),
    );
    await tester.pumpWidget(BabyCryBootstrap(dependencies: dependencies));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cấu hình'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add_device')));
    await tester.pumpAndSettle();
    expect(find.text(device.name), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('connect_${device.id}')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('ble_connection_success')),
      120,
    );
    expect(
      find.byKey(const ValueKey('ble_connection_success')),
      findsOneWidget,
    );
    final devices = await tester.runAsync(
      () => dependencies.database.select(dependencies.database.devices).get(),
    );
    expect(devices!.single.bleIdentifier, device.id);

    await _unmount(tester);
    await dependencies.dispose();
  });

  testWidgets('không thấy thiết bị BLE thì hiển thị lỗi kết nối', (
    tester,
  ) async {
    final dependencies = await _dependencies();
    await tester.pumpWidget(BabyCryBootstrap(dependencies: dependencies));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Kết nối lại'));
    await tester.pumpAndSettle();

    expect(
      find.text('Không tìm thấy thiết bị SmartCry qua Bluetooth.'),
      findsOneWidget,
    );
    expect(dependencies.adapter.connectedIdentifier, isNull);
    await _unmount(tester);
    await dependencies.dispose();
  });

  testWidgets('Theo dõi mặc định hiện tất cả sự kiện trên màn hình hẹp', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final notifications = FakeNotificationService();
    final dependencies = await _dependencies(notifications: notifications);
    const device = EspDevice(id: 'BC:TEST:03', name: 'BabyCry Test', rssi: -40);
    await dependencies.devices.saveDevice(device: device);
    final unassigned = (await dependencies.events.addCry(
      BabyCryEventPayload(
        sourceEventId: 'widget-event',
        deviceIdentifier: device.id,
        isCry: true,
        reason: BabyCryReason.hungry,
        confidence: 0.91,
        occurredAt: DateTime.now(),
      ),
    ))!;
    final childId = await dependencies.children.save(
      name: 'Bé Nguyễn Hoàng Minh Anh có tên dài để kiểm tra bố cục',
    );
    await dependencies.settings.selectChild(childId);
    final assigned = (await dependencies.events.addCry(
      BabyCryEventPayload(
        sourceEventId: 'widget-event-assigned',
        deviceIdentifier: device.id,
        isCry: true,
        reason: BabyCryReason.lonelyScared,
        occurredAt: DateTime.now(),
      ),
    ))!;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => HomeViewModel(
              dependencies.children,
              dependencies.devices,
              dependencies.events,
              dependencies.adapter,
              dependencies.settings,
            ),
          ),
          ChangeNotifierProvider(
            create: (_) => MonitoringViewModel(
              dependencies.events,
              dependencies.settings,
              dependencies.adapter,
              dependencies.notifications,
              dependencies.children,
            ),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.5),
            ),
            child: child!,
          ),
          home: const Scaffold(body: MonitoringPage()),
        ),
      ),
    );
    await _settle(tester);
    final monitoring = find.byType(MonitoringPage);
    final scrollable = find
        .descendant(of: monitoring, matching: find.byType(Scrollable))
        .first;
    Finder filter(String label) => find.widgetWithText(ChoiceChip, label);
    await tester.scrollUntilVisible(
      filter('Tất cả'),
      200,
      scrollable: scrollable,
    );
    expect(tester.widget<ChoiceChip>(filter('Tất cả')).selected, isTrue);
    expect(find.byKey(ValueKey('event_${assigned.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('event_${unassigned.id}')), findsOneWidget);
    await tester.scrollUntilVisible(
      filter('Chưa gán').hitTestable(),
      120,
      scrollable: scrollable,
    );
    await tester.tap(filter('Chưa gán').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('event_${assigned.id}')), findsNothing);
    expect(find.byKey(ValueKey('event_${unassigned.id}')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
    await dependencies.dispose();
  });
}
