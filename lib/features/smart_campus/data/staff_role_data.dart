/// 教职任职（`manager/staffRoleDetail` / `staffRoleSave` 的返回）。
///
/// 能不能收回、能授予哪些角色都以接口为准，客户端只照着显示。
library;

class StaffRoleEntry {
  const StaffRoleEntry({
    required this.role,
    required this.name,
    this.source = '',
    this.sourceName = '',
    this.revocable = false,
    this.lockedReason = '',
  });

  /// `teacher` / `dormManager` / `admissionsTeacher` / `admin` / `principal`。
  final String role;
  final String name;

  /// `legacy`（机构端带来的）或 `local`（本校授予的）；可授予的角色为空。
  final String source;
  final String sourceName;
  final bool revocable;
  final String lockedReason;

  factory StaffRoleEntry.fromJson(Map<String, dynamic> json) => StaffRoleEntry(
    role: _text(json['role']),
    name: _text(json['name']),
    source: _text(json['source']),
    sourceName: _text(json['sourceName']),
    revocable: json['revocable'] == true,
    lockedReason: _text(json['lockedReason']),
  );
}

class StaffLeaderSubject {
  const StaffLeaderSubject({
    required this.id,
    required this.name,
    required this.leading,
  });

  final int id;
  final String name;
  final bool leading;

  factory StaffLeaderSubject.fromJson(Map<String, dynamic> json) =>
      StaffLeaderSubject(
        id: int.tryParse(_text(json['id'])) ?? 0,
        name: _text(json['name']),
        leading: json['leading'] == true,
      );
}

class StaffDormBuilding {
  const StaffDormBuilding({
    required this.id,
    required this.name,
    required this.managed,
  });

  final String id;
  final String name;
  final bool managed;

  factory StaffDormBuilding.fromJson(Map<String, dynamic> json) =>
      StaffDormBuilding(
        id: _text(json['id']),
        name: _text(json['name']),
        managed: json['managed'] == true,
      );
}

class StaffRoleDetail {
  const StaffRoleDetail({
    required this.teacherId,
    required this.name,
    this.workNo = '',
    this.roles = const <StaffRoleEntry>[],
    this.grantable = const <StaffRoleEntry>[],
    this.subjects = const <StaffLeaderSubject>[],
    this.buildings = const <StaffDormBuilding>[],
  });

  final String teacherId;
  final String name;
  final String workNo;

  /// 现有角色，按 校长、管理员、任课老师、宿管、招生老师 排序。
  final List<StaffRoleEntry> roles;

  /// 调用者还能给他加的角色。
  final List<StaffRoleEntry> grantable;
  final List<StaffLeaderSubject> subjects;
  final List<StaffDormBuilding> buildings;

  StaffRoleEntry? held(String role) {
    for (final entry in roles) {
      if (entry.role == role) return entry;
    }
    return null;
  }

  bool canGrant(String role) => grantable.any((entry) => entry.role == role);

  /// 现有角色在前、可授予的在后，各自保持接口给的顺序。
  List<StaffRoleEntry> get options => [...roles, ...grantable];

  static StaffRoleDetail? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final json = Map<String, dynamic>.from(raw);
    final teacherId = _text(json['teacherId']);
    if (teacherId.isEmpty) return null;
    return StaffRoleDetail(
      teacherId: teacherId,
      name: _text(json['name']),
      workNo: _text(json['workNo']),
      roles: _maps(json['roles']).map(StaffRoleEntry.fromJson).toList(),
      grantable: _maps(json['grantable']).map(StaffRoleEntry.fromJson).toList(),
      subjects: _maps(
        json['subjects'],
      ).map(StaffLeaderSubject.fromJson).toList(),
      buildings: _maps(
        json['buildings'],
      ).map(StaffDormBuilding.fromJson).toList(),
    );
  }
}

String _text(Object? raw) {
  final text = raw?.toString().trim() ?? '';
  return text == 'null' ? '' : text;
}

List<Map<String, dynamic>> _maps(Object? raw) => [
  if (raw is List)
    for (final item in raw)
      if (item is Map) Map<String, dynamic>.from(item),
];
