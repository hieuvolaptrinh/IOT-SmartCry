import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/local/entities/cry_event_local_entity.dart';
import '../../models/baby_cry_reason.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../viewmodels/monitoring_viewmodel.dart';

// ─── Page ────────────────────────────────────────────────────────────────────
class MonitoringPage extends StatelessWidget {
  const MonitoringPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MonitoringViewModel>();
    final hvm = context.watch<HomeViewModel>();
    final event = vm.latestEventFor(hvm.selectedChildId);
    final reason = event == null
        ? null
        : BabyCryReasonLabel.fromCode(event.reason);

    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
            children: [
              _NotificationBar(vm: vm),
              const SizedBox(height: 16),
              _ListeningHero(hvm: hvm),
              const SizedBox(height: 16),
              _QuickActionCard(hvm: hvm),
              const SizedBox(height: 20),
              if (event != null) ...[
                _LatestCryCard(
                  event: event,
                  onTap: () => _showEventAssignment(context, vm, event),
                ),
                const SizedBox(height: 12),
                _SmartSuggestion(reason: reason),
                const SizedBox(height: 20),
              ],
              _SoundLogSection(vm: vm),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Quick Action Card ────────────────────────────────────────────────────────
class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({required this.hvm});
  final HomeViewModel hvm;

  @override
  Widget build(BuildContext context) {
    final isConnected = hvm.isConnected;
    final device = hvm.connectedDevice;
    final deviceName = device?.displayName ?? 'SmartCry';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: isConnected
                      ? AppColors.success
                      : AppColors.textSecondary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isConnected
                      ? 'Đã kết nối: $deviceName'
                      : 'Chưa kết nối Bluetooth với mạch',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (!isConnected)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: hvm.isConnecting ? null : hvm.toggleConnection,
                child: Text(hvm.isConnecting ? 'Đang kết nối' : 'Kết nối ngay'),
              ),
            ),
          if (hvm.connectionError case final error?)
            Text(error, style: const TextStyle(color: AppColors.danger)),
        ],
      ),
    );
  }
}

// ─── Notification bar ────────────────────────────────────────────────────────
class _NotificationBar extends StatelessWidget {
  const _NotificationBar({required this.vm});
  final MonitoringViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: SwitchListTile(
        key: const ValueKey('notification_toggle'),
        secondary: const Icon(Icons.notifications_outlined),
        title: const Text(
          'Thông báo và phát âm thanh khi bé khóc',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: vm.permissionMessage == null
            ? null
            : Text(vm.permissionMessage!),
        value: vm.notificationsEnabled,
        onChanged: vm.toggleNotifications,
      ),
    );
  }
}

// ─── Listening hero ──────────────────────────────────────────────────────────
class _ListeningHero extends StatefulWidget {
  const _ListeningHero({required this.hvm});
  final HomeViewModel hvm;

  @override
  State<_ListeningHero> createState() => _ListeningHeroState();
}

