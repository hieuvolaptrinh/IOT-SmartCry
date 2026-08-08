import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/local/pref/preference_service.dart';
import '../../data/repository/onboarding_repository_impl.dart';
import '../../domain/repository/onboarding_repository.dart';

class OnboardingDependencies extends StatelessWidget {
  const OnboardingDependencies({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider<OnboardingRepository>(
      create: (context) =>
          OnboardingRepositoryImpl(context.read<PreferenceService>()),
      child: child,
    );
  }
}
