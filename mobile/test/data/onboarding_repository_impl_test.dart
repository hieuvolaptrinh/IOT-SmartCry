import 'package:flutter_test/flutter_test.dart';
import 'package:focus_up/data/local/pref/preference_service.dart';
import 'package:focus_up/data/repository/onboarding_repository_impl.dart';
import 'package:mocktail/mocktail.dart';

class _MockPreferenceService extends Mock implements PreferenceService {}

void main() {
  late _MockPreferenceService preferenceService;
  late OnboardingRepositoryImpl repository;

  setUp(() {
    preferenceService = _MockPreferenceService();
    repository = OnboardingRepositoryImpl(preferenceService);
  });

  test('returns false when onboarding has not been completed', () async {
    when(
      () => preferenceService.isOnboardingCompleted(),
    ).thenAnswer((_) async => false);

    expect(await repository.isCompleted(), isFalse);
  });

  test('returns true when onboarding has been completed', () async {
    when(
      () => preferenceService.isOnboardingCompleted(),
    ).thenAnswer((_) async => true);

    expect(await repository.isCompleted(), isTrue);
  });

  test('persists onboarding completion', () async {
    when(
      () => preferenceService.setOnboardingCompleted(),
    ).thenAnswer((_) async {});

    await repository.complete();

    verify(() => preferenceService.setOnboardingCompleted()).called(1);
  });

  test('forwards preference write failures', () async {
    when(
      () => preferenceService.setOnboardingCompleted(),
    ).thenThrow(StateError('write failed'));

    expect(repository.complete, throwsA(isA<StateError>()));
  });
}
