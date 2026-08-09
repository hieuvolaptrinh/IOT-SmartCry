import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../models/baby_cry_reason.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/monitoring_viewmodel.dart';
import '../../viewmodels/navigation_viewmodel.dart';
import '../widgets/section_header.dart';
import '../widgets/status_card.dart';

class MonitoringPage extends StatelessWidget {
  const MonitoringPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MonitoringViewModel>();
    final payload = vm.livePayload;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 112),
        children: [
          Text(
            'Theo dõi',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          const Text(
            'Trạng thái trực tiếp và lịch sử tiếng khóc',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          StatusCard(
            icon: !vm.isConnected
                ? Icons.sensors_off_rounded
                : payload?.isCry == true
                ? Icons.notification_important_rounded
                : Icons.graphic_eq_rounded,
            title: !vm.isConnected
                ? 'Chưa kết nối thiết bị'
                : payload?.isCry == true
                ? 'Đang phát hiện tiếng khóc'
                : 'Không phát hiện tiếng khóc',
            description: !vm.isConnected
                ? 'Mở Cấu hình để kết nối một thiết bị BabyCry.'
                : payload?.isCry == true
                ? '${payload?.reason?.label ?? 'Đang phân tích'} • ${((payload?.confidence ?? 0) * 100).round()}% tin cậy'
                : 'BabyCry đang lắng nghe và phân tích âm thanh.',
            color: payload?.isCry == true
                ? AppColors.danger
                : AppColors.success,
            background: payload?.isCry == true
                ? AppColors.dangerSoft
                : AppColors.successSoft,
            trailing: vm.isConnected
                ? FilledButton.icon(
                    key: const ValueKey('simulate_cry'),
                    onPressed: vm.simulateCry,
                    icon: const Icon(Icons.science_rounded, size: 18),
                    label: const Text('Mô phỏng'),
                  )
                : TextButton(
                    onPressed: () =>
                        context.read<NavigationViewModel>().goTo(3),
                    child: const Text('Cấu hình'),
                  ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Thông báo tiếng khóc',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Chỉ cảnh báo khi phát hiện cry',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const ValueKey('notification_toggle'),
                  value: vm.notificationsEnabled,
                  onChanged: vm.toggleNotifications,
                ),
              ],
            ),
          ),
          if (vm.permissionMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              vm.permissionMessage!,
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ],
          const SizedBox(height: 24),
          const SectionHeader(title: 'Sự kiện tiếng khóc'),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<EventFilter>(
              segments: const [
                ButtonSegment(
                  value: EventFilter.unassigned,
                  label: Text('Chưa gán'),
                  icon: Icon(Icons.inbox_outlined),
                ),
                ButtonSegment(
                  value: EventFilter.all,
                  label: Text('Tất cả'),
                  icon: Icon(Icons.list_alt_rounded),
                ),
                ButtonSegment(
                  value: EventFilter.assigned,
                  label: Text('Đã gán'),
                  icon: Icon(Icons.done_all_rounded),
                ),
              ],
              selected: {vm.filter},
              onSelectionChanged: (values) => vm.setFilter(values.first),
            ),
          ),
          const SizedBox(height: 12),
          if (vm.filteredEvents.isEmpty)
            _EmptyEvents(filter: vm.filter)
          else
            ...vm.filteredEvents.map(
              (event) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _EventCard(
                  event: event,
                  childName: vm.childName(event.childId),
                  onTap: () => _showAssignment(context, vm, event),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _showAssignment(
    BuildContext context,
    MonitoringViewModel vm,
    CryEvent event,
  ) async {
    await vm.markRead(event);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Gán sự kiện cho trẻ',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.inbox_outlined)),
                title: const Text('Để ở mục chưa gán'),
                trailing: event.childId == null
                    ? const Icon(Icons.check_rounded, color: AppColors.success)
                    : null,
                onTap: () async {
                  await vm.assign(event, null);
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                },
              ),
              ...vm.childrenList.map(
                (child) => ListTile(
                  leading: CircleAvatar(
                    child: Text(child.name.substring(0, 1).toUpperCase()),
                  ),
                  title: Text(child.name),
                  trailing: event.childId == child.id
                      ? const Icon(
                          Icons.check_rounded,
                          color: AppColors.success,
                        )
                      : null,
                  onTap: () async {
                    await vm.assign(event, child.id);
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                  },
                ),
              ),
              if (vm.childrenList.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        context.read<NavigationViewModel>().goTo(2);
                      },
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Tạo hồ sơ trẻ trước'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.childName,
    required this.onTap,
  });
  final CryEvent event;
  final String childName;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final reason = BabyCryReasonLabel.fromCode(event.reason);
    return Material(
      color: event.isRead ? Colors.white : AppColors.dangerSoft,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: ValueKey('event_${event.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.dangerSoft,
                foregroundColor: AppColors.danger,
                child: const Icon(Icons.child_friendly_rounded),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reason.label,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${event.deviceNameSnapshot} • ${(event.confidence * 100).round()}%',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$childName • ${_formatTime(event.occurredAt)}',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyEvents extends StatelessWidget {
  const _EmptyEvents({required this.filter});
  final EventFilter filter;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 38, horizontal: 20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        const Icon(
          Icons.notifications_none_rounded,
          size: 42,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: 10),
        Text(
          filter == EventFilter.unassigned
              ? 'Không có sự kiện chưa gán'
              : 'Chưa có sự kiện',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        const Text(
          'Kết nối thiết bị và dùng nút Mô phỏng để kiểm thử.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
      ],
    ),
  );
}

String _formatTime(DateTime value) {
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)} ${two(local.day)}/${two(local.month)}';
}
