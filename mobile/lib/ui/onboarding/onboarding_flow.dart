import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/repository/onboarding_repository.dart';
import '../../domain/usecases/onboarding/complete_onboarding_usecase.dart';
import '../../domain/usecases/onboarding/get_onboarding_status_usecase.dart';
import '../../viewmodel/onboarding/onboarding_cubit.dart';
import 'onboarding_page_view.dart';

/// Feature composition:
/// UseCase -> OnboardingCubit (ViewModel) -> OnboardingPageView (UI).
///
/// Cubit được tạo theo vòng đời route, không đặt global ở [main].
class OnboardingFlow extends StatelessWidget {
  const OnboardingFlow({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => OnboardingCubit(
        GetOnboardingStatusUseCase(context.read<OnboardingRepository>()),
        CompleteOnboardingUseCase(context.read<OnboardingRepository>()),
      )..load(),
      child: const OnboardingPageView(),
    );
  }
}
