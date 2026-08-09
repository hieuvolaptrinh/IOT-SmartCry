import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/database/app_database.dart';
import '../../models/baby_cry_reason.dart';
import '../../theme/app_theme.dart';
import '../../viewmodels/children_viewmodel.dart';

class ChildrenPage extends StatelessWidget {
  const ChildrenPage({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ChildrenViewModel>();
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
                      'Hồ sơ trẻ',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Quản lý thông tin và lịch sử của từng trẻ',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('add_child'),
                onPressed: () => _showChildForm(context, vm),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Thêm'),
              ),
            ],
          ),
          const SizedBox(height: 22),
          if (vm.children.isEmpty)
            _EmptyChildren(onAdd: () => _showChildForm(context, vm))
          else
            ...vm.children.map((child) {
              final count = vm.eventsFor(child.id).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    key: ValueKey('child_${child.id}'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ChangeNotifierProvider.value(
                          value: vm,
                          child: ChildDetailPage(childId: child.id),
                        ),
                      ),
                    ),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 25,
                            backgroundColor: AppColors.primarySoft,
                            foregroundColor: AppColors.primary,
                            child: Text(
                              child.name.substring(0, 1).toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 13),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  child.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${_ageLabel(child.dateOfBirth)} • $count lần ghi nhận',
                                  style: const TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (action) async {
                              if (action == 'edit') {
                                await _showChildForm(context, vm, child: child);
                              }
                              if (action == 'delete' && context.mounted) {
                                await _confirmDelete(context, vm, child);
                              }
                            },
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
            }),
        ],
      ),
    );
  }

  Future<void> _showChildForm(
    BuildContext context,
    ChildrenViewModel vm, {
    ChildrenData? child,
  }) async {
    final name = TextEditingController(text: child?.name ?? '');
    final notes = TextEditingController(text: child?.notes ?? '');
    DateTime? birthDate = child?.dateOfBirth;
    String? gender = child?.gender;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.viewInsetsOf(context).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  child == null ? 'Thêm hồ sơ trẻ' : 'Chỉnh sửa hồ sơ',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('child_name'),
                  controller: name,
                  autofocus: child == null,
                  decoration: const InputDecoration(
                    labelText: 'Tên của trẻ *',
                    prefixIcon: Icon(Icons.child_care_rounded),
                  ),
                ),
                const SizedBox(height: 12),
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
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Ngày sinh',
                      prefixIcon: Icon(Icons.cake_outlined),
                    ),
                    child: Text(
                      birthDate == null ? 'Chưa chọn' : _dateLabel(birthDate!),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: gender,
                  decoration: const InputDecoration(
                    labelText: 'Giới tính',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'male', child: Text('Bé trai')),
                    DropdownMenuItem(value: 'female', child: Text('Bé gái')),
                    DropdownMenuItem(
                      value: 'other',
                      child: Text('Khác / không xác định'),
                    ),
                  ],
                  onChanged: (value) => gender = value,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notes,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Ghi chú',
                    prefixIcon: Icon(Icons.notes_rounded),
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
                const SizedBox(height: 18),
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
                    child: Text(vm.isSaving ? 'Đang lưu...' : 'Lưu hồ sơ'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Route pop completes before the bottom-sheet reverse animation has fully
    // detached its text fields. Dispose after that transition.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    name.dispose();
    notes.dispose();
  }

  Future<void> _confirmDelete(
    BuildContext context,
    ChildrenViewModel vm,
    ChildrenData child,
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
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) await vm.delete(child.id);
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
    return Scaffold(
      appBar: AppBar(
        title: Text(child.name),
        backgroundColor: AppColors.background,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: AppColors.primarySoft,
                  child: Text(
                    child.name.substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  child.name,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  '${_ageLabel(child.dateOfBirth)} • ${_genderLabel(child.gender)}',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                if (child.notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(child.notes, textAlign: TextAlign.center),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '${events.length} lần phát hiện tiếng khóc',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
          ),
          const SizedBox(height: 10),
          if (counts.isEmpty)
            const Text(
              'Chưa có dữ liệu cho hồ sơ này.',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: counts.entries
                  .map(
                    (entry) =>
                        Chip(label: Text('${entry.key.label}: ${entry.value}')),
                  )
                  .toList(),
            ),
          const SizedBox(height: 18),
          ...events.map(
            (event) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                backgroundColor: AppColors.dangerSoft,
                child: Icon(Icons.graphic_eq_rounded, color: AppColors.danger),
              ),
              title: Text(BabyCryReasonLabel.fromCode(event.reason).label),
              subtitle: Text(
                '${event.deviceNameSnapshot} • ${_dateLabel(event.occurredAt)}',
              ),
              trailing: Text('${(event.confidence * 100).round()}%'),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyChildren extends StatelessWidget {
  const _EmptyChildren({required this.onAdd});
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      children: [
        const Icon(
          Icons.child_care_rounded,
          size: 50,
          color: AppColors.primary,
        ),
        const SizedBox(height: 12),
        const Text(
          'Chưa có hồ sơ trẻ',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        const SizedBox(height: 5),
        const Text(
          'Tạo hồ sơ để phân loại và xem lịch sử tiếng khóc.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Tạo hồ sơ đầu tiên'),
        ),
      ],
    ),
  );
}

String _dateLabel(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
String _ageLabel(DateTime? birthDate) {
  if (birthDate == null) return 'Chưa có ngày sinh';
  final now = DateTime.now();
  var months = (now.year - birthDate.year) * 12 + now.month - birthDate.month;
  if (now.day < birthDate.day) months--;
  if (months < 24) return '${months.clamp(0, 999)} tháng tuổi';
  return '${(months / 12).floor()} tuổi';
}

String _genderLabel(String? gender) => switch (gender) {
  'male' => 'Bé trai',
  'female' => 'Bé gái',
  'other' => 'Khác',
  _ => 'Chưa có giới tính',
};
