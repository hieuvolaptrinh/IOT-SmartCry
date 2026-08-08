import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/usecases/onboarding/complete_onboarding_usecase.dart';
import '../../domain/usecases/onboarding/get_onboarding_status_usecase.dart';
import 'onboarding_state.dart';

class OnboardingCubit extends Cubit<OnboardingState> {
  OnboardingCubit(this._getStatus, this._completeOnboarding)
    : super(const OnboardingState());

  final GetOnboardingStatusUseCase _getStatus;
  final CompleteOnboardingUseCase _completeOnboarding;

  bool _isLoading = false;
  bool _isCompleting = false;

  Future<void> load() async {
    if (_isLoading || state.hasLoaded) return;
    _isLoading = true;
    emit(const OnboardingState(status: OnboardingStatus.loading));

    try {
      final completed = await _getStatus();
      emit(
        OnboardingState(
          status: completed
              ? OnboardingStatus.completed
              : OnboardingStatus.ready,
          hasLoaded: true,
        ),
      );
    } catch (error) {
      emit(
        OnboardingState(
          status: OnboardingStatus.failure,
          errorMessage: _friendlyMessage(error),
        ),
      );
    } finally {
      _isLoading = false;
    }
  }

  void changePage(int index) {
    if (!state.hasLoaded ||
        state.status == OnboardingStatus.saving ||
        state.status == OnboardingStatus.completed) {
      return;
    }

    final safeIndex = index.clamp(0, 2);
    emit(
      OnboardingState(
        status: OnboardingStatus.ready,
        pageIndex: safeIndex,
        hasLoaded: true,
      ),
    );
  }

  Future<void> complete() async {
    if (!state.hasLoaded ||
        _isCompleting ||
        state.status == OnboardingStatus.completed) {
      return;
    }

    _isCompleting = true;
    final currentPage = state.pageIndex;
    emit(
      OnboardingState(
        status: OnboardingStatus.saving,
        pageIndex: currentPage,
        hasLoaded: true,
      ),
    );

    try {
      await _completeOnboarding();
      emit(
        OnboardingState(
          status: OnboardingStatus.completed,
          pageIndex: currentPage,
          hasLoaded: true,
        ),
      );
    } catch (error) {
      emit(
        OnboardingState(
          status: OnboardingStatus.failure,
          pageIndex: currentPage,
          hasLoaded: true,
          errorMessage: _friendlyMessage(error),
        ),
      );
    } finally {
      _isCompleting = false;
    }
  }

  String _friendlyMessage(Object error) {
    return error.toString().replaceFirst(
      RegExp(r'^(Exception|StateError|Bad state):\s*'),
      '',
    );
  }
}
