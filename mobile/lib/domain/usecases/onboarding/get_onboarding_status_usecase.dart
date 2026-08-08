import '../../repository/onboarding_repository.dart';

class GetOnboardingStatusUseCase {
  const GetOnboardingStatusUseCase(this._repository);

  final OnboardingRepository _repository;

  Future<bool> call() {
    return _repository.isCompleted();
  }
}
