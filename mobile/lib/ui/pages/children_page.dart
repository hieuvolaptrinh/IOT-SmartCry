import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/local/entities/child_local_entity.dart';
import '../../data/local/entities/cry_event_local_entity.dart';
import '../../models/baby_cry_reason.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/children_viewmodel.dart';
import '../../viewmodels/home_viewmodel.dart';

class ChildrenPage extends StatelessWidget {
  const ChildrenPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildrenViewModel>();
    final home = context.watch<HomeViewModel>();
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 112),
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Các bé',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Quản lý và theo dõi từng bé.',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (vm.children.isEmpty) ...[
            _EmptyChildrenCard(onAdd: () => showChildForm(context, vm)),
            const SizedBox(height: 16),
          ] else ...[
            ...vm.children.map((child) => _ChildCard(
                  child: child,
                  events: vm.eventsFor(child.id),
                  isSelected: home.selectedChildId == child.id,
                  onSelect: () => home.selectChild(child.id),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ChangeNotifierProvider.value(
                        value: vm,
                        child: ChildDetailPage(childId: child.id),
                      ),
                    ),
                  ),
                  onEdit: () => showChildForm(context, vm, child: child),
                  onDelete: () => confirmDelete(context, vm, child),
                )),
            const SizedBox(height: 6),
          ],
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const ValueKey('add_child'),
              onPressed: () => showChildForm(context, vm),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text(
                'Thêm bé',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          const _EmpathyIllustration(),
        ],
      ),
    );
  }

  static Future<void> showChildForm(
    BuildContext context,
    ChildrenViewModel vm, {
    ChildLocalEntity? child,
  }) async {
    final name = TextEditingController(text: child?.name ?? '');
    final notes = TextEditingController(text: child?.notes ?? '');
    DateTime? birthDate = child?.dateOfBirth;
    String gender = child?.gender ?? 'female';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  child == null ? 'Thêm bé' : 'Chỉnh sửa hồ sơ',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Tên bé',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('child_name'),
                  controller: name,
                  autofocus: child == null,
                  decoration: InputDecoration(
                    hintText: 'Nhập tên bé',
                    hintStyle: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Ngày sinh',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final selected = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                      initialDate: birthDate ?? DateTime.now(),
                    );
                    if (selected != null) {
                      setModalState(() => birthDate = selected);
                    }
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          birthDate == null
                              ? 'Chọn ngày sinh'
                              : _dateLabel(birthDate!),
                          style: TextStyle(
                            color: birthDate == null
                                ? AppColors.textSecondary
                                : AppColors.textPrimary,
                            fontSize: 14,
                          ),
                        ),
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Giới tính',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _GenderOption(
                      label: 'Bé trai',
                      isSelected: gender == 'male',
                      onTap: () => setModalState(() => gender = 'male'),
                    ),
                    const SizedBox(width: 8),
                    _GenderOption(
                      label: 'Bé gái',
                      isSelected: gender == 'female',
                      onTap: () => setModalState(() => gender = 'female'),
                    ),
                    const SizedBox(width: 8),
                    _GenderOption(
                      label: 'Khác',
                      isSelected: gender == 'other',
                      onTap: () => setModalState(() => gender = 'other'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Ghi chú (không bắt buộc)',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: notes,
                  minLines: 2,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Thêm ghi chú...',
                    hintStyle: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 13,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
                if (vm.errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    vm.errorMessage!,
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const ValueKey('save_child'),
                    onPressed: vm.isSaving
                        ? null
                        : () async {
                            final success = await vm.save(
                              id: child?.id,
                              name: name.text,
                              dateOfBirth: birthDate,
                              gender: gender,
                              notes: notes.text,
                            );
                            if (success && sheetContext.mounted) {
                              Navigator.pop(sheetContext);
                            }
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      vm.isSaving ? 'Đang lưu...' : 'Lưu hồ sơ',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text(
                      'Hủy',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await Future<void>.delayed(const Duration(milliseconds: 350));
    name.dispose();
    notes.dispose();
  }

  static Future<bool> confirmDelete(
    BuildContext context,
    ChildrenViewModel vm,
    ChildLocalEntity child,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xóa hồ sơ?'),
        content: Text(
          'Các sự kiện của ${child.name} sẽ được chuyển về mục chưa gán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await vm.delete(child.id);
      return true;
    }
    return false;
  }
}

class _GenderOption extends StatelessWidget {
  const _GenderOption({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ChildCard extends StatelessWidget {
  const _ChildCard({
    required this.child,
    required this.events,
    required this.isSelected,
    required this.onSelect,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final ChildLocalEntity child;
  final List<CryEventLocalEntity> events;
  final bool isSelected;
  final VoidCallback onSelect;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isGirl = child.gender == 'female';
    final isBoy = child.gender == 'male';
    final initial = child.name.isNotEmpty
        ? child.name.substring(0, 1).toUpperCase()
        : 'B';

    final reasonCounts = <String, int>{};
    for (final e in events) {
      reasonCounts[e.reason] = (reasonCounts[e.reason] ?? 0) + 1;
    }
    String? mostCommonReason;
    var maxCount = 0;
    reasonCounts.forEach((reason, count) {
      if (count > maxCount) {
        maxCount = count;
        mostCommonReason = reason;
      }
    });

    final commonLabel = mostCommonReason != null
        ? BabyCryReasonLabel.fromCode(mostCommonReason!).label
        : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: ValueKey('child_${child.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isGirl
                        ? const Color(0xFFFFF0ED)
                        : const Color(0xFFEFF6FF),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: isGirl
                          ? AppColors.accent
                          : AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              child.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isGirl) ...[
                            const SizedBox(width: 4),
                            const Text(
                              '♀',
                              style: TextStyle(
                                color: Color(0xFFEC4899),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ] else if (isBoy) ...[
                            const SizedBox(width: 4),
                            const Text(
                              '♂',
                              style: TextStyle(
                                color: Color(0xFF0284C7),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _ageLabel(child.dateOfBirth),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      TextButton.icon(
                        key: ValueKey('track_child_${child.id}'),
                        onPressed: isSelected ? null : onSelect,
                        icon: Icon(isSelected ? Icons.check : Icons.person_add_alt_1),
                        label: Text(isSelected ? 'Đang theo dõi' : 'Theo dõi bé này'),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        events.isEmpty
                            ? 'Chưa có ghi nhận khóc'
                            : commonLabel != null
                                ? '${events.length} lần khóc · Thường gặp: $commonLabel'
                                : '${events.length} lần khóc',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (action) {
                    if (action == 'edit') onEdit();
                    if (action == 'delete') onDelete();
                  },
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    color: AppColors.textSecondary,
                  ),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text('Chỉnh sửa'),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Xóa hồ sơ'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyChildrenCard extends StatelessWidget {
  const _EmptyChildrenCard({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.child_care_rounded,
            size: 48,
            color: AppColors.primary,
          ),
          const SizedBox(height: 10),
          const Text(
            'Chưa có hồ sơ trẻ',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 4),
          const Text(
            'Thêm bé để phân loại và theo dõi các tín hiệu tiếng khóc theo từng em bé.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _EmpathyIllustration extends StatelessWidget {
  const _EmpathyIllustration();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Image.asset(
          'assets/images/baby_crawling.png',
          height: 135,
          fit: BoxFit.contain,
        ),
        const SizedBox(height: 12),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            'Mỗi em bé đều có cách riêng để kể chuyện.\nCrySense giúp bạn lắng nghe và hiểu bé hơn.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
              height: 1.45,
            ),
          ),
        ),
      ],
    );
  }
}

class ChildDetailPage extends StatelessWidget {
  const ChildDetailPage({required this.childId, super.key});
  final int childId;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildrenViewModel>();
    final child = vm.children.where((item) => item.id == childId).firstOrNull;
    if (child == null) {
      return const Scaffold(
        body: Center(child: Text('Hồ sơ không còn tồn tại.')),
      );
    }
    final events = vm.eventsFor(childId);
    final counts = <BabyCryReason, int>{};
    for (final event in events) {
      final reason = BabyCryReasonLabel.fromCode(event.reason);
      counts[reason] = (counts[reason] ?? 0) + 1;
    }

    final isGirl = child.gender == 'female';
    final isBoy = child.gender == 'male';

    BabyCryReason? topReason;
    var maxCount = 0;
    counts.forEach((reason, count) {
      if (count > maxCount) {
        maxCount = count;
        topReason = reason;
      }
    });

    final topReasonEvents = events.where((e) => e.reason == topReason?.code);
    final timeSlots = <String, int>{};
    for (final e in topReasonEvents) {
      final hour = e.occurredAt.toLocal().hour;
      final slot = switch (hour) {
        >= 5 && < 11 => 'buổi sáng',
        >= 11 && < 14 => 'buổi trưa',
        >= 14 && < 18 => 'buổi chiều',
        >= 18 && < 22 => 'buổi tối',
        _ => 'ban đêm',
      };
      timeSlots[slot] = (timeSlots[slot] ?? 0) + 1;
    }
    String? commonTime;
    var maxSlotCount = 0;
    timeSlots.forEach((slot, c) {
      if (c > maxSlotCount) {
        maxSlotCount = c;
        commonTime = slot;
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          child.name,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        backgroundColor: AppColors.background,
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_vert_rounded,
              color: AppColors.textSecondary,
            ),
            onSelected: (action) async {
              if (action == 'edit' && context.mounted) {
                await ChildrenPage.showChildForm(context, vm, child: child);
              }
              if (action == 'delete' && context.mounted) {
                final deleted =
                    await ChildrenPage.confirmDelete(context, vm, child);
                if (deleted && context.mounted) {
                  Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Chỉnh sửa')),
              PopupMenuItem(value: 'delete', child: Text('Xóa hồ sơ')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: isGirl
                      ? const Color(0xFFFFF0ED)
                      : const Color(0xFFEFF6FF),
                  child: Text(
                    child.name.isNotEmpty
                        ? child.name.substring(0, 1).toUpperCase()
                        : 'B',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: isGirl
                          ? AppColors.accent
                          : AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            child.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (isGirl)
                            const Text(
                              ' ♀',
                              style: TextStyle(
                                color: Color(0xFFEC4899),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            )
                          else if (isBoy)
                            const Text(
                              ' ♂',
                              style: TextStyle(
                                color: Color(0xFF0284C7),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          const Text('  🧡', style: TextStyle(fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _ageLabel(child.dateOfBirth),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${events.length} lần khóc được ghi nhận',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Image.asset(
                  'assets/images/baby_profile_mini.png',
                  width: 58,
                  height: 58,
                  fit: BoxFit.contain,
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'Bé thường khóc vì điều gì?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          if (events.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'Chưa có dữ liệu tiếng khóc cho hồ sơ này.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            )
          else ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: _buildReasonBars(counts, events.length),
              ),
            ),
            const SizedBox(height: 12),
            if (topReason != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFDBEAFE)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.bar_chart_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        commonTime != null
                            ? 'Bé ${child.name} khóc vì ${topReason!.label.toLowerCase()} nhiều nhất, thường vào $commonTime.'
                            : 'Bé ${child.name} khóc vì ${topReason!.label.toLowerCase()} nhiều nhất.',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 22),
          const Text(
            'Lịch sử của bé',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          if (events.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: const Text(
                'Chưa có lịch sử sự kiện nào được ghi nhận cho bé.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            )
          else
            ..._buildTimeline(events),
        ],
      ),
    );
  }

  List<Widget> _buildReasonBars(
    Map<BabyCryReason, int> counts,
    int totalCount,
  ) {
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return sorted.map((entry) {
      final pct = (entry.value / totalCount * 100).round();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 86,
              child: Text(
                entry.key.label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: entry.value / totalCount,
                  minHeight: 8,
                  backgroundColor: const Color(0xFFE2E8F0),
                  valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 38,
              child: Text(
                '$pct%',
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _buildTimeline(List<CryEventLocalEntity> events) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));

    final today = events
        .where((e) => e.occurredAt.toLocal().isAfter(todayStart))
        .toList();
    final yesterday = events
        .where((e) =>
            e.occurredAt.toLocal().isAfter(yesterdayStart) &&
            e.occurredAt.toLocal().isBefore(todayStart))
        .toList();
    final older = events
        .where((e) => e.occurredAt.toLocal().isBefore(yesterdayStart))
        .toList();

    final widgets = <Widget>[];

    void addGroup(String label, List<CryEventLocalEntity> items) {
      if (items.isEmpty) return;
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.textSecondary,
          ),
        ),
      ));
      for (final event in items) {
        widgets.add(_TimelineItem(event: event));
      }
    }

    addGroup('Hôm nay', today);
    addGroup('Hôm qua', yesterday);
    addGroup('Trước đó', older);

    return widgets;
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.event});
  final CryEventLocalEntity event;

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

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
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
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              reason.label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}

String _dateLabel(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

String _ageLabel(DateTime? birthDate) {
  if (birthDate == null) return 'Chưa có ngày sinh';
  final now = DateTime.now();
  var months = (now.year - birthDate.year) * 12 + now.month - birthDate.month;
  if (now.day < birthDate.day) months--;
  if (months < 24) return '${months.clamp(0, 999)} tháng';
  return '${(months / 12).floor()} tuổi';
}
