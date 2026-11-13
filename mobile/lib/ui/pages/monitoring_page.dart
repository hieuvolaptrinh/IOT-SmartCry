import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../data/repository/device_repository.dart';
import '../../models/baby_cry_reason.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/home_viewmodel.dart';
import '../../viewmodels/monitoring_viewmodel.dart';
import '../../viewmodels/navigation_viewmodel.dart';

// ─── Confidence thresholds ───────────────────────────────────────────────────
const _kHighConfidence = 0.70;

enum _MonitorState { listening, crying, uncertain }

_MonitorState _stateFrom(MonitoringViewModel vm) {
  final p = vm.livePayload;
  if (!vm.isConnected || p == null || !p.isCry) return _MonitorState.listening;
  return p.confidence >= _kHighConfidence
      ? _MonitorState.crying
      : _MonitorState.uncertain;
}

// ─── Page ────────────────────────────────────────────────────────────────────
class MonitoringPage extends StatelessWidget {
  const MonitoringPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<MonitoringViewModel>();
    final hvm = context.watch<HomeViewModel>();
    final state = _stateFrom(vm);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
        children: [
          _NotificationBar(vm: vm),
          const SizedBox(height: 16),
          _HeroSection(vm: vm, hvm: hvm, state: state),
          const SizedBox(height: 16),
          _QuickActionCard(vm: vm, hvm: hvm),
          const SizedBox(height: 20),
          if (state == _MonitorState.crying) ...[
            _ConfidenceCard(vm: vm),
            const SizedBox(height: 12),
            _SmartSuggestion(reason: vm.livePayload?.reason),
            const SizedBox(height: 12),
            _AssignButtons(vm: vm, hvm: hvm),
            const SizedBox(height: 20),
          ],
          if (state == _MonitorState.uncertain) ...[
            _ObservationCard(),
            const SizedBox(height: 20),
          ],
          _SoundLogSection(vm: vm),
        ],
      ),
    );
  }
}

// ─── Quick Action Card ────────────────────────────────────────────────────────
class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({required this.vm, required this.hvm});
  final MonitoringViewModel vm;
  final HomeViewModel hvm;

  @override
  Widget build(BuildContext context) {
    final isConnected = hvm.isConnected;
    final device = hvm.connectedDevice;
    final deviceName = device?.displayName ?? 'SmartCry-01';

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
                  color: isConnected ? AppColors.success : AppColors.textSecondary,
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
              if (!isConnected)
                TextButton(
                  onPressed: () => hvm.toggleConnection(),
                  child: const Text('Kết nối ngay'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('test_speaker_button'),
            onPressed: () {
              if (isConnected) {
                vm.testSpeaker();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('🔊 Đang phát chuông test trên loa mạch ESP32!'),
                    backgroundColor: AppColors.primary,
                    duration: Duration(seconds: 2),
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('⚠️ Chưa kết nối Bluetooth với ESP32. Hãy bấm "Kết nối ngay"!'),
                    backgroundColor: AppColors.warning,
                    duration: Duration(seconds: 3),
                  ),
                );
              }
            },
            icon: const Icon(Icons.volume_up_rounded, size: 22),
            label: const Text(
              'Test Loa trên Thiết Bị (ESP32)',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: isConnected ? AppColors.primary : AppColors.textSecondary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const SizedBox(width: 10),
          const Icon(Icons.notifications_outlined,
              size: 20, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Thông báo khi bé khóc',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Switch(
            key: const ValueKey('notification_toggle'),
            value: vm.notificationsEnabled,
            onChanged: vm.toggleNotifications,
            activeTrackColor: AppColors.primary,
            activeThumbColor: Colors.white,
          ),
        ],
      ),
    );
  }
}

// ─── Hero section (switches between 3 states) ────────────────────────────────
class _HeroSection extends StatelessWidget {
  const _HeroSection({
    required this.vm,
    required this.hvm,
    required this.state,
  });
  final MonitoringViewModel vm;
  final HomeViewModel hvm;
  final _MonitorState state;

