import 'package:flutter/material.dart';

import '../constant/app_colors.dart';
import '../constant/app_size.dart';

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    this.message = 'Something went wrong. Please try again.',
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSize.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSize.lg),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: colors.error,
              ),
            ),
            const SizedBox(height: AppSize.lg),
            Text(
              message,
              style: Theme.of(context).textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSize.lg),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(
                  'Try again',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.primary,
                  side: BorderSide(color: colors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSize.radiusButton),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSize.xl,
                    vertical: AppSize.md,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
