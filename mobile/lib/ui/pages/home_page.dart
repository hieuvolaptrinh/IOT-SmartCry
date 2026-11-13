import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repository/device_repository.dart';
import '../../models/baby_cry_reason.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../viewmodels/navigation_viewmodel.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<HomeViewModel>();
    final navigation = context.read<NavigationViewModel>();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
        children: [
          _HeaderBar(
            connected: vm.isConnected,
            onToggleConnection: vm.toggleConnection,
          ),
          const SizedBox(height: 16),
          if (vm.isConnected) ...[
            _BabySelectorBar(
              vm: vm,
              onSelectChild: () => _openChildPicker(context, vm),
            ),
            const SizedBox(height: 16),
          ],
          _HeroStatusCard(vm: vm, onNavigate: navigation.goTo),
          const SizedBox(height: 16),
          _MetricSummaryRow(vm: vm),
          const SizedBox(height: 20),
          _RecentAlertSection(vm: vm, onNavigate: () => navigation.goTo(1)),
          const SizedBox(height: 16),
          const _EmpathyCareCard(),
        ],
      ),
    );
  }

  void _openChildPicker(BuildContext context, HomeViewModel vm) {
    if (vm.childrenList.isEmpty) {
      showModalBottomSheet<void>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.child_care_rounded,
                  size: 48,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Chưa có hồ sơ bé nào',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Tạo hồ sơ bé để theo dõi tháng tuổi và lịch sử tiếng khóc chính xác.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      context.read<NavigationViewModel>().goTo(2);
                    },
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Tạo hồ sơ bé ngay'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chọn bé đang theo dõi',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
              const SizedBox(height: 12),
              ...vm.childrenList.map(
                (child) => ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: Text(
                      child.name.isNotEmpty ? child.name[0].toUpperCase() : '?',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  title: Text(
                    child.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(_ageLabel(child.dateOfBirth)),
                  trailing: vm.selectedChildId == child.id
                      ? const Icon(Icons.check_circle_rounded, color: AppColors.primary)
                      : null,
                  onTap: () {
                    vm.selectChild(child.id);
                    Navigator.pop(ctx);
                  },
                ),
              ),
              const Divider(height: 20),
              ListTile(
                leading: const CircleAvatar(
                  backgroundColor: AppColors.accentSoft,
                  child: Icon(Icons.add_rounded, color: AppColors.accent),
                ),
                title: const Text(
                  'Thêm hồ sơ bé mới',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  context.read<NavigationViewModel>().goTo(2);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.connected,
    required this.onToggleConnection,
  });
  final bool connected;
  final VoidCallback onToggleConnection;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Image.asset(
          'assets/images/logo.png',
          height: 62,
          fit: BoxFit.contain,
        ),
        const Spacer(),
        GestureDetector(
          onTap: onToggleConnection,
          child: _ConnectionTag(connected: connected),
        ),
      ],
    );
  }
}

