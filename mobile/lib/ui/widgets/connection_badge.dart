import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

class ConnectionBadge extends StatelessWidget {
  const ConnectionBadge({required this.connected, super.key});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    final color = connected ? AppColors.success : AppColors.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: connected ? AppColors.successSoft : const Color(0xFFF0F2F6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            connected
                ? Icons.bluetooth_connected_rounded
                : Icons.bluetooth_disabled_rounded,
            color: color,
            size: 15,
          ),
          const SizedBox(width: 5),
          Text(
            connected ? 'Đã kết nối' : 'Chưa kết nối',
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