class _ListeningHeroState extends State<_ListeningHero>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );

  @override
  void initState() {
    super.initState();
    final inTest = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (!inTest) {
      _ctrl.repeat();
    } else {
      _ctrl.value = 0.5;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final device = widget.hvm.connectedDevice;
    final deviceName = device?.displayName ?? 'CrySense';
    // Responsive circle: fit inside screen minus horizontal padding (32px)
    final circleSize = (MediaQuery.of(context).size.width - 48).clamp(
      0.0,
      220.0,
    );
    final innerSize = circleSize * 0.636; // ~140/220

    return Column(
      children: [
        ClipRect(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, child) => CustomPaint(
              painter: _PulsePainter(
                progress: _ctrl.value,
                color: AppColors.primary,
              ),
              child: child,
            ),
            child: SizedBox(
              width: circleSize,
              height: circleSize,
              child: Center(
                child: Container(
                  width: innerSize,
                  height: innerSize,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.3),
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/images/baby_sleeping.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          widget.hvm.isConnected ? 'Đang lắng nghe' : 'Chưa kết nối',
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.hvm.selectedChild?.name ?? 'Chưa chọn bé theo dõi',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 10),
        if (widget.hvm.isConnected)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$deviceName  •  BLE Online',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

// ─── Pulse painter ───────────────────────────────────────────────────────────
class _PulsePainter extends CustomPainter {
  const _PulsePainter({required this.progress, required this.color});
  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;
    for (var i = 0; i < 3; i++) {
      final phase = (progress + i / 3) % 1.0;
      final radius = maxR * (0.55 + 0.45 * phase);
      final opacity = (1 - phase) * 0.25;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = color.withValues(alpha: opacity)
          ..style = PaintingStyle.fill,
      );
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.progress != progress;
}

class _LatestCryCard extends StatelessWidget {
  const _LatestCryCard({required this.event, required this.onTap});
  final CryEventLocalEntity event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reason = BabyCryReasonLabel.fromCode(event.reason);
    final time = event.occurredAt.toLocal();
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatShortDate(time);
    final hour = localizations.formatTimeOfDay(TimeOfDay.fromDateTime(time));

    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const Icon(Icons.graphic_eq_rounded, color: AppColors.accent),
        title: const Text('Lần khóc gần nhất'),
        subtitle: Text('$date · $hour · ${reason.label}'),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

// ─── Smart suggestion ─────────────────────────────────────────────────────────
class _SmartSuggestion extends StatelessWidget {
  const _SmartSuggestion({this.reason});
  final BabyCryReason? reason;

  String _text(BabyCryReason? r) => switch (r) {
    BabyCryReason.hungry => 'Lần bú gần nhất của bé cách đây bao lâu?',
    BabyCryReason.tired ||
    BabyCryReason.tiredDiscomfort => 'Thử tạo không gian yên tĩnh để bé ngủ.',
    BabyCryReason.bellyPain => 'Nhẹ nhàng xoa bụng hoặc giúp bé ợ hơi.',
    BabyCryReason.lonelyScared =>
      'Bế bé lên và nói chuyện nhẹ nhàng để bé an tâm.',
    BabyCryReason.burping => 'Vỗ lưng nhẹ, giúp bé ợ hơi sau khi bú.',
    BabyCryReason.coldHot => 'Kiểm tra nhiệt độ phòng và quần áo của bé.',
    _ => 'Kiểm tra tã, nhiệt độ và trạng thái của bé.',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('💡', style: TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bạn có thể kiểm tra',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF92400E),
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _text(reason),
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF78350F),
                    fontWeight: FontWeight.w500,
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

// ─── Sound log section ────────────────────────────────────────────────────────
class _SoundLogSection extends StatelessWidget {
  const _SoundLogSection({required this.vm});
  final MonitoringViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Lịch sử sự kiện',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        _FilterTabs(vm: vm),
        const SizedBox(height: 14),
        if (vm.filteredEvents.isEmpty)
          _EmptyLog(filter: vm.filter)
        else
          ..._buildGrouped(context, vm),
      ],
    );
  }

  List<Widget> _buildGrouped(BuildContext ctx, MonitoringViewModel vm) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));

    final today = vm.filteredEvents
        .where((e) => !e.occurredAt.toLocal().isBefore(todayStart))
        .toList();
    final yesterday = vm.filteredEvents
        .where(
          (e) =>
              !e.occurredAt.toLocal().isBefore(yesterdayStart) &&
              e.occurredAt.toLocal().isBefore(todayStart),
        )
        .toList();
    final older = vm.filteredEvents
        .where((e) => e.occurredAt.toLocal().isBefore(yesterdayStart))
        .toList();

    final widgets = <Widget>[];

    void addGroup(String label, List<CryEventLocalEntity> items) {
      if (items.isEmpty) return;
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.5,
            ),
          ),
        ),
      );
      for (final event in items) {
        widgets.add(
          _EventRow(
            event: event,
            childName: vm.childName(event.childId),
            isAssigned: event.childId != null,
            onTap: () => _showEventAssignment(ctx, vm, event),
          ),
        );
        widgets.add(const Divider(height: 1, indent: 56));
      }
    }

    addGroup('Hôm nay', today);
    addGroup('Hôm qua', yesterday);
    addGroup('Trước đó', older);

    return widgets;
  }
}

