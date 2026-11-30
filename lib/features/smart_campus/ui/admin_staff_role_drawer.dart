import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';

import '../../../core/network/api_failure.dart';
import '../data/staff_role_data.dart';
import '../state/staff_role_controller.dart';

/// 管理端「教师管理」里一位教职的任职设置：角色、教学组长科目、宿管楼栋。
///
/// 能不能收回、能授予什么都以接口返回为准；保存成功返回 true，调用方刷新名册。
Future<bool?> showStaffRoleDrawer(
  BuildContext context, {
  required String teacherId,
  required String name,
}) {
  return showAppDrawer<bool>(
    context: context,
    builder: (_) => StaffRoleDrawer(teacherId: teacherId, name: name),
  );
}

class StaffRoleDrawer extends ConsumerWidget {
  const StaffRoleDrawer({
    super.key,
    required this.teacherId,
    required this.name,
  });

  final String teacherId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = staffRoleControllerProvider(teacherId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final detail = state.detail;
    final subtitle = detail == null
        ? name
        : [detail.name, if (detail.workNo.isNotEmpty) detail.workNo].join(' · ');

    return AppDrawer(
      title: '任职设置',
      subtitle: subtitle,
      actions: detail == null
          ? const <Widget>[]
          : [
              AppButton(
                label: '取消',
                variant: AppButtonVariant.secondary,
                size: AppButtonSize.sm,
                onTap: state.saving ? null : () => Navigator.of(context).pop(),
              ),
              AppButton(
                label: '保存',
                size: AppButtonSize.sm,
                loading: state.saving,
                onTap: state.dirty && !state.saving
                    ? () => _save(context, ref)
                    : null,
              ),
            ],
      child: _body(state, controller),
    );
  }

  Widget _body(StaffRoleState state, StaffRoleController controller) {
    final detail = state.detail;
    if (detail == null) {
      if (state.loading) {
        return const AppSkeletonText(lines: 6);
      }
      final error = state.error;
      if (isForbiddenError(error)) {
        return AppForbiddenState(description: error.toString());
      }
      return AppErrorState(
        title: '任职信息加载失败',
        description: error?.toString(),
        onRetry: controller.load,
      );
    }
    final teaches = state.roles.contains('teacher');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '角色', note: '保存后立即生效'),
        const SizedBox(height: AppSpace.s8),
        for (final entry in detail.options)
          _RoleRow(
            entry: entry,
            held: detail.held(entry.role) != null,
            checked: state.roles.contains(entry.role),
            enabled: state.canToggle(entry.role),
            onChanged: () => controller.toggleRole(entry.role),
          ),
        const SizedBox(height: AppSpace.s20),
        const AppSectionTitle(title: '教学组长科目', note: '班主任在班级管理里设置'),
        const SizedBox(height: AppSpace.s8),
        Wrap(
          spacing: AppSpace.s8,
          runSpacing: AppSpace.s8,
          children: [
            for (final subject in detail.subjects)
              AppChip(
                label: subject.name,
                selected: state.leaderSubjectIds.contains(subject.id),
                enabled: teaches && !state.saving,
                onTap: () => controller.toggleSubject(subject.id),
              ),
          ],
        ),
        if (!teaches) ...[
          const SizedBox(height: AppSpace.s4),
          Text('组长科目只能设给任课老师', style: AppText.caption12),
        ],
        const SizedBox(height: AppSpace.s20),
        const AppSectionTitle(title: '宿管楼栋', note: '选了楼栋会一并带上宿管角色'),
        const SizedBox(height: AppSpace.s8),
        if (detail.buildings.isEmpty)
          Text('本校还没有宿舍楼', style: AppText.caption12)
        else
          Wrap(
            spacing: AppSpace.s8,
            runSpacing: AppSpace.s8,
            children: [
              for (final building in detail.buildings)
                AppChip(
                  label: building.name,
                  selected: state.dormBuildingIds.contains(building.id),
                  enabled:
                      !state.saving &&
                      (state.roles.contains('dormManager') ||
                          state.canToggle('dormManager')),
                  onTap: () => controller.toggleBuilding(building.id),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _save(BuildContext context, WidgetRef ref) async {
    final provider = staffRoleControllerProvider(teacherId);
    final state = ref.read(provider);
    final removed = state.removedRoles;
    if (removed.isNotEmpty) {
      final labels = removed.map((r) => '「${r.name}」').join('');
      final dorm = removed.any((r) => r.role == 'dormManager');
      final confirmed = await showAppConfirm(
        context: context,
        title: '收回角色',
        message:
            '将收回${state.detail?.name ?? name}的$labels角色'
            '${dorm ? '，所管宿舍楼一并清空' : ''}，保存后立即生效。',
        danger: true,
      );
      if (!confirmed || !context.mounted) return;
    }
    final error = await ref.read(provider.notifier).save();
    if (!context.mounted) return;
    if (error != null) {
      AppToast.showError(context, error);
      return;
    }
    AppToast.showSuccess(context, '任职设置已保存');
    Navigator.of(context).pop(true);
  }
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({
    required this.entry,
    required this.held,
    required this.checked,
    required this.enabled,
    required this.onChanged,
  });

  final StaffRoleEntry entry;
  final bool held;
  final bool checked;
  final bool enabled;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final locked = held && !entry.revocable;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AppCheckbox(
            value: checked,
            label: entry.name,
            enabled: enabled,
            onChanged: enabled ? (_) => onChanged() : null,
          ),
          const SizedBox(width: AppSpace.s8),
          if (held && entry.sourceName.isNotEmpty)
            AppTag(label: entry.sourceName),
          if (locked && entry.lockedReason.isNotEmpty) ...[
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text(
                entry.lockedReason,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption12,
              ),
            ),
          ] else
            const Spacer(),
        ],
      ),
    );
  }
}