class _ConnectionTag extends StatelessWidget {
  const _ConnectionTag({required this.connected});
  final bool connected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: connected ? AppColors.successSoft : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: connected ? const Color(0xFFA7F3D0) : AppColors.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.circle,
            size: 8,
            color: connected ? AppColors.success : AppColors.textSecondary,
          ),
          const SizedBox(width: 6),
          Text(
            connected ? 'Đã kết nối' : 'Ngoại tuyến',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: connected ? AppColors.success : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _BabySelectorBar extends StatelessWidget {
  const _BabySelectorBar({required this.vm, required this.onSelectChild});
  final HomeViewModel vm;
  final VoidCallback onSelectChild;

  @override
  Widget build(BuildContext context) {
    final child = vm.selectedChild;
    final hasChild = child != null;
    final childName = hasChild ? child.name : 'Chưa có hồ sơ bé';
    final ageText = hasChild ? _ageLabel(child.dateOfBirth) : 'Chưa có bé';

    return Row(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onSelectChild,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hasChild ? 'Đang theo dõi: $childName' : 'Chọn bé để theo dõi',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: hasChild ? AppColors.textPrimary : AppColors.primary,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  hasChild ? Icons.keyboard_arrow_down_rounded : Icons.add_rounded,
                  size: 20,
                  color: hasChild ? AppColors.textSecondary : AppColors.primary,
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3EE),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFFDEC9)),
              ),
              child: Center(
                child: hasChild && child.name.isNotEmpty
                    ? Text(
                        child.name[0].toUpperCase(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.accent,
                          fontSize: 18,
                        ),
                      )
                    : const Icon(
                        Icons.face_2_rounded,
                        color: AppColors.accent,
                        size: 24,
                      ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              ageText,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroStatusCard extends StatelessWidget {
  const _HeroStatusCard({required this.vm, required this.onNavigate});
  final HomeViewModel vm;
  final void Function(int) onNavigate;

  @override
  Widget build(BuildContext context) {
    if (!vm.isConnected) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            const Icon(
              Icons.bluetooth_disabled_rounded,
              size: 44,
              color: AppColors.accent,
            ),
            const SizedBox(height: 12),
            const Text(
              'Thiết bị đang ngoại tuyến',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Kiểm tra nguồn điện hoặc kết nối Bluetooth của thiết bị.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: vm.toggleConnection,
              icon: const Icon(Icons.sync_rounded),
              label: const Text('Kết nối lại'),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F6FE),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFD6E7FB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Bé đang yên',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${vm.connectedDevice?.displayName ?? "Thiết bị CrySense"}\nđang lắng nghe',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _SoundWaveWidget(),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  'assets/images/baby_sleeping.png',
                  width: 140,
                  height: 125,
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => onNavigate(1),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                elevation: 0,
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Mở theo dõi',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SoundWaveWidget extends StatelessWidget {
  const _SoundWaveWidget();

  @override
  Widget build(BuildContext context) {
    const heights = [8.0, 14.0, 22.0, 32.0, 24.0, 40.0, 28.0, 18.0, 12.0, 16.0, 8.0];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: heights.map((h) {
        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 2.2),
          width: 4,
          height: h,
          decoration: BoxDecoration(
            color: const Color(0xFF6BA6F7),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }).toList(),
    );
  }
}

class _MetricSummaryRow extends StatelessWidget {
  const _MetricSummaryRow({required this.vm});
  final HomeViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.child_care_rounded, size: 17, color: AppColors.textSecondary),
              const SizedBox(width: 5),
              Text(
                '${vm.childCount} bé',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const Text('|', style: TextStyle(color: Color(0xFFCBD5E1))),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.memory_rounded, size: 17, color: AppColors.textSecondary),
              const SizedBox(width: 5),
              Text(
                '${vm.deviceCount} thiết bị',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const Text('|', style: TextStyle(color: Color(0xFFCBD5E1))),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.assignment_outlined, size: 17, color: AppColors.primary),
              const SizedBox(width: 5),
              Text(
                '${vm.unassignedCount} sự kiện chưa gán',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentAlertSection extends StatelessWidget {
  const _RecentAlertSection({required this.vm, required this.onNavigate});
  final HomeViewModel vm;
  final VoidCallback onNavigate;

  @override
  Widget build(BuildContext context) {
    final event = vm.latestEvent;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Lần khóc gần nhất',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            TextButton(
              onPressed: onNavigate,
              child: const Text(
                'Xem tất cả',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (event == null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
              children: [
                Icon(Icons.notifications_none_rounded, color: AppColors.textSecondary),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Chưa có cảnh báo tiếng khóc nào.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                  ),
                ),
              ],
            ),
          )
        else
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onNavigate,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3EE),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _reasonIcon(event.reason),
                      color: AppColors.accent,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_formatTime(event.occurredAt)} • ${vm.childName(event.childId)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_confidenceLabel(event.confidence)}: ${BabyCryReasonLabel.fromCode(event.reason).label} • ${(event.confidence * 100).round()}%',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _EmpathyCareCard extends StatelessWidget {
  const _EmpathyCareCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF9F5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFEADF)),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.favorite_rounded,
            color: Color(0xFFE89538),
            size: 32,
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CrySense luôn bên bạn',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Lắng nghe từng tín hiệu nhỏ, để hành trình chăm bé nhẹ nhàng hơn.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatTime(DateTime time) {
  final h = time.hour.toString().padLeft(2, '0');
  final m = time.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

String _confidenceLabel(double c) {
  if (c >= 0.80) return 'Khả năng cao';
  if (c >= 0.65) return 'Khá chắc chắn';
  return 'Có thể là';
}

IconData _reasonIcon(String reason) => switch (reason) {
  'hungry' => Icons.local_drink_rounded,
  'tired' || 'tired_discomfort' => Icons.bedtime_outlined,
  'belly_pain' => Icons.healing_rounded,
  'burping' => Icons.air_rounded,
  'cold_hot' => Icons.thermostat_rounded,
  'lonely_scared' => Icons.sentiment_dissatisfied_rounded,
  _ => Icons.child_care_rounded,
};

String _ageLabel(DateTime? birthDate) {
  if (birthDate == null) return 'Chưa rõ tuổi';
  final now = DateTime.now();
  var months = (now.year - birthDate.year) * 12 + now.month - birthDate.month;
  if (now.day < birthDate.day) months--;
  if (months < 0) return 'Mới sinh';
  if (months == 0) {
    final days = now.difference(birthDate).inDays;
    return '$days ngày';
  }
  if (months < 24) return '$months tháng';
  final years = months ~/ 12;
  final remMonths = months % 12;
  return remMonths > 0 ? '$years tuổi $remMonths th' : '$years tuổi';
}
