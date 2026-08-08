import 'package:flutter/material.dart';

import '../../core/constant/app_colors.dart';
import '../../core/constant/app_size.dart';
import '../../routes/routes.dart';
import '../shared/app_background.dart';
import '../shared/primary_button.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: AppBackground(
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSize.contentMaxWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSize.xl),
                child: Container(
                  padding: const EdgeInsets.all(AppSize.xl),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppSize.radiusCard),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor: colors.surfaceHighlight,
                        foregroundColor: colors.primary,
                        child: const Icon(Icons.person_rounded, size: 36),
                      ),
                      const SizedBox(height: AppSize.lg),
                      Text(
                        'Guest mode',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: AppSize.sm),
                      Text(
                        'Sign in when you want to sync your FocusUp progress.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppSize.xl),
                      PrimaryButton(
                        text: 'Sign in',
                        icon: Icons.login_rounded,
                        onPressed: () {
                          Navigator.of(
                            context,
                          ).pushReplacementNamed(Routes.login);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
