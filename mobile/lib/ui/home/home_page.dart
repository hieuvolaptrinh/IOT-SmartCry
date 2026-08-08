import 'package:flutter/material.dart';

import '../../core/constant/app_colors.dart';
import '../../core/constant/app_size.dart';
import '../shared/app_background.dart';
import '../shared/app_logo.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      body: AppBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSize.onboardingPagePadding,
              AppSize.lg,
              AppSize.onboardingPagePadding,
              AppSize.xxl,
            ),
            children: [
              const Row(
                children: [
                  AppLogo(size: 42, showText: true),
                  Spacer(),
                  _GuestBadge(),
                ],
              ),
              const SizedBox(height: AppSize.xxl),
              Text(
                'Ready to focus?',
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: AppSize.sm),
              Text(
                'Choose one meaningful task and give it your full attention.',
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(color: colors.textSecondary),
              ),
              const SizedBox(height: AppSize.xl),
              const _FocusPreview(),
              const SizedBox(height: AppSize.xl),
              Text(
                'Today',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: AppSize.md),
              const Row(
                children: [
                  Expanded(
                    child: _MetricCard(
                      icon: Icons.schedule_rounded,
                      value: '0 min',
                      label: 'Focused',
                    ),
                  ),
                  SizedBox(width: AppSize.md),
                  Expanded(
                    child: _MetricCard(
                      icon: Icons.task_alt_rounded,
                      value: '0',
                      label: 'Sessions',
                    ),
                  ),
                  SizedBox(width: AppSize.md),
                  Expanded(
                    child: _MetricCard(
                      icon: Icons.local_fire_department_rounded,
                      value: '0',
                      label: 'Streak',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuestBadge extends StatelessWidget {
  const _GuestBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSize.md,
        vertical: AppSize.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSize.radiusChip),
        border: Border.all(color: colors.border),
      ),
      child: Text(
        'Guest',
        style: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(color: colors.textSecondary),
      ),
    );
  }
}

class _FocusPreview extends StatelessWidget {
  const _FocusPreview();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      padding: const EdgeInsets.all(AppSize.xl),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSize.radiusHero),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primary, colors.gradientMiddle],
        ),
        boxShadow: [
          BoxShadow(
            color: colors.primary.withValues(alpha: 0.20),
            blurRadius: 28,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSize.md,
              vertical: AppSize.xs,
            ),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(AppSize.radiusChip),
            ),
            child: const Text(
              'FOCUS TIMER · COMING NEXT',
              style: TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
          ),
          const SizedBox(height: AppSize.xl),
          const Text(
            '25:00',
            style: TextStyle(
              color: Colors.white,
              fontSize: 52,
              fontWeight: FontWeight.w800,
              letterSpacing: -1.5,
            ),
          ),
          const SizedBox(height: AppSize.sm),
          Text(
            'The focus-session vertical slice will live here.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSize.sm,
        vertical: AppSize.lg,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppSize.radiusCard),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Icon(icon, color: colors.primary, size: AppSize.iconMd),
          const SizedBox(height: AppSize.sm),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: AppSize.xs),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
