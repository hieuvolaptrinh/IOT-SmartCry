import 'package:esp32_setup/app_dependencies.dart';
import 'package:esp32_setup/data/database/app_database.dart';
import 'package:esp32_setup/main.dart';
import 'package:esp32_setup/models/baby_cry_event_payload.dart';
import 'package:esp32_setup/models/baby_cry_reason.dart';
import 'package:esp32_setup/models/esp_device.dart';
import 'package:esp32_setup/services/mock_baby_cry_device_adapter.dart';
import 'package:esp32_setup/ui/pages/home_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support.dart';

Future<AppDependencies> _dependencies({
  FakeNotificationService? notifications,
}) => AppDependencies.create(
  database: AppDatabase.memory(),
  adapter: MockBabyCryDeviceAdapter(),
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
    expect(
      (await dependencies.database.select(dependencies.database.children).get())
          .single
          .name,
      'Bé An',
    );
    await _unmount(tester);
    await dependencies.dispose();
  });

  testWidgets('BLE và Wi-Fi nằm trong cùng luồng cấu hình', (tester) async {
    final dependencies = await _dependencies();
    await tester.pumpWidget(BabyCryBootstrap(dependencies: dependencies));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cấu hình'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add_device')));
    await tester.pumpAndSettle();
    expect(find.text('BabyCry Nursery'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('connect_BC:01:32:A1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('ssid_field')),
      'Home WiFi',
    );
    await tester.enterText(
      find.byKey(const ValueKey('password_field')),
      'secret123',
    );
    await tester.tap(find.byKey(const ValueKey('submit_wifi')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('provision_success')), findsOneWidget);
    expect(
      (await dependencies.database.select(dependencies.database.devices).get())
          .single
          .ssid,
      'Home WiFi',
    );
    await _unmount(tester);
    await dependencies.dispose();
  });

  testWidgets('tiếng khóc chưa gán hiển thị trong inbox', (tester) async {
    final notifications = FakeNotificationService();
    final dependencies = await _dependencies(notifications: notifications);
    const device = EspDevice(id: 'BC:TEST:03', name: 'BabyCry Test', rssi: -40);
    await dependencies.devices.saveProvisioned(
      device: device,
      ssid: 'Home',
      ip: '192.168.1.12',
    );
    await dependencies.events.addCry(
      BabyCryEventPayload(
        sourceEventId: 'widget-event',
        deviceIdentifier: device.id,
        isCry: true,
        reason: BabyCryReason.hungry,
        confidence: 0.91,
        occurredAt: DateTime.now(),
      ),
    );
    await tester.pumpWidget(BabyCryBootstrap(dependencies: dependencies));
    await _settle(tester);

    await tester.tap(find.text('Theo dõi'));
    await _settle(tester);
    expect(find.text('Đói'), findsOneWidget);
    expect(find.textContaining('Chưa gán'), findsWidgets);
    await _unmount(tester);
    await dependencies.dispose();
  });
}
