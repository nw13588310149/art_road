import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../data/manager_org_repository.dart';
import '../data/staff_role_data.dart';

@immutable
class StaffRoleState {
  const StaffRoleState({
    this.loading = true,
    this.error,
    this.detail,
    this.roles = const <String>{},
    this.leaderSubjectIds = const <int>{},
    this.dormBuildingIds = const <String>{},
    this.saving = false,
  });

  final bool loading;
  final ApiFailure? error;
  final StaffRoleDetail? detail;

  /// 正在编辑的选择，保存时整体提交。
  final Set<String> roles;
  final Set<int> leaderSubjectIds;
  final Set<String> dormBuildingIds;
  final bool saving;

  /// 原来有、现在去掉了的角色（保存前要确认）。
  List<StaffRoleEntry> get removedRoles => [
    for (final entry in detail?.roles ?? const <StaffRoleEntry>[])
      if (!roles.contains(entry.role)) entry,
  ];

  bool get dirty {
    final d = detail;
    if (d == null) return false;
    return !setEquals(roles, {for (final r in d.roles) r.role}) ||
        !setEquals(leaderSubjectIds, {
          for (final s in d.subjects)
            if (s.leading) s.id,
        }) ||
        !setEquals(dormBuildingIds, {
          for (final b in d.buildings)
            if (b.managed) b.id,
        });
  }

  /// 能不能勾选 / 取消这个角色：现有且可收回，或接口说可以授予。
  bool canToggle(String role) {
    final d = detail;
    if (d == null || saving) return false;
    final held = d.held(role);
    return held != null ? held.revocable : d.canGrant(role);
  }

  StaffRoleState copyWith({
    bool? loading,
    ApiFailure? error,
    bool clearError = false,
    StaffRoleDetail? detail,
    Set<String>? roles,
    Set<int>? leaderSubjectIds,
    Set<String>? dormBuildingIds,
    bool? saving,
  }) {
    return StaffRoleState(
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
      detail: detail ?? this.detail,
      roles: roles ?? this.roles,
      leaderSubjectIds: leaderSubjectIds ?? this.leaderSubjectIds,
      dormBuildingIds: dormBuildingIds ?? this.dormBuildingIds,
      saving: saving ?? this.saving,
    );
  }
}

final staffRoleControllerProvider = StateNotifierProvider.autoDispose
    .family<StaffRoleController, StaffRoleState, String>(
      (ref, teacherId) => StaffRoleController(
        repository: ref.watch(managerOrgRepositoryProvider),
        teacherId: teacherId,
      )..load(),
    );

/// 一位教职的任职设置：加载接口给的现状，本地编辑勾选，保存时整体替换。
class StaffRoleController extends StateNotifier<StaffRoleState> {
  StaffRoleController({
    required ManagerOrgRepository repository,
    required this.teacherId,
  }) : _repository = repository,
       super(const StaffRoleState());

  final ManagerOrgRepository _repository;
  final String teacherId;

  Future<void> load() async {
    state = state.copyWith(loading: true, clearError: true);
    final resp = await _repository.staffRoleDetail(teacherId: teacherId);
    if (!mounted) return;
    final detail = resp.isSuccess ? StaffRoleDetail.tryParse(resp.data) : null;
    if (detail == null) {
      state = state.copyWith(
        loading: false,
        error: resp.isSuccess
            ? const ApiFailure('任职信息格式不正确')
            : ApiFailure.from(resp),
      );
      return;
    }
    _apply(detail);
  }

  void _apply(StaffRoleDetail detail) {
    state = StaffRoleState(
      loading: false,
      detail: detail,
      roles: {for (final r in detail.roles) r.role},
      leaderSubjectIds: {
        for (final s in detail.subjects)
          if (s.leading) s.id,
      },
      dormBuildingIds: {
        for (final b in detail.buildings)
          if (b.managed) b.id,
      },
    );
  }

  void toggleRole(String role) {
    if (!state.canToggle(role)) return;
    final roles = {...state.roles};
    if (!roles.remove(role)) {
      roles.add(role);
      state = state.copyWith(roles: roles);
      return;
    }
    state = state.copyWith(
      roles: roles,
      leaderSubjectIds: role == 'teacher' ? const <int>{} : null,
      dormBuildingIds: role == 'dormManager' ? const <String>{} : null,
    );
  }

  /// 组长科目只能设给任课老师。
  void toggleSubject(int id) {
    if (state.saving || !state.roles.contains('teacher')) return;
    final ids = {...state.leaderSubjectIds};
    if (!ids.remove(id)) ids.add(id);
    state = state.copyWith(leaderSubjectIds: ids);
  }

  /// 选了楼栋就带上宿管角色（接口也是这么联动的）。
  void toggleBuilding(String id) {
    if (state.saving) return;
    final ids = {...state.dormBuildingIds};
    if (ids.remove(id)) {
      state = state.copyWith(dormBuildingIds: ids);
      return;
    }
    final roles = {...state.roles};
    if (!roles.contains('dormManager')) {
      if (!state.canToggle('dormManager')) return;
      roles.add('dormManager');
    }
    ids.add(id);
    state = state.copyWith(roles: roles, dormBuildingIds: ids);
  }

  /// 保存成功返回 null，失败返回接口文案。
  Future<String?> save() async {
    final detail = state.detail;
    if (detail == null || state.saving) return null;
    state = state.copyWith(saving: true);
    final order = [for (final entry in detail.options) entry.role];
    final resp = await _repository.staffRoleSave(
      teacherId: teacherId,
      roles: [
        for (final role in order)
          if (state.roles.contains(role)) role,
      ],
      leaderSubjectIds: [
        for (final s in detail.subjects)
          if (state.leaderSubjectIds.contains(s.id)) s.id,
      ],
      dormBuildingIds: [
        for (final b in detail.buildings)
          if (state.dormBuildingIds.contains(b.id)) b.id,
      ],
    );
    if (!mounted) return null;
    final saved = resp.isSuccess ? StaffRoleDetail.tryParse(resp.data) : null;
    if (saved == null) {
      state = state.copyWith(saving: false);
      return resp.isSuccess ? '保存结果格式不正确' : resp.displayMsg;
    }
    _apply(saved);
    return null;
  }
}
