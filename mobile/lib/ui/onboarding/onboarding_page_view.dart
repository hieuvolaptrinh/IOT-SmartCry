import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/constant/app_colors.dart';
import '../../core/constant/app_size.dart';
import '../../routes/routes.dart';
import '../../viewmodel/onboarding/onboarding_cubit.dart';
import '../../viewmodel/onboarding/onboarding_state.dart';
import '../shared/app_background.dart';
import '../shared/primary_button.dart';
import 'onboarding_page.dart';

class OnboardingPageView extends StatelessWidget {
  const OnboardingPageView({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OnboardingCubit, OnboardingState>(
      listenWhen: (previous, current) =>
          previous.status != current.status ||
          previous.errorMessage != current.errorMessage,
      listener: (context, state) {
        if (state.status == OnboardingStatus.completed) {
          Navigator.of(context).pushReplacementNamed(Routes.main);
          return;
        }

        if (state.status == OnboardingStatus.failure &&
            state.hasLoaded &&
            state.errorMessage != null) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                action: SnackBarAction(
                  label: 'Retry',
                  onPressed: context.read<OnboardingCubit>().complete,
                ),
              ),
            );
        }
      },
      builder: (context, state) {
        if (state.status == OnboardingStatus.loading ||
            state.status == OnboardingStatus.completed) {
          return const _OnboardingLoadingView();
        }

        if (state.status == OnboardingStatus.failure && !state.hasLoaded) {
          return _OnboardingLoadErrorView(
            message:
                state.errorMessage ?? 'We could not load your preferences.',
            onRetry: context.read<OnboardingCubit>().load,
          );
        }

        return const OnboardingPage();
      },
    );
  }
}

class _OnboardingLoadingView extends StatelessWidget {
  const _OnboardingLoadingView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _OnboardingLoadErrorView extends StatelessWidget {
  const _OnboardingLoadErrorView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSize.contentMaxWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSize.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 52,
                    color: colors.primary,
                  ),
                  const SizedBox(height: AppSize.lg),
                  Text(
                    'Something went wrong',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: AppSize.sm),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSize.xl),
                  PrimaryButton(text: 'Try again', onPressed: onRetry),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
