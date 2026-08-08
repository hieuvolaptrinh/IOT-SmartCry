import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/core/theme/app_theme.dart';
import 'package:focus_up/routes/routes.dart';
import 'package:focus_up/ui/main/main_page.dart';

void main() {
  Widget app() {
    return MaterialApp(
      theme: AppTheme.lightTheme,
      home: const MainPage(),
      routes: {
        Routes.login: (_) =>
            const Scaffold(body: Center(child: Text('LOGIN_PAGE'))),
      },
    );
  }

  testWidgets('main shell exposes FocusUp tabs without legacy content', (
    tester,
  ) async {
    await tester.pumpWidget(app());

    expect(find.text('Ready to focus?'), findsOneWidget);
    expect(find.text('Lá số'), findsNothing);

    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('No focus tasks yet'), findsOneWidget);

    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('Your progress will appear here'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Guest mode'), findsOneWidget);
  });

  testWidgets('profile sign-in action opens the login route', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN_PAGE'), findsOneWidget);
  });
}
