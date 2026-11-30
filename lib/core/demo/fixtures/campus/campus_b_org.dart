/// 智慧校园 · 管理端的组织接口：教职任职（`staffRoleDetail` / `staffRoleSave`）。
///
/// 规则与新后端 `OrgMemberAdminService` 一致：只有校长能授予、收回管理员和校长；
/// 不能收回自己的管理权限；机构端带来的角色只读；全校至少保留一位管理者。
library;

import '../../data/demo_campus_data.dart';
import '../../data/demo_staff_roles.dart';
import '../../demo_accounts.dart';
import '../../demo_backend.dart';
import 'campus_b_common.dart';

const String _base = '/app/school/v2/manager';

const _managerRoles = {'admin', 'principal'};

void registerCampusBOrg(DemoRouter r) {
  r.post('$_base/staffRoleDetail', _staffRoleDetail);
  r.post('$_base/staffRoleSave', _staffRoleSave);
}

void _requireManager(DemoRequest req) {
  if (!req.account.role.managesSchool) {
    throw const DemoApiException('没有权限执行此操作', code: 403);
  }
}

DemoCampusStaff _targetStaff(DemoRequest req) {
  final staff = cbStaff(req.str('teacherId'));
  if (staff == null) {
    throw const DemoApiException('教师不存在', code: 404);
  }
  return staff;
}

String _callerUserId(DemoRequest req) {
  final account = req.account;
  return DemoCampusData.staffByUserId(account.userId)?.userId ??
      account.userId;
}

Map<String, dynamic> _detailJson(DemoRequest req, DemoCampusStaff s) {
  final value = DemoStaffRoleStore.of(s);
  final byPrincipal = req.account.role == DemoRole.principal;
  final self = s.userId == _callerUserId(req);
  String lockedReason(String role, String source) {
    if (source == 'legacy') return '请在机构端修改';
    if (_managerRoles.contains(role)) {
      if (self) return '不能收回自己的管理权限';
      if (!byPrincipal) return '只有校长能修改';
    }
    return '';
  }

  return <String, dynamic>{
    'teacherId': s.userId,
    'name': s.name,
    'workNo': cbStaffNo(s),
    'roles': [
      for (final role in demoStaffRoleOrder)
        if (value.roles[role] case final source?)
          () {
            final reason = lockedReason(role, source);
            return <String, dynamic>{
              'role': role,
              'name': demoStaffRoleNames[role],
              'source': source,
              'sourceName': source == 'legacy' ? '机构端' : '本校',
              'revocable': reason.isEmpty,
              'lockedReason': reason,
            };
          }(),
    ],
    'grantable': [
      for (final role in demoStaffRoleOrder)
        if (!value.has(role) && (byPrincipal || !_managerRoles.contains(role)))
          <String, dynamic>{'role': role, 'name': demoStaffRoleNames[role]},
    ],
    'subjects': [
      for (final subject in demoStaffSubjects)
        <String, dynamic>{
          'id': subject.id,
          'name': subject.name,
          'leading': value.leaderSubjectIds.contains(subject.id),
        },
    ],
    'buildings': [
      for (final building in demoDormBuildings)
        <String, dynamic>{
          'id': building.id,
          'name': building.name,
          'managed': value.dormBuildingIds.contains(building.id),
        },
    ],
  };
}

Object? _staffRoleDetail(DemoRequest req) {
  _requireManager(req);
  return _detailJson(req, _targetStaff(req));
}

