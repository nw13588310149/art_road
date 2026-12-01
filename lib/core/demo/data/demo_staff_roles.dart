/// 教职任职的演示数据：角色（带来源）、教学组长科目、所管宿舍楼。
///
/// 种子按 [DemoCampusData.staff] 生成：任课老师、校长是机构端带来的角色，宿管、
/// 管理员、招生老师是本校授予的。只有在管理端保存过的教职才写进 [DemoStore]，
/// 没改过的人在名册里的身份标签和以前完全一样。
library;

import '../demo_store.dart';
import 'demo_campus_data.dart';
import 'demo_dorm_store.dart';

/// 后端认识的教职角色，按 校长、管理员、任课老师、宿管、招生老师 排序。
const demoStaffRoleOrder = <String>[
  'principal',
  'admin',
  'teacher',
  'dormManager',
  'admissionsTeacher',
];

const demoStaffRoleNames = <String, String>{
  'principal': '校长',
  'admin': '管理员',
  'teacher': '任课老师',
  'dormManager': '宿管',
  'admissionsTeacher': '招生老师',
};

/// 可设教学组长的科目，id 与 `subjectList` 一致。
const demoStaffSubjects = <({int id, String name})>[
  (id: 38, name: '素描'),
  (id: 39, name: '色彩'),
  (id: 40, name: '速写'),
  (id: 41, name: '美术常识'),
  (id: 42, name: '文化课'),
];

/// 本校宿舍楼，id 与查寝接口的 `buildingId` 一致；管理端「宿舍管理」可增删。
List<({String id, String name})> get demoDormBuildings {
  final rows = [...DemoDormStore.buildings()]
    ..sort((a, b) {
      final sort = demoDormBuildingSort(a).compareTo(demoDormBuildingSort(b));
      return sort != 0 ? sort : '${a['name']}'.compareTo('${b['name']}');
    });
  return [for (final b in rows) (id: '${b['id']}', name: '${b['name']}')];
}

int demoDormBuildingSort(Map<String, dynamic> building) =>
    (building['sort'] as num?)?.toInt() ?? 0;

class DemoStaffRoles {
  const DemoStaffRoles({
    required this.roles,
    required this.leaderSubjectIds,
    required this.dormBuildingIds,
  });

  /// 角色 → 来源（`legacy` 机构端 / `local` 本校）。
  final Map<String, String> roles;
  final List<int> leaderSubjectIds;
  final List<String> dormBuildingIds;

  bool has(String role) => roles.containsKey(role);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'roles': [
      for (final role in demoStaffRoleOrder)
        if (roles[role] case final source?)
          <String, dynamic>{'role': role, 'source': source},
    ],
    'leaderSubjectIds': leaderSubjectIds,
    'dormBuildingIds': dormBuildingIds,
  };

  static DemoStaffRoles fromJson(Map<String, dynamic> json) {
    final roles = <String, String>{};
    for (final item in (json['roles'] as List? ?? const [])) {
      if (item is Map) {
        roles['${item['role']}'] = '${item['source']}';
      }
    }
    return DemoStaffRoles(
      roles: roles,
      leaderSubjectIds: [
        for (final id in (json['leaderSubjectIds'] as List? ?? const []))
          ?int.tryParse('$id'),
      ],
      dormBuildingIds: [
        for (final id in (json['dormBuildingIds'] as List? ?? const [])) '$id',
      ],
    );
  }
}

abstract final class DemoStaffRoleStore {
  static const _key = 'org:staff_roles';

  static Map<String, dynamic> _overrides() =>
      DemoStore.map(_key, () => <String, dynamic>{});

  static DemoStaffRoles seedOf(DemoCampusStaff s) {
    final roles = <String, String>{
      if (s.roles.contains('principal')) 'principal': 'legacy',
      if (s.roles.contains('admin')) 'admin': 'local',
      if (s.subject.isNotEmpty) 'teacher': 'legacy',
      if (s.roles.contains('dormManager')) 'dormManager': 'local',
      if (s.roles.contains('admissionsTeacher')) 'admissionsTeacher': 'local',
    };
    final subjectId = demoStaffSubjects
        .where((subject) => subject.name == s.subject)
        .firstOrNull
        ?.id;
    return DemoStaffRoles(
      roles: roles,
      leaderSubjectIds: [
        if (s.isGroupLeader && subjectId != null) subjectId,
      ],
      dormBuildingIds: [
        if (s.roles.contains('dormManager'))
          for (final id in DemoDormStore.seedBuildingIds)
            if (DemoDormStore.building(id) != null) id,
      ],
    );
  }

  /// 删楼时把它从每位宿管的楼栋里拿掉（种子里的由 [seedOf] 按现存楼栋过滤）。
  static void dropBuilding(String id) {
    final overrides = _overrides();
    var changed = false;
    for (final entry in overrides.entries) {
      final value = entry.value;
      if (value is! Map) continue;
      final ids = value['dormBuildingIds'];
      if (ids is List && ids.any((b) => '$b' == id)) {
        value['dormBuildingIds'] = [
          for (final b in ids)
            if ('$b' != id) '$b',
        ];
        changed = true;
      }
    }
    if (changed) DemoStore.save(_key);
  }

  /// 在管理端保存过任职的教职。
  static bool isEdited(String userId) => _overrides().containsKey(userId);

  static DemoStaffRoles of(DemoCampusStaff s) {
    final saved = _overrides()[s.userId];
    if (saved is Map) {
      return DemoStaffRoles.fromJson(Map<String, dynamic>.from(saved));
    }
    return seedOf(s);
  }

  static void save(DemoCampusStaff s, DemoStaffRoles value) {
    _overrides()[s.userId] = value.toJson();
    DemoStore.save(_key);
  }
}
