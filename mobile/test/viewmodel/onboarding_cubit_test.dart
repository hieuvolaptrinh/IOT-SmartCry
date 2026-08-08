import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/domain/usecases/onboarding/complete_onboarding_usecase.dart';
import 'package:focus_up/domain/usecases/onboarding/get_onboarding_status_usecase.dart';
import 'package:focus_up/viewmodel/onboarding/onboarding_cubit.dart';
import 'package:focus_up/viewmodel/onboarding/onboarding_state.dart';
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
  });

  tearDown(() => cubit.close());

  test('loads an incomplete onboarding as ready', () async {
    when(() => getStatus()).thenAnswer((_) async => false);

    await cubit.load();

    expect(
      cubit.state,
      const OnboardingState(status: OnboardingStatus.ready, hasLoaded: true),
    );
  });

  test('loads a completed onboarding as completed', () async {
    when(() => getStatus()).thenAnswer((_) async => true);

    await cubit.load();

    expect(cubit.state.status, OnboardingStatus.completed);
    expect(cubit.state.hasLoaded, isTrue);
  });

  test('updates page and clamps it to the slide range', () async {
    when(() => getStatus()).thenAnswer((_) async => false);
    await cubit.load();

    cubit.changePage(1);
    expect(cubit.state.pageIndex, 1);

    cubit.changePage(8);
    expect(cubit.state.pageIndex, 2);
  });

  test('emits saving then completed', () async {
    when(() => getStatus()).thenAnswer((_) async => false);
    when(() => completeOnboarding()).thenAnswer((_) async {});
    await cubit.load();

    final expectation = expectLater(
      cubit.stream,
      emitsInOrder([
        const OnboardingState(status: OnboardingStatus.saving, hasLoaded: true),
        const OnboardingState(
          status: OnboardingStatus.completed,
          hasLoaded: true,
        ),
      ]),
    );

    await cubit.complete();
    await expectation;
  });

  test('keeps the current page and exposes a friendly save error', () async {
    when(() => getStatus()).thenAnswer((_) async => false);
    when(
      () => completeOnboarding(),
    ).thenThrow(StateError('Preference unavailable'));
    await cubit.load();
    cubit.changePage(2);

    await cubit.complete();

    expect(cubit.state.status, OnboardingStatus.failure);
    expect(cubit.state.hasLoaded, isTrue);
    expect(cubit.state.pageIndex, 2);
    expect(cubit.state.errorMessage, 'Preference unavailable');
  });

  test('ignores duplicate completion while saving', () async {
    final completer = Completer<void>();
    when(() => getStatus()).thenAnswer((_) async => false);
    when(() => completeOnboarding()).thenAnswer((_) => completer.future);
    await cubit.load();

    final first = cubit.complete();
    await Future<void>.delayed(Duration.zero);
    await cubit.complete();
    completer.complete();
    await first;

    verify(() => completeOnboarding()).called(1);
  });

  test('reports load failure and can retry', () async {
    var attempts = 0;
    when(() => getStatus()).thenAnswer((_) async {
      attempts++;
      if (attempts == 1) throw StateError('read failed');
      return false;
    });

    await cubit.load();
    expect(cubit.state.status, OnboardingStatus.failure);
    expect(cubit.state.hasLoaded, isFalse);

    await cubit.load();
    expect(cubit.state.status, OnboardingStatus.ready);
    expect(attempts, 2);
  });
}
