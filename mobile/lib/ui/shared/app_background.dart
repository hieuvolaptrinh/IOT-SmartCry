import 'package:flutter/material.dart';

import '../../core/constant/app_colors.dart';

/// Nền dùng chung cho các màn chính của FocusUp.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.background, colors.surfaceHighlight, colors.surface],
        ),
      ),
      child: child,
    );
  }
}
