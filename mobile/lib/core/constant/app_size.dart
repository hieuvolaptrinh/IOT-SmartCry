import 'package:flutter/material.dart';

/// Kích thước dùng chung cho spacing, radius, icon, button...
///
/// Khi base đã có bộ size thống nhất, UI các project sau sẽ đều hơn và dễ sửa
/// hơn nhiều so với việc mỗi màn tự ghi số magic như 13, 17, 23.
class AppSize {
  AppSize._();

  static const double zero = 0;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  static const double pagePadding = 16;
  static const double onboardingPagePadding = 20;
  static const double sectionGap = 24;
  static const double contentMaxWidth = 430;
  static const double illustrationLarge = 280;
  static const double illustrationCompact = 210;

  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 24;
  static const double radiusInput = 16;
  static const double radiusButton = 16;
  static const double radiusCard = 20;
  static const double radiusChip = 16;
  static const double radiusBottomSheet = 28;
  static const double radiusHero = 28;

  static const double iconSm = 16;
  static const double iconMd = 24;
  static const double iconLg = 32;

  static const double buttonHeight = 48;
  static const double buttonHeightLarge = 56;
  static const double inputHeight = 48;
  static const double appBarHeight = kToolbarHeight;

  static const EdgeInsets screenPadding = EdgeInsets.all(pagePadding);
  static const EdgeInsets horizontalPadding = EdgeInsets.symmetric(
    horizontal: pagePadding,
  );
}

/// Breakpoint đơn giản cho responsive layout.
class AppBreakpoint {
  AppBreakpoint._();

  static const double mobile = 600;
  static const double tablet = 1024;
  static const double desktop = 1440;
}