Future<void> _showEventAssignment(
  BuildContext ctx,
  MonitoringViewModel vm,
  CryEventLocalEntity event,
) async {
  await vm.markRead(event);
  if (!ctx.mounted) return;
  await showModalBottomSheet<void>(
    context: ctx,
    showDragHandle: true,
    builder: (sheetCtx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gán sự kiện',
              style: Theme.of(
                ctx,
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
                if (sheetCtx.mounted) Navigator.pop(sheetCtx);
              },
            ),
            ...vm.childrenList.map(
              (child) => ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  child: Text(child.name.substring(0, 1).toUpperCase()),
                ),
                title: Text(child.name),
                trailing: event.childId == child.id
                    ? const Icon(Icons.check_rounded, color: AppColors.success)
                    : null,
                onTap: () async {
                  await vm.assign(event, child.id);
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ─── Filter tab pills ─────────────────────────────────────────────────────────
class _FilterTabs extends StatelessWidget {
  const _FilterTabs({required this.vm});
  final MonitoringViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: EventFilter.values.map((f) {
        final label = switch (f) {
          EventFilter.unassigned => 'Chưa gán',
          EventFilter.all => 'Tất cả',
          EventFilter.assigned => 'Đã gán',
        };
        final selected = vm.filter == f;
        return ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => vm.setFilter(f),
          showCheckmark: false,
          selectedColor: AppColors.primary,
          backgroundColor: Colors.transparent,
          side: BorderSide(
            color: selected ? AppColors.primary : AppColors.border,
          ),
          shape: const StadiumBorder(),
          labelStyle: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        );
      }).toList(),
    );
  }
}

// ─── Event row ────────────────────────────────────────────────────────────────
class _EventRow extends StatelessWidget {
  const _EventRow({
    required this.event,
    required this.childName,
    required this.isAssigned,
    required this.onTap,
  });
  final CryEventLocalEntity event;
  final String childName;
  final bool isAssigned;
  final VoidCallback onTap;

  static const _reasonEmoji = {
    'hungry': '🍼',
    'tired': '😪',
    'tired_discomfort': '😪',
    'belly_pain': '😣',
    'lonely_scared': '😢',
    'burping': '💨',
    'cold_hot': '🌡️',
    'discomfort': '😖',
    'cry': '😭',
  };

  @override
  Widget build(BuildContext context) {
    final reason = BabyCryReasonLabel.fromCode(event.reason);
    final emoji = _reasonEmoji[event.reason] ?? '👶';
    final time = event.occurredAt.toLocal();
    final timeStr =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

    return InkWell(
      key: ValueKey('event_${event.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: Text(
                timeStr,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            Text(emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    reason.label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isAssigned
                          ? AppColors.primarySoft
                          : const Color(0xFFFFF0ED),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      childName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isAssigned
                            ? AppColors.primary
                            : AppColors.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Empty log ────────────────────────────────────────────────────────────────
class _EmptyLog extends StatelessWidget {
  const _EmptyLog({required this.filter});
  final EventFilter filter;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        const Icon(
          Icons.notifications_none_rounded,
          size: 40,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: 10),
        Text(
          switch (filter) {
            EventFilter.all => 'Chưa có sự kiện',
            EventFilter.unassigned => 'Không có sự kiện chưa gán',
            EventFilter.assigned => 'Không có sự kiện đã gán',
          },
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (filter == EventFilter.all) ...[
          const SizedBox(height: 4),
          const Text(
            'Nhật ký cập nhật khi ESP32 gửi sự kiện khóc.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
      ],
    ),
  );
}
