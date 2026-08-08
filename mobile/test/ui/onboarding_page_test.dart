import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/core/theme/app_theme.dart';
import 'package:focus_up/domain/usecases/onboarding/complete_onboarding_usecase.dart';
import 'package:focus_up/domain/usecases/onboarding/get_onboarding_status_usecase.dart';
import 'package:focus_up/routes/routes.dart';
import 'package:focus_up/ui/onboarding/onboarding_page_view.dart';
import 'package:focus_up/viewmodel/onboarding/onboarding_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockGetStatusUseCase extends Mock
    implements GetOnboardingStatusUseCase {}

class _MockCompleteUseCase extends Mock implements CompleteOnboardingUseCase {}

void main() {
  late _MockGetStatusUseCase getStatus;
  late _MockCompleteUseCase completeOnboarding;
  late OnboardingCubit cubit;

  setUp(() {
    getStatus = _MockGetStatusUseCase();
    completeOnboarding = _MockCompleteUseCase();
    cubit = OnboardingCubit(getStatus, completeOnboarding);
    when(() => getStatus()).thenAnswer((_) async => false);
    when(() => completeOnboarding()).thenAnswer((_) async {});
  });

  tearDown(() => cubit.close());

  Widget app({ThemeMode themeMode = ThemeMode.light}) {
    return BlocProvider.value(
      value: cubit,
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        home: const OnboardingPageView(),
        routes: {
          Routes.main: (_) =>
              const Scaffold(body: Center(child: Text('MAIN_PAGE'))),
        },
      ),
    );
  }

  Future<void> pumpReady(
    WidgetTester tester, {
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    await tester.pumpWidget(app(themeMode: themeMode));
    await cubit.load();
    await tester.pumpAndSettle();
  }

  testWidgets('shows all three pages through Next', (tester) async {
    await pumpReady(tester);

    expect(find.text('Focus on what matters'), findsOneWidget);
    expect(
      find.byKey(const Key('asset/images/onboarding_focus.png')),
      findsOneWidget,
    );

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Build consistency'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('See your progress'), findsOneWidget);
    expect(find.text('Get started'), findsOneWidget);
  });

  testWidgets('supports swipe and updates the indicator semantics', (
    tester,
  ) async {
    await pumpReady(tester);

    await tester.drag(
      find.byKey(const Key('onboarding_page_view')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();

    expect(find.text('Build consistency'), findsOneWidget);
    expect(find.bySemanticsLabel('Page 2 of 3'), findsOneWidget);
  });

  testWidgets('Skip saves and navigates directly to Main', (tester) async {
    await pumpReady(tester);

    await tester.tap(find.byKey(const Key('onboarding_skip')));
    await tester.pumpAndSettle();

    verify(() => completeOnboarding()).called(1);
    expect(find.text('MAIN_PAGE'), findsOneWidget);
  });

  testWidgets('Get started saves and navigates to Main', (tester) async {
    await pumpReady(tester);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();

    verify(() => completeOnboarding()).called(1);
    expect(find.text('MAIN_PAGE'), findsOneWidget);
  });

  testWidgets('disables repeated actions while saving', (tester) async {
    final completer = Completer<void>();
    when(() => completeOnboarding()).thenAnswer((_) => completer.future);
    await pumpReady(tester);

    await tester.tap(find.byKey(const Key('onboarding_skip')));
    await tester.pump();

    final skip = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Skip'),
    );
    expect(skip.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete();
    await tester.pumpAndSettle();
    verify(() => completeOnboarding()).called(1);
  });

  testWidgets('keeps the page and offers retry after a save error', (
    tester,
  ) async {
    var attempts = 0;
    when(() => completeOnboarding()).thenAnswer((_) async {
      attempts++;
      if (attempts == 1) throw StateError('Could not save your choice.');
    });
    await pumpReady(tester);

    await tester.tap(find.byKey(const Key('onboarding_skip')));
    await tester.pumpAndSettle();

    expect(find.text('Focus on what matters'), findsOneWidget);
    expect(find.text('Could not save your choice.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('MAIN_PAGE'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets('completed preference bypasses onboarding', (tester) async {
    when(() => getStatus()).thenAnswer((_) async => true);

    await tester.pumpWidget(app());
    await cubit.load();
    await tester.pumpAndSettle();

    expect(find.text('MAIN_PAGE'), findsOneWidget);
    expect(find.text('Focus on what matters'), findsNothing);
  });

  testWidgets('renders without overflow at 320x568', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);

    await pumpReady(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Focus on what matters'), findsOneWidget);
  });

  testWidgets('renders the onboarding in dark theme', (tester) async {
    await pumpReady(tester, themeMode: ThemeMode.dark);

    expect(tester.takeException(), isNull);
    expect(find.text('Focus on what matters'), findsOneWidget);
  });
}
