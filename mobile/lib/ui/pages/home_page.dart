import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../widgets/connection_badge.dart';
import '../widgets/demo_badge.dart';
import '../widgets/section_header.dart';
import '../widgets/status_card.dart';

class HomePage extends StatelessWidget {
  const HomePage({required this.onNavigate, super.key});

  final ValueChanged<int> onNavigate;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HomeViewModel>();
    final theme = Theme.of(context);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 112),
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, Color(0xFF7480F4)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.developer_board_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppConfig.appName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Thiết lập Wi-Fi nhanh cho bo mạch',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              ConnectionBadge(connected: vm.isConnected),
            ],
          ),
          const SizedBox(height: 14),
          const Align(alignment: Alignment.centerLeft, child: DemoBadge()),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF5965E8), Color(0xFF727CEB)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x305965E8),
                  blurRadius: 24,
                  offset: Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  vm.isConfigured
                      ? Icons.check_circle_rounded
                      : Icons.settings_input_antenna_rounded,
                  color: Colors.white,
                  size: 34,
                ),
                const SizedBox(height: 18),
                Text(
                  vm.headline,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  vm.description,
                  style: const TextStyle(
                    color: Color(0xFFE9EBFF),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => onNavigate(vm.nextTabIndex),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                  ),
                  icon: Icon(vm.isConnected ? Icons.wifi_rounded : Icons.search_rounded),
                  label: Text(vm.nextActionLabel),
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const SectionHeader(title: 'Tiến trình thiết lập'),
          const SizedBox(height: 10),
          _SetupSteps(completedSteps: vm.completedSteps),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Trạng thái hiện tại'),
          const SizedBox(height: 10),
          StatusCard(
            icon: vm.isConnected
                ? Icons.bluetooth_connected_rounded
                : Icons.bluetooth_searching_rounded,
            title: vm.deviceName,
            description: vm.isConnected
                ? 'Kết nối mô phỏng đang hoạt động.'
                : 'Chưa chọn bo mạch ESP32.',
            color: vm.isConnected ? AppColors.success : AppColors.primary,
            background: vm.isConnected ? AppColors.successSoft : Colors.white,
          ),
          if (vm.assignedIp != null) ...[
            const SizedBox(height: 12),
            StatusCard(
              icon: Icons.lan_rounded,
              title: 'Wi-Fi đã cấu hình',
              description: 'Địa chỉ IP mẫu: ${vm.assignedIp}',
              color: AppColors.accent,
              background: AppColors.accentSoft,
            ),
          ],
        ],
      ),
    );
  }
}

class _SetupSteps extends StatelessWidget {
  const _SetupSteps({required this.completedSteps});

  final int completedSteps;

  @override
  Widget build(BuildContext context) {
    const items = [
      ('1', 'Tìm thiết bị', 'Quét ESP32 ở gần'),
      ('2', 'Kết nối', 'Tạo kết nối BLE'),
      ('3', 'Cấu hình Wi-Fi', 'Gửi thông tin mạng'),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: List.generate(items.length, (index) {
          final done = index < completedSteps;
          final item = items[index];
          return Padding(
            padding: EdgeInsets.only(bottom: index == items.length - 1 ? 0 : 18),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: done ? AppColors.success : AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: done
                      ? const Icon(Icons.check_rounded, color: Colors.white, size: 19)
                      : Text(
                          item.$1,
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(
                        item.$3,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}
