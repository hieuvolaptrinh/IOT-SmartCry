import 'package:flutter/material.dart';

import '../../models/esp_device.dart';
import '../../theme/app_theme.dart';

class DeviceTile extends StatelessWidget {
  const DeviceTile({
    required this.device,
    required this.connected,
    required this.connecting,
    required this.onConnect,
    super.key,
  });

  final EspDevice device;
  final bool connected;
  final bool connecting;
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    final signalColor = device.rssi >= -60
        ? AppColors.success
        : device.rssi >= -75
        ? AppColors.warning
        : AppColors.danger;
    final signalLabel = device.rssi >= -60
        ? 'Tín hiệu mạnh'
        : device.rssi >= -75
        ? 'Tín hiệu ổn định'
        : 'Tín hiệu yếu';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: connected
              ? AppColors.success.withValues(alpha: 0.35)
              : device.isCompatible
              ? AppColors.primary.withValues(alpha: 0.22)
              : AppColors.border,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: device.isCompatible
                  ? AppColors.primarySoft
                  : const Color(0xFFF0F2F6),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
              Icons.developer_board_rounded,
              color: device.isCompatible
                  ? AppColors.primary
                  : AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (device.isCompatible) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Tương thích',
                          style: TextStyle(
                            color: AppColors.primary,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(Icons.network_cell_rounded, size: 14, color: signalColor),
                    const SizedBox(width: 5),
                    Text(
                      '$signalLabel · ${device.rssi} dBm',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  device.id,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (connected)
            const Icon(Icons.check_circle_rounded, color: AppColors.success)
          else if (connecting)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            OutlinedButton(
              key: ValueKey('connect_${device.id}'),
              onPressed: onConnect,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 42),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Text(device.isCompatible ? 'Kết nối' : 'Không hỗ trợ'),
            ),
        ],
      ),
    );
  }
}