/// 数组或逗号串；没传返回 null（这一项不改）。
List<String>? _listParam(DemoRequest req, String key, String label) {
  if (!req.bodyMap.containsKey(key)) return null;
  final raw = req.bodyMap[key];
  if (raw == null) return null;
  if (raw is List) {
    return [
      for (final item in raw)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
  if (raw is String) {
    return [
      for (final item in raw.split(','))
        if (item.trim().isNotEmpty) item.trim(),
    ];
  }
  throw DemoApiException('$label格式不正确', code: 400);
}

Object? _staffRoleSave(DemoRequest req) {
  _requireManager(req);
  final roles = _listParam(req, 'roles', '角色');
  final subjectIds = _listParam(req, 'leaderSubjectIds', '组长科目');
  final buildingIds = _listParam(req, 'dormBuildingIds', '宿舍楼');

  if (roles != null &&
      roles.any((role) => !demoStaffRoleOrder.contains(role))) {
    throw const DemoApiException('角色不正确', code: 400);
  }
  if ((roles?.length ?? 0) > 10) {
    throw const DemoApiException('角色最多 10 个', code: 400);
  }
  if ((subjectIds?.length ?? 0) > 20) {
    throw const DemoApiException('组长科目最多 20 个', code: 400);
  }
  if ((buildingIds?.length ?? 0) > 50) {
    throw const DemoApiException('宿舍楼最多 50 个', code: 400);
  }
  final subjects = <int>[
    for (final id in subjectIds ?? const <String>[])
      demoStaffSubjects
              .where((s) => '${s.id}' == id)
              .firstOrNull
              ?.id ??
          (throw const DemoApiException('科目不存在', code: 400)),
  ];
  if (buildingIds != null &&
      buildingIds.any((id) => !demoDormBuildings.any((b) => b.id == id))) {
    throw const DemoApiException('宿舍楼不存在', code: 400);
  }

  final staff = _targetStaff(req);
  final current = DemoStaffRoleStore.of(staff);
  final next = <String, String>{
    if (roles == null)
      ...current.roles
    else
      for (final role in demoStaffRoleOrder)
        if (roles.contains(role)) role: current.roles[role] ?? 'local',
  };
  if (buildingIds != null && buildingIds.isNotEmpty) {
    next.putIfAbsent('dormManager', () => 'local');
  }
  if (next.isEmpty) {
    throw const DemoApiException('至少保留一个角色', code: 400);
  }

  final changedManager = {
    for (final role in _managerRoles)
      if (current.has(role) != next.containsKey(role)) role,
  };
  final self = staff.userId == _callerUserId(req);
  if (self && changedManager.any((role) => current.has(role))) {
    throw const DemoApiException('不能收回自己的管理权限', code: 400);
  }
  if (changedManager.isNotEmpty && req.account.role != DemoRole.principal) {
    throw const DemoApiException('只有校长能设置管理员和校长', code: 403);
  }
  for (final role in demoStaffRoleOrder) {
    if (current.roles[role] == 'legacy' && !next.containsKey(role)) {
      throw DemoApiException(
        '${demoStaffRoleNames[role]}是机构端带来的角色，请在机构端修改',
        code: 400,
      );
    }
  }
  if (subjects.isNotEmpty && !next.containsKey('teacher')) {
    throw const DemoApiException('组长科目只能设给任课老师', code: 400);
  }

  final managersLeft = DemoCampusData.staff.where((s) {
    final roleSet = s.userId == staff.userId
        ? next.keys.toSet()
        : DemoStaffRoleStore.of(s).roles.keys.toSet();
    return roleSet.intersection(_managerRoles).isNotEmpty;
  });
  if (managersLeft.isEmpty) {
    throw const DemoApiException('本校至少要保留一位在职的校长或管理员', code: 400);
  }

  final leaderIds = subjectIds != null
      ? subjects
      : (next.containsKey('teacher')
            ? current.leaderSubjectIds
            : const <int>[]);
  final dormIds = !next.containsKey('dormManager')
      ? const <String>[]
      : (buildingIds ?? current.dormBuildingIds);
  DemoStaffRoleStore.save(
    staff,
    DemoStaffRoles(
      roles: next,
      leaderSubjectIds: leaderIds,
      dormBuildingIds: dormIds,
    ),
  );
  return _detailJson(req, staff);
}
