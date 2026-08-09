import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:esp32_setup/main.dart';

void main() {
  testWidgets('ESP32 Setup hiển thị đủ ba tab', (tester) async {
    await tester.pumpWidget(const Esp32SetupBootstrap());
    await tester.pumpAndSettle();

    expect(find.text('ESP32 Setup'), findsOneWidget);
    expect(find.text('Trang chủ'), findsOneWidget);
    expect(find.text('Thiết bị'), findsOneWidget);
    expect(find.text('Cấu hình'), findsOneWidget);
    expect(find.text('Chế độ giao diện mẫu'), findsOneWidget);
  });

  testWidgets('luồng mô phỏng quét, kết nối và cấu hình Wi-Fi', (tester) async {
    await tester.pumpWidget(const Esp32SetupBootstrap());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    expect(find.text('ESP32-Setup-01'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('connect_D4:8A:FC:01:32:A1')));
    await tester.pumpAndSettle();
    expect(find.text('ESP32-Setup-01'), findsWidgets);

    await tester.tap(find.text('Cấu hình'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('ssid_field')), 'Office WiFi');
    await tester.enterText(find.byKey(const ValueKey('password_field')), 'secret123');
    await tester.tap(find.byKey(const ValueKey('submit_wifi')));
    await tester.pumpAndSettle();
    expect(find.text('Cấu hình thành công'), findsOneWidget);
  });

  testWidgets('SSID trống không gửi được', (tester) async {
    await tester.pumpWidget(const Esp32SetupBootstrap());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connect_D4:8A:FC:01:32:A1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cấu hình'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('submit_wifi')));
    await tester.pump();
    expect(find.text('Tên Wi-Fi không được để trống.'), findsOneWidget);
  });

  testWidgets('SSID demo-fail hiển thị lỗi mô phỏng', (tester) async {
    await tester.pumpWidget(const Esp32SetupBootstrap());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thiết bị'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('connect_D4:8A:FC:01:32:A1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cấu hình'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('ssid_field')), 'demo-fail');
    await tester.tap(find.byKey(const ValueKey('submit_wifi')));
    await tester.pumpAndSettle();
    expect(find.text('Cấu hình thất bại'), findsOneWidget);
  });
}
