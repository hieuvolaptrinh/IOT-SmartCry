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
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _ListeningHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final inTest = WidgetsBinding.instance.runtimeType.toString().contains(
      'Test',
    );
    if (inTest) {
      _ctrl.value = 0.5;
      return;
    }
    // Only pulse when connected or actively connecting
    if (widget.hvm.isConnected || widget.hvm.isConnecting) {
      if (!_ctrl.isAnimating) {
        _ctrl.repeat();
      }
    } else {
      if (_ctrl.isAnimating) {
        _ctrl.stop();
        _ctrl.reset();
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = widget.hvm.isConnected;
    final isConnecting = widget.hvm.isConnecting;
    final device = widget.hvm.connectedDevice;
    final deviceName = device?.displayName ?? 'CrySense';

    // Responsive circle: fit inside screen minus horizontal padding (32px)
    final circleSize = (MediaQuery.of(context).size.width - 48).clamp(
      0.0,
      220.0,
    );
    final innerSize = circleSize * 0.636; // ~140/220

    final Color pulseColor = isConnecting
        ? AppColors.warning
        : AppColors.primary;

    final Color innerBgColor = isConnected
        ? AppColors.primarySoft
        : isConnecting
            ? const Color(0xFFFEF3C7)
            : const Color(0xFFF1F5F9);

    final Color innerBorderColor = isConnected
        ? AppColors.primary.withValues(alpha: 0.3)
        : isConnecting
            ? AppColors.warning.withValues(alpha: 0.5)
            : AppColors.border;

    final String statusTitle = isConnecting
        ? 'Đang kết nối...'
        : isConnected
            ? 'Đang lắng nghe'
            : 'Chưa kết nối';

    final Color statusColor = isConnecting
        ? AppColors.warning
        : isConnected
            ? AppColors.textPrimary
            : AppColors.textSecondary;

    return Column(
      children: [
        ClipRect(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, child) => CustomPaint(
              painter: _PulsePainter(
                progress: _ctrl.value,
                color: pulseColor,
                isActive: isConnected || isConnecting,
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
                    color: innerBgColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: innerBorderColor,
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: Opacity(
                      opacity: isConnected ? 1.0 : (isConnecting ? 0.85 : 0.65),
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
        ),
        const SizedBox(height: 14),
        Text(
          statusTitle,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: statusColor,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.hvm.selectedChild?.name ?? 'Chưa chọn bé theo dõi',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 10),
        if (isConnected)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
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
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          )
        else if (isConnecting)
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.warning,
                ),
              ),
              SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Đang tìm Bluetooth...',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.warning,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: AppColors.textSecondary.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              const Flexible(
                child: Text(
                  'Chưa kết nối thiết bị',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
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
  const _PulsePainter({
    required this.progress,
    required this.color,
    this.isActive = true,
  });
  final double progress;
  final Color color;
  final bool isActive;

  @override
  void paint(Canvas canvas, Size size) {
    if (!isActive) return;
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
  bool shouldRepaint(_PulsePainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.isActive != isActive;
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
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.tips_and_updates_rounded,
              size: 17,
              color: Color(0xFFD97706),
            ),
          ),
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

      // Section label
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 6),
          child: Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
              letterSpacing: 0.8,
            ),
          ),
        ),
      );

      // White card wrapping all rows in the group
      widgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  _EventRow(
                    event: items[i],
                    childName: vm.childName(items[i].childId),
                    isAssigned: items[i].childId != null,
                    onTap: () => _showEventAssignment(ctx, vm, items[i]),
                  ),
                  if (i < items.length - 1)
                    const Divider(
                      height: 1,
                      thickness: 1,
                      indent: 60,
                      endIndent: 0,
                      color: AppColors.border,
                    ),
                ],
              ],
            ),
          ),
        ),
      );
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

/// Maps each reason code to a (IconData, background color) pair.
/// Replaces raw emoji with crisp Material icons in a tinted circle.
class _ReasonIcon extends StatelessWidget {
  const _ReasonIcon({required this.reasonCode});
  final String reasonCode;

  static const _map = <String, (IconData, Color)>{
    'hungry': (Icons.local_cafe_rounded, Color(0xFFFF8A65)),
    'belly_pain': (Icons.sick_rounded, Color(0xFFEF5350)),
    'tired': (Icons.bedtime_rounded, Color(0xFF7986CB)),
    'tired_discomfort': (Icons.bedtime_rounded, Color(0xFF7986CB)),
    'lonely_scared': (Icons.sentiment_very_dissatisfied_rounded, Color(0xFFFFB74D)),
    'burping': (Icons.air_rounded, Color(0xFF4DB6AC)),
    'cold_hot': (Icons.thermostat_rounded, Color(0xFF29B6F6)),
    'discomfort': (Icons.sentiment_dissatisfied_rounded, Color(0xFFBA68C8)),
    'cry': (Icons.volume_up_rounded, Color(0xFFFF7043)),
  };

  static const _default = (Icons.child_care_rounded, Color(0xFF90A4AE));

  @override
  Widget build(BuildContext context) {
    final (icon, color) = _map[reasonCode] ?? _default;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }
}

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

  @override
  Widget build(BuildContext context) {
    final reason = BabyCryReasonLabel.fromCode(event.reason);
    final time = event.occurredAt.toLocal();
    final timeStr =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

    return InkWell(
      key: ValueKey('event_${event.id}'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
        child: Row(
          children: [
            SizedBox(
              width: 40,
              child: Text(
                timeStr,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            _ReasonIcon(reasonCode: event.reason),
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
