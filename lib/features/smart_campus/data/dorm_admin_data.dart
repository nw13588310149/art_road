/// 管理端「宿舍管理」的楼栋、房间、床位（`manager/dorm*`）。
library;

class DormManagerRef {
  const DormManagerRef({required this.userId, required this.name});

  final String userId;
  final String name;
}

class DormBuilding {
  const DormBuilding({
    required this.id,
    required this.name,
    this.gender = '',
    this.sort = 0,
    this.floorCount = 0,
    this.roomCount = 0,
    this.bedCount = 0,
    this.occupiedCount = 0,
    this.managers = const <DormManagerRef>[],
  });

  final String id;
  final String name;

  /// '男' / '女'；空串表示不限。
  final String gender;
  final int sort;
  final int floorCount;
  final int roomCount;
  final int bedCount;
  final int occupiedCount;
  final List<DormManagerRef> managers;

  int get freeCount => bedCount - occupiedCount;

  String get genderLabel => gender.isEmpty ? '不限男女' : '$gender生';

  static DormBuilding? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final id = _text(raw['id']);
    if (id.isEmpty) return null;
    final managers = raw['managers'];
    return DormBuilding(
      id: id,
      name: _text(raw['name']),
      gender: _gender(raw['gender']),
      sort: _int(raw['sort']),
      floorCount: _int(raw['floorCount']),
      roomCount: _int(raw['roomCount']),
      bedCount: _int(raw['bedCount']),
      occupiedCount: _int(raw['occupiedCount']),
      managers: [
        if (managers is List)
          for (final m in managers)
            if (m is Map && _text(m['userId']).isNotEmpty)
              DormManagerRef(
                userId: _text(m['userId']),
                name: _text(m['name']),
              ),
      ],
    );
  }

  static List<DormBuilding> parseList(dynamic raw) => [
    if (raw is List)
      for (final item in raw) ?tryParse(item),
  ];
}

class DormBed {
  const DormBed({
    required this.id,
    required this.bedNo,
    this.studentId,
    this.studentName = '',
    this.className = '',
    this.gender = '',
    this.checkInDate = '',
  });

  final String id;
  final int bedNo;

  /// 空床为 null。
  final String? studentId;
  final String studentName;
  final String className;
  final String gender;

  /// yyyy-MM-dd，空床为空串。
  final String checkInDate;

  bool get occupied => studentId != null;

  static DormBed? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final id = _text(raw['id']);
    if (id.isEmpty) return null;
    final student = _text(raw['studentId']);
    return DormBed(
      id: id,
      bedNo: _int(raw['bedNo']),
      studentId: student.isEmpty ? null : student,
      studentName: _text(raw['studentName']),
      className: _text(raw['className']),
      gender: _gender(raw['gender']),
      checkInDate: _text(raw['checkInDate']),
    );
  }
}

class DormRoom {
  const DormRoom({
    required this.id,
    required this.buildingId,
    required this.floorNo,
    required this.name,
    required this.bedCount,
    this.beds = const <DormBed>[],
  });

  final String id;
  final String buildingId;
  final int floorNo;
  final String name;
  final int bedCount;
  final List<DormBed> beds;

  int get occupiedCount => beds.where((b) => b.occupied).length;

  static DormRoom? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final id = _text(raw['id']);
    if (id.isEmpty) return null;
    final beds = raw['beds'];
    final parsed = [
      if (beds is List)
        for (final b in beds) ?DormBed.tryParse(b),
    ]..sort((a, b) => a.bedNo.compareTo(b.bedNo));
    return DormRoom(
      id: id,
      buildingId: _text(raw['buildingId']),
      floorNo: _int(raw['floorNo']),
      name: _text(raw['name']),
      bedCount: raw['bedCount'] == null ? parsed.length : _int(raw['bedCount']),
      beds: parsed,
    );
  }

  static List<DormRoom> parseList(dynamic raw) => [
    if (raw is List)
      for (final item in raw) ?tryParse(item),
  ];
}

/// 分床位时可选的学生：在籍、还没有床位。
class DormStudentOption {
  const DormStudentOption({
    required this.id,
    required this.name,
    this.className = '',
    this.gender = '',
    this.studentNo = '',
  });

  final String id;
  final String name;
  final String className;
  final String gender;
  final String studentNo;

  static DormStudentOption? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final id = _text(raw['id']);
    if (id.isEmpty) return null;
    return DormStudentOption(
      id: id,
      name: _text(raw['name']),
      className: _text(raw['className']),
      gender: _gender(raw['gender']),
      studentNo: _text(raw['studentNo']),
    );
  }
}

class DormStudentPage {
  const DormStudentPage({
    this.records = const <DormStudentOption>[],
    this.total = 0,
    this.current = 1,
    this.pages = 0,
  });

  final List<DormStudentOption> records;
  final int total;
  final int current;
  final int pages;

  static DormStudentPage parse(dynamic raw) {
    if (raw is! Map) return const DormStudentPage();
    final list = raw['records'];
    final records = [
      if (list is List)
        for (final item in list) ?DormStudentOption.tryParse(item),
    ];
    return DormStudentPage(
      records: records,
      total: raw['total'] == null ? records.length : _int(raw['total']),
      current: raw['current'] == null ? 1 : _int(raw['current']),
      pages: _int(raw['pages']),
    );
  }
}

class DormBatchResult {
  const DormBatchResult({this.created = 0, this.skipped = 0});

  final int created;
  final int skipped;

  static DormBatchResult parse(dynamic raw) {
    if (raw is! Map) return const DormBatchResult();
    return DormBatchResult(
      created: _int(raw['created']),
      skipped: _int(raw['skipped']),
    );
  }
}

String _text(Object? raw) {
  final text = raw?.toString().trim() ?? '';
  return text == 'null' ? '' : text;
}

int _int(Object? raw) => raw is num ? raw.toInt() : int.tryParse(_text(raw)) ?? 0;

String _gender(Object? raw) {
  final text = _text(raw);
  return text == '男' || text == '女' ? text : '';
}