  @override
  Widget build(BuildContext context) {
    return switch (state) {
      _MonitorState.listening => _ListeningHero(hvm: hvm),
      _MonitorState.crying => _CryingHero(vm: vm),
      _MonitorState.uncertain => _UncertainHero(vm: vm),
    };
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
  late final AnimationController _ctrl =
      AnimationController(vsync: this, duration: const Duration(seconds: 2));

  @override
  void initState() {
    super.initState();
    final inTest = WidgetsBinding.instance.runtimeType.toString().contains('Test');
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
    final circleSize = (MediaQuery.of(context).size.width - 48).clamp(0.0, 220.0);
    final innerSize = circleSize * 0.636; // ~140/220

    return Column(
      children: [
        ClipRect(
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, child) => CustomPaint(
              painter: _PulsePainter(
                  progress: _ctrl.value, color: AppColors.primary),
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
                        width: 2),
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
        const Text(
          'Đang lắng nghe',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Không phát hiện tiếng khóc',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 10),
        if (widget.hvm.isConnected)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8, height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$deviceName  •  BLE Online',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

// ─── Crying hero ─────────────────────────────────────────────────────────────
class _CryingHero extends StatelessWidget {
  const _CryingHero({required this.vm});
  final MonitoringViewModel vm;

  @override
  Widget build(BuildContext context) {
    final imgSize = (MediaQuery.of(context).size.width - 48).clamp(0.0, 220.0);
    final time = vm.livePayload?.occurredAt.toLocal();
    final timeStr = time == null
        ? ''
        : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    return Column(
      children: [
        Image.asset('assets/images/baby_crying.png',
            width: imgSize, height: imgSize),
        const SizedBox(height: 14),
        const Text(
          'Bé đang khóc',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        if (timeStr.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            timeStr,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Uncertain hero ──────────────────────────────────────────────────────────
class _UncertainHero extends StatelessWidget {
  const _UncertainHero({required this.vm});
  final MonitoringViewModel vm;

  @override
  Widget build(BuildContext context) {
    final imgSize = (MediaQuery.of(context).size.width - 48).clamp(0.0, 220.0);
    final p = vm.livePayload;
    final pct = p == null ? 0 : (p.confidence * 100).round();
    final label = p?.reason?.label ?? '—';
    return Column(
      children: [
        Image.asset('assets/images/baby_uncertain.png',
            width: imgSize, height: imgSize),
        const SizedBox(height: 14),
        const Text(
          'Chưa chắc chắn',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Có thể là: $label  $pct%',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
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

// ─── Confidence card (crying state) ──────────────────────────────────────────
class _ConfidenceCard extends StatelessWidget {
  const _ConfidenceCard({required this.vm});
  final MonitoringViewModel vm;

  String _confidenceLabel(double c) {
    if (c >= 0.80) return 'Khả năng cao';
    if (c >= 0.65) return 'Khá chắc chắn';
    return 'Có thể là';
  }

  IconData _iconForReason(BabyCryReason? reason) => switch (reason) {
    BabyCryReason.hungry => Icons.local_drink_rounded,
    BabyCryReason.tired || BabyCryReason.tiredDiscomfort => Icons.bedtime_outlined,
    BabyCryReason.bellyPain => Icons.healing_rounded,
    BabyCryReason.burping => Icons.air_rounded,
    BabyCryReason.coldHot => Icons.thermostat_rounded,
    BabyCryReason.lonelyScared => Icons.sentiment_dissatisfied_rounded,
    _ => Icons.child_care_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final p = vm.livePayload!;
    final reason = p.reason ?? BabyCryReason.other;
    final pct = (p.confidence * 100).round();
    final label = _confidenceLabel(p.confidence);

    return Container(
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
              color: const Color(0xFFFFF0ED),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(_iconForReason(p.reason),
                color: AppColors.accent, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  reason.label,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: p.confidence,
                    minHeight: 6,
                    backgroundColor: AppColors.border,
                    valueColor: const AlwaysStoppedAnimation(AppColors.accent),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Column(
            children: [
              Text(
                '$pct%',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: AppColors.accent,
                ),
              ),
              const Text(
                'độ tin cậy',
                style: TextStyle(fontSize: 10, color: AppColors.textSecondary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Smart suggestion ─────────────────────────────────────────────────────────
class _SmartSuggestion extends StatelessWidget {
  const _SmartSuggestion({this.reason});
  final BabyCryReason? reason;

  String _text(BabyCryReason? r) => switch (r) {
    BabyCryReason.hungry =>
      'Lần bú gần nhất của bé cách đây bao lâu?',
    BabyCryReason.tired || BabyCryReason.tiredDiscomfort =>
      'Thử tạo không gian yên tĩnh để bé ngủ.',
    BabyCryReason.bellyPain =>
      'Nhẹ nhàng xoa bụng hoặc giúp bé ợ hơi.',
    BabyCryReason.lonelyScared =>
      'Bế bé lên và nói chuyện nhẹ nhàng để bé an tâm.',
    BabyCryReason.burping =>
      'Vỗ lưng nhẹ, giúp bé ợ hơi sau khi bú.',
    BabyCryReason.coldHot =>
      'Kiểm tra nhiệt độ phòng và quần áo của bé.',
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

// ─── Assign buttons (crying state) ───────────────────────────────────────────
class _AssignButtons extends StatelessWidget {
  const _AssignButtons({required this.vm, required this.hvm});
  final MonitoringViewModel vm;
  final HomeViewModel hvm;

  @override
  Widget build(BuildContext context) {
    final child = hvm.selectedChild;
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: child != null && vm.events.isNotEmpty
                ? () async => vm.assign(vm.events.first, child.id)
                : null,
            icon: const Icon(Icons.person_pin_circle_outlined, size: 18),
            label: Text(child != null
                ? 'Gán cho ${child.name}'
                : 'Chọn bé trước'),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _pickChild(context),
            icon: const Icon(Icons.person_search_outlined, size: 18),
            label: const Text('Chọn bé khác'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickChild(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chọn bé để gán',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              ...vm.childrenList.map((child) => ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      child:
                          Text(child.name.substring(0, 1).toUpperCase()),
                    ),
                    title: Text(child.name),
                    trailing: hvm.selectedChildId == child.id
                        ? const Icon(Icons.check_rounded,
                            color: AppColors.primary)
                        : null,
                    onTap: () {
                      hvm.selectChild(child.id);
                      Navigator.pop(ctx);
                    },
                  )),
              if (vm.childrenList.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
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

// ─── Observation card (uncertain state) ──────────────────────────────────────
class _ObservationCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: const Row(
        children: [
          Text('👁️', style: TextStyle(fontSize: 18)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Hãy quan sát thêm bé trong vài phút.',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF78350F),
              ),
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
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Lịch sử sự kiện',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
          ],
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
        .where((e) => e.occurredAt.toLocal().isAfter(todayStart))
        .toList();
    final yesterday = vm.filteredEvents
        .where((e) =>
            e.occurredAt.toLocal().isAfter(yesterdayStart) &&
            e.occurredAt.toLocal().isBefore(todayStart))
        .toList();
    final older = vm.filteredEvents
        .where((e) => e.occurredAt.toLocal().isBefore(yesterdayStart))
        .toList();

    final widgets = <Widget>[];

    void addGroup(String label, List<CryEvent> items) {
      if (items.isEmpty) return;
      widgets.add(Padding(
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
      ));
      for (final event in items) {
        widgets.add(_EventRow(
          event: event,
          childName: vm.childName(event.childId),
          isAssigned: event.childId != null,
          onTap: () => _onTapEvent(ctx, vm, event),
        ));
        widgets.add(const Divider(height: 1, indent: 56));
      }
    }

    addGroup('Hôm nay', today);
    addGroup('Hôm qua', yesterday);
    addGroup('Trước đó', older);

    return widgets;
  }

  Future<void> _onTapEvent(
    BuildContext ctx,
    MonitoringViewModel vm,
    CryEvent event,
  ) async {
    await vm.markRead(event);
    if (!ctx.mounted) return;
    await showModalBottomSheet<void>(
      context: ctx,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Gán sự kiện',
                style: Theme.of(ctx)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              ListTile(
                leading:
                    const CircleAvatar(child: Icon(Icons.inbox_outlined)),
                title: const Text('Để ở mục chưa gán'),
                trailing: event.childId == null
                    ? const Icon(Icons.check_rounded,
                        color: AppColors.success)
                    : null,
                onTap: () async {
                  await vm.assign(event, null);
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                },
              ),
              ...vm.childrenList.map((child) => ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      child:
                          Text(child.name.substring(0, 1).toUpperCase()),
                    ),
                    title: Text(child.name),
                    trailing: event.childId == child.id
                        ? const Icon(Icons.check_rounded,
                            color: AppColors.success)
                        : null,
                    onTap: () async {
                      await vm.assign(event, child.id);
                      if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                    },
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Filter tab pills ─────────────────────────────────────────────────────────
class _FilterTabs extends StatelessWidget {
  const _FilterTabs({required this.vm});
  final MonitoringViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: EventFilter.values.map((f) {
        final label = switch (f) {
          EventFilter.unassigned => 'Chưa gán',
          EventFilter.all => 'Tất cả',
          EventFilter.assigned => 'Đã gán',
        };
        final selected = vm.filter == f;
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: GestureDetector(
            onTap: () => vm.setFilter(f),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.border,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.textSecondary,
                ),
              ),
            ),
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
  final CryEvent event;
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
    final pct = (event.confidence * 100).round();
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
              child: Text(
                reason.label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Text(
              '$pct%',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
                  color:
                      isAssigned ? AppColors.primary : AppColors.accent,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded,
                size: 18, color: AppColors.textSecondary),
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
        padding:
            const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            const Icon(Icons.notifications_none_rounded,
                size: 40, color: AppColors.textSecondary),
            const SizedBox(height: 10),
            Text(
              filter == EventFilter.unassigned
                  ? 'Không có sự kiện chưa gán'
                  : 'Chưa có sự kiện',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Hệ thống sẽ tự động hiển thị khi ESP32 phát hiện tiếng khóc.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: AppColors.textSecondary, fontSize: 12),
            ),
          ],
        ),
      );
}
