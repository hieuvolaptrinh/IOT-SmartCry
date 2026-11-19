import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// A unified, fully responsive top bar header designed to scale across
/// all screen widths (compact phones to tablets) and accessibility text scalers.
class AppTopBar extends StatelessWidget {
  const AppTopBar({
    super.key,
    this.title,
    this.titleWidget,
    this.subtitle,
    this.leading,
    this.trailing,
    this.padding = EdgeInsets.zero,
    this.crossAxisAlignment = CrossAxisAlignment.center,
  }) : assert(
         title != null || titleWidget != null,
         'Either title or titleWidget must be provided',
       );

  /// Main title string. Ignored if [titleWidget] is provided.
  final String? title;

  /// Custom title widget (e.g. Logo, Brand image, or RichText).
  final Widget? titleWidget;

  /// Optional subtitle string below the title.
  final String? subtitle;

  /// Optional leading widget (e.g. Avatar, Back button).
  final Widget? leading;

  /// Optional trailing widget (e.g. [BleStatusTag], Action button, Icon).
  final Widget? trailing;

  /// Outer padding for the top bar. Defaults to [EdgeInsets.zero].
  final EdgeInsetsGeometry padding;

  /// Vertical alignment of leading/title and trailing widgets.
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 340;

          return Row(
            crossAxisAlignment: crossAxisAlignment,
            children: [
              if (leading != null) ...[
                leading!,
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (titleWidget != null)
                      titleWidget!
                    else
                      Text(
                        title!,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: isNarrow ? 20 : 23,
                              letterSpacing: -0.3,
                              color: AppColors.textPrimary,
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: isNarrow ? 12 : 13,
                          fontWeight: FontWeight.w400,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                Flexible(
                  flex: 0,
                  child: trailing!,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// A responsive Bluetooth connection badge that adapts its layout
/// based on connection state and space availability.
class BleStatusTag extends StatelessWidget {
  const BleStatusTag({
    super.key,
    required this.isConnected,
    this.isConnecting = false,
    this.onTap,
  });

  final bool isConnected;
  final bool isConnecting;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color bgColor;
    final Color borderColor;
    final Color textColor;
    final Widget dot;
    final String label;

    if (isConnecting) {
      bgColor = const Color(0xFFFEF3C7);
      borderColor = const Color(0xFFFDE68A);
      textColor = const Color(0xFFB45309);
      dot = const SizedBox(
        width: 8,
        height: 8,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Color(0xFFB45309),
        ),
      );
      label = 'Đang kết nối';
    } else if (isConnected) {
      bgColor = AppColors.successSoft;
      borderColor = const Color(0xFFA7F3D0);
      textColor = AppColors.success;
      dot = const Icon(Icons.circle, size: 8, color: AppColors.success);
      label = 'Đã kết nối';
    } else {
      bgColor = const Color(0xFFF1F5F9);
      borderColor = AppColors.border;
      textColor = AppColors.textSecondary;
      dot = const Icon(Icons.circle, size: 8, color: AppColors.textSecondary);
      label = 'Ngoại tuyến';
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              dot,
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
