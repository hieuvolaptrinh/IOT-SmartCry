import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../data/repository/device_repository.dart';
import '../../models/baby_cry_reason.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../viewmodels/navigation_viewmodel.dart';
import '../widgets/section_header.dart';
import '../widgets/status_card.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HomeViewModel>();
    final navigation = context.read<NavigationViewModel>();
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 112),
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, Color(0xFF7480F4)],
                  ),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const Icon(
                  Icons.child_friendly_rounded,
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
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      'Hiểu tiếng khóc, chăm sóc gần hơn',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              _ConnectionDot(connected: vm.isConnected),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF5965E8), Color(0xFF737DEE)],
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
                  vm.isConnected
                      ? Icons.sensors_rounded
                      : Icons.sensors_off_rounded,
                  color: Colors.white,
                  size: 34,
                ),
                const SizedBox(height: 16),
                Text(
                  vm.isConnected
                      ? 'BabyCry đang lắng nghe'
                      : 'Kết nối thiết bị BabyCry',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  vm.isConnected
                      ? '${vm.connectedDevice?.displayName ?? 'Thiết bị'} đã sẵn sàng nhận trạng thái.'
                      : 'Thêm và cấu hình thiết bị để bắt đầu theo dõi.',
                  style: const TextStyle(
                    color: Color(0xFFE9EBFF),
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: () => navigation.goTo(vm.isConnected ? 1 : 3),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.primary,
                  ),
                  icon: Icon(
                    vm.isConnected
                        ? Icons.monitor_heart_rounded
                        : Icons.add_link_rounded,
                  ),
                  label: Text(vm.isConnected ? 'Mở theo dõi' : 'Cấu hình ngay'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  value: '${vm.childCount}',
                  label: 'Hồ sơ trẻ',
                  icon: Icons.child_care_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  value: '${vm.deviceCount}',
                  label: 'Thiết bị',
                  icon: Icons.memory_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricCard(
                  value: '${vm.unassignedCount}',
                  label: 'Chưa gán',
                  icon: Icons.inbox_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Cảnh báo gần nhất',
            trailing: TextButton(
              onPressed: () => navigation.goTo(1),
              child: const Text('Xem tất cả'),
            ),
          ),
          const SizedBox(height: 8),
          if (vm.latestEvent == null)
            const StatusCard(
              icon: Icons.notifications_none_rounded,
              title: 'Chưa có cảnh báo',
              description: 'Các lần phát hiện tiếng khóc sẽ xuất hiện tại đây.',
              color: AppColors.textSecondary,
            )
          else
            StatusCard(
              icon: Icons.notification_important_rounded,
              title: BabyCryReasonLabel.fromCode(vm.latestEvent!.reason).label,
              description:
                  '${vm.latestEvent!.deviceNameSnapshot} • ${(vm.latestEvent!.confidence * 100).round()}% tin cậy',
              color: AppColors.danger,
              background: AppColors.dangerSoft,
            ),
        ],
      ),
    );
  }
}

class _ConnectionDot extends StatelessWidget {
  const _ConnectionDot({required this.connected});
  final bool connected;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: connected ? AppColors.successSoft : Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: connected ? AppColors.success : AppColors.border,
      ),
    ),
    child: Row(
      children: [
        Icon(
          Icons.circle,
          size: 8,
          color: connected ? AppColors.success : AppColors.textSecondary,
        ),
        const SizedBox(width: 6),
        Text(
          connected ? 'Đã kết nối' : 'Ngoại tuyến',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.value,
    required this.label,
    required this.icon,
  });
  final String value;
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        Icon(icon, color: AppColors.primary, size: 20),
        const SizedBox(height: 7),
        Text(
          value,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 10),
        ),
      ],
    ),
  );
}
