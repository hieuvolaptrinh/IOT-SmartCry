import 'package:flutter/material.dart';

/// Hai palette của FocusUp.
///
/// Light và dark có cùng một contract [AppColorPalette]. Widget không cần biết
/// tên token riêng cho dark mode; theme hiện tại quyết định palette được dùng.
abstract final class AppColors {
  static const AppColorPalette light = AppColorPalette(
    primary: Color(0xFF6C63FF),
    primaryDark: Color(0xFF5046E5),
    primaryLight: Color(0xFF8F88FF),
    gradientMiddle: Color(0xFF8B5CF6),
    gradientEnd: Color(0xFFA855F7),
    motivation: Color(0xFFFF9F43),
    background: Color(0xFFF7F8FC),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFF0F1F7),
    surfaceHighlight: Color(0xFFF2F0FF),
    border: Color(0xFFE6E7ED),
    textPrimary: Color(0xFF171A2B),
    textSecondary: Color(0xFF71758A),
    textDisabled: Color(0xFFA7AABB),
    textOnPrimary: Color(0xFFFFFFFF),
    success: Color(0xFF22C55E),
    warning: Color(0xFFF59E0B),
    error: Color(0xFFEF4444),
    info: Color(0xFF3B82F6),
    successContainer: Color(0xFFDCFCE7),
    warningContainer: Color(0xFFFEF3C7),
    errorContainer: Color(0xFFFEE2E2),
    infoContainer: Color(0xFFDBEAFE),
    focus: Color(0xFF6C63FF),
    breakTime: Color(0xFF14B8A6),
    deepFocus: Color(0xFF4338CA),
    paused: Color(0xFFF59E0B),
    completed: Color(0xFF22C55E),
    streak: Color(0xFFFF9F43),
    priorityLow: Color(0xFF22C55E),
    priorityMedium: Color(0xFFF59E0B),
    priorityHigh: Color(0xFFEF4444),
    study: Color(0xFF6366F1),
    work: Color(0xFF3B82F6),
    coding: Color(0xFF8B5CF6),
    reading: Color(0xFF14B8A6),
    personal: Color(0xFFEC4899),
    exercise: Color(0xFF22C55E),
    shadow: Color(0x140F172A),
    scrim: Color(0x99000000),
  );

  static const AppColorPalette dark = AppColorPalette(
    primary: Color(0xFF8F88FF),
    primaryDark: Color(0xFF6C63FF),
    primaryLight: Color(0xFFB8B3FF),
    gradientMiddle: Color(0xFF8B5CF6),
    gradientEnd: Color(0xFFA855F7),
    motivation: Color(0xFFFFB15F),
    background: Color(0xFF10111A),
    surface: Color(0xFF191B27),
    surfaceVariant: Color(0xFF222534),
    surfaceHighlight: Color(0xFF292541),
    border: Color(0xFF2D3040),
    textPrimary: Color(0xFFF7F7FA),
    textSecondary: Color(0xFFA6A9B8),
    textDisabled: Color(0xFF6F7282),
    textOnPrimary: Color(0xFF10111A),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    error: Color(0xFFF87171),
    info: Color(0xFF60A5FA),
    successContainer: Color(0xFF14532D),
    warningContainer: Color(0xFF78350F),
    errorContainer: Color(0xFF7F1D1D),
    infoContainer: Color(0xFF1E3A8A),
    focus: Color(0xFF8F88FF),
    breakTime: Color(0xFF2DD4BF),
    deepFocus: Color(0xFFA5B4FC),
    paused: Color(0xFFFBBF24),
    completed: Color(0xFF4ADE80),
    streak: Color(0xFFFFB15F),
    priorityLow: Color(0xFF4ADE80),
    priorityMedium: Color(0xFFFBBF24),
    priorityHigh: Color(0xFFF87171),
    study: Color(0xFF818CF8),
    work: Color(0xFF60A5FA),
    coding: Color(0xFFA78BFA),
    reading: Color(0xFF2DD4BF),
    personal: Color(0xFFF472B6),
    exercise: Color(0xFF4ADE80),
    shadow: Color(0x66000000),
    scrim: Color(0xB3000000),
  );
}

class AppColorPalette {
  const AppColorPalette({
    required this.primary,
    required this.primaryDark,
    required this.primaryLight,
    required this.gradientMiddle,
    required this.gradientEnd,
    required this.motivation,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.surfaceHighlight,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.textOnPrimary,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.successContainer,
    required this.warningContainer,
    required this.errorContainer,
    required this.infoContainer,
    required this.focus,
    required this.breakTime,
    required this.deepFocus,
    required this.paused,
    required this.completed,
    required this.streak,
    required this.priorityLow,
    required this.priorityMedium,
    required this.priorityHigh,
    required this.study,
    required this.work,
    required this.coding,
    required this.reading,
    required this.personal,
    required this.exercise,
    required this.shadow,
    required this.scrim,
  });

  final Color primary;
  final Color primaryDark;
  final Color primaryLight;
  final Color gradientMiddle;
  final Color gradientEnd;
  final Color motivation;

  final Color background;
  final Color surface;
  final Color surfaceVariant;
  final Color surfaceHighlight;
  final Color border;

  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;
  final Color textOnPrimary;

  final Color success;
  final Color warning;
  final Color error;
  final Color info;
  final Color successContainer;
  final Color warningContainer;
  final Color errorContainer;
  final Color infoContainer;

  final Color focus;
  final Color breakTime;
  final Color deepFocus;
  final Color paused;
  final Color completed;
  final Color streak;

  final Color priorityLow;
  final Color priorityMedium;
  final Color priorityHigh;

  final Color study;
  final Color work;
  final Color coding;
  final Color reading;
  final Color personal;
  final Color exercise;

  final Color shadow;
  final Color scrim;
}

extension AppColorContext on BuildContext {
  AppColorPalette get appColors {
    return Theme.of(this).brightness == Brightness.dark
        ? AppColors.dark
        : AppColors.light;
  }
}
