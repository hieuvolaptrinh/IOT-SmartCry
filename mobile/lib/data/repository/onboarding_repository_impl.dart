import '../../domain/repository/onboarding_repository.dart';
import '../local/pref/preference_service.dart';

class OnboardingRepositoryImpl implements OnboardingRepository {
  const OnboardingRepositoryImpl(this._preferenceService);

  final PreferenceService _preferenceService;

  @override
  Future<bool> isCompleted() {
    return _preferenceService.isOnboardingCompleted();
  }

  @override
  Future<void> complete() {
    return _preferenceService.setOnboardingCompleted();
  }
}
