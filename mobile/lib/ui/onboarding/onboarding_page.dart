import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/constant/app_colors.dart';
import '../../core/constant/app_size.dart';
import '../../viewmodel/onboarding/onboarding_cubit.dart';
import '../../viewmodel/onboarding/onboarding_state.dart';
import '../shared/app_background.dart';
import '../shared/app_logo.dart';
import '../shared/primary_button.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const _slides = [
    _OnboardingSlide(
      title: 'Focus on what matters',
      description:
          'Start a focused session, remove distractions, and give one task your full attention.',
      assetPath: 'asset/images/onboarding_focus.png',
    ),
    _OnboardingSlide(
      title: 'Build consistency',
      description:
          'Set a daily rhythm, protect your streak, and turn small sessions into a lasting habit.',
      assetPath: 'asset/images/onboarding_consistency.png',
    ),
    _OnboardingSlide(
      title: 'See your progress',
      description:
          'Track focused minutes, completed sessions, and the progress you make every day.',
      assetPath: 'asset/images/onboarding_progress.png',
    ),
  ];

  late final PageController _controller;

  @override
  void initState() {
    super.initState();
    _controller = PageController(
      initialPage: context.read<OnboardingCubit>().state.pageIndex,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OnboardingCubit, OnboardingState>(
      builder: (context, state) {
        final isSaving = state.status == OnboardingStatus.saving;
        final isLastPage = state.pageIndex == _slides.length - 1;

        return Scaffold(
          body: AppBackground(
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSize.contentMaxWidth,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSize.onboardingPagePadding,
                      AppSize.md,
                      AppSize.onboardingPagePadding,
                      AppSize.xl,
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const AppLogo(size: 36, showText: true),
                            const Spacer(),
                            TextButton(
                              key: const Key('onboarding_skip'),
                              onPressed: isSaving
                                  ? null
                                  : context.read<OnboardingCubit>().complete,
                              child: const Text('Skip'),
                            ),
                          ],
                        ),
                        Expanded(
                          child: PageView.builder(
                            key: const Key('onboarding_page_view'),
                            controller: _controller,
                            physics: isSaving
                                ? const NeverScrollableScrollPhysics()
                                : const PageScrollPhysics(),
                            itemCount: _slides.length,
                            onPageChanged: context
                                .read<OnboardingCubit>()
                                .changePage,
                            itemBuilder: (context, index) {
                              return _SlideView(slide: _slides[index]);
                            },
                          ),
                        ),
                        _Indicator(
                          currentIndex: state.pageIndex,
                          length: _slides.length,
                        ),
                        const SizedBox(height: AppSize.xl),
                        PrimaryButton(
                          text: isLastPage ? 'Get started' : 'Next',
                          icon: isLastPage
                              ? Icons.arrow_forward_rounded
                              : Icons.chevron_right_rounded,
                          isLoading: isSaving,
                          onPressed: isSaving
                              ? null
                              : isLastPage
                              ? context.read<OnboardingCubit>().complete
                              : _next,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _next() {
    _controller.nextPage(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});

  final _OnboardingSlide slide;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxHeight < 560 || constraints.maxWidth < 340;
        final maxIllustration = compact
            ? AppSize.illustrationCompact
            : AppSize.illustrationLarge;
        final illustrationSize = math.min(
          maxIllustration,
          constraints.maxHeight * (compact ? 0.50 : 0.56),
        );

        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  key: Key('onboarding_hero_${slide.assetPath}'),
                  width: illustrationSize,
                  height: illustrationSize,
                  padding: const EdgeInsets.all(AppSize.sm),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(AppSize.radiusHero),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        colors.surface.withValues(alpha: 0.92),
                        colors.surfaceHighlight.withValues(alpha: 0.72),
                      ],
                    ),
                    border: Border.all(color: colors.border),
                    boxShadow: [
                      BoxShadow(
                        color: colors.primary.withValues(alpha: 0.12),
                        blurRadius: 32,
                        offset: const Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    slide.assetPath,
                    key: Key(slide.assetPath),
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
                SizedBox(height: compact ? AppSize.lg : AppSize.xl),
                Text(
                  slide.title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: compact ? 25 : null,
                  ),
                ),
                const SizedBox(height: AppSize.md),
                Text(
                  slide.description,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: colors.textSecondary,
                    height: 1.45,
                    fontSize: compact ? 15 : null,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Indicator extends StatelessWidget {
  const _Indicator({required this.currentIndex, required this.length});

  final int currentIndex;
  final int length;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Semantics(
      label: 'Page ${currentIndex + 1} of $length',
      child: Row(
        key: const Key('onboarding_indicator'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(length, (index) {
          final active = index == currentIndex;
          return AnimatedContainer(
            key: Key('onboarding_indicator_$index'),
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.symmetric(horizontal: AppSize.xs),
            width: active ? AppSize.xl : AppSize.sm,
            height: AppSize.sm,
            decoration: BoxDecoration(
              color: active ? colors.primary : colors.border,
              borderRadius: BorderRadius.circular(AppSize.radiusChip),
            ),
          );
        }),
      ),
    );
  }
}

class _OnboardingSlide {
  const _OnboardingSlide({
    required this.title,
    required this.description,
    required this.assetPath,
  });

  final String title;
  final String description;
  final String assetPath;
}
