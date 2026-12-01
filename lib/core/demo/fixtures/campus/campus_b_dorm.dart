/// 智慧校园 · 管理端「宿舍管理」：楼栋、房间、床位与分床位
/// （`/app/school/v2/manager/dorm*`，契约见 `build/qa/DORM_ADMIN_CONTRACT.md`）。
///
/// 数据在 [DemoDormStore]，查寝、学生「我的宿舍」读同一份；宿管管哪几栋楼
/// 仍由 `staffRoleSave` 的 `dormBuildingIds` 决定，这里只读出来展示。
library;

import '../../data/demo_campus_data.dart';
import '../../data/demo_dorm_store.dart';
import '../../data/demo_marking_data.dart';
import '../../data/demo_staff_roles.dart';
import '../../demo_backend.dart';
import 'campus_b_common.dart';

const String _base = '/app/school/v2/manager';

const _genders = {'男', '女', ''};

void registerCampusBDorm(DemoRouter r) {
  r.post('$_base/dormBuildingList', _buildingList);
  r.post('$_base/dormBuildingSave', _buildingSave);
  r.post('$_base/dormBuildingDelete', _buildingDelete);
  r.post('$_base/dormRoomList', _roomList);
  r.post('$_base/dormRoomSave', _roomSave);
  r.post('$_base/dormRoomDelete', _roomDelete);
  r.post('$_base/dormRoomBatchSave', _roomBatchSave);
  r.post('$_base/dormBedAssign', _bedAssign);
  r.post('$_base/dormUnassignedStudents', _unassignedStudents);
}

void _requireManager(DemoRequest req) {
  if (!req.account.role.managesSchool) {
    throw const DemoApiException('需要宿舍管理权限', code: 403);
  }
}

// ── 出参 ──────────────────────────────────────────────────────────────

Map<String, dynamic> _buildingJson(Map<String, dynamic> b) {
  final id = '${b['id']}';
  final rooms = DemoDormStore.roomsOf(id);
  var beds = 0;
  var occupied = 0;
  for (final r in rooms) {
    for (final bed in DemoDormStore.bedsOf(r)) {
      beds++;
      if (DemoDormStore.personOf(bed) != null) occupied++;
    }
  }
  return <String, dynamic>{
    'id': id,
    'name': b['name'],
    'gender': b['gender'] ?? '',
    'sort': demoDormBuildingSort(b),
    'floorCount': {for (final r in rooms) r['floorNo']}.length,
    'roomCount': rooms.length,
    'bedCount': beds,
    'occupiedCount': occupied,
    'managers': [
      for (final s in DemoCampusData.staff)
        if (DemoStaffRoleStore.of(s) case final roles
            when roles.has('dormManager') &&
                roles.dormBuildingIds.contains(id))
          <String, dynamic>{'userId': s.userId, 'name': s.name},
    ],
  };
}

Map<String, dynamic> _bedJson(Map<String, dynamic> bed) {
  final index = DemoDormStore.personOf(bed);
  final p = index == null ? null : DemoMarkingData.instance.person(index);
  return <String, dynamic>{
    'id': '${bed['id']}',
    'bedNo': (bed['bedNo'] as num).toInt(),
    'studentId': p == null ? null : cbStudentId(p),
    'studentName': p?.name ?? '',
    'className': p == null ? '' : cbStr(cbHomeClassOf(p)?['name']),
    'gender': p?.gender ?? '',
    'checkInDate': p == null ? '' : cbStr(bed['checkInDate']),
  };
}

Map<String, dynamic> _roomJson(Map<String, dynamic> room) {
  final beds = [...DemoDormStore.bedsOf(room)]
    ..sort((a, b) => (a['bedNo'] as num).compareTo(b['bedNo'] as num));
  return <String, dynamic>{
    'id': '${room['id']}',
    'buildingId': '${room['buildingId']}',
    'floorNo': (room['floorNo'] as num).toInt(),
    'name': '${room['name']}',
    'bedCount': beds.length,
    'beds': [for (final bed in beds) _bedJson(bed)],
  };
}

// ── 楼栋 ──────────────────────────────────────────────────────────────

Object? _buildingList(DemoRequest req) {
  _requireManager(req);
  return [
    for (final ref in demoDormBuildings)
      _buildingJson(DemoDormStore.building(ref.id)!),
  ];
}

Map<String, dynamic> _requireBuilding(String id) {
  final building = id.isEmpty ? null : DemoDormStore.building(id);
  if (building == null) {
    throw const DemoApiException('楼栋不存在', code: 404);
  }
  return building;
}

Object? _buildingSave(DemoRequest req) {
  _requireManager(req);
  final id = req.str('id');
  final name = req.str('name');
  if (name.isEmpty) {
    throw const DemoApiException('请填写楼栋名称', code: 400);
  }
  if (name.runes.length > 50) {
    throw const DemoApiException('楼栋名称不能超过 50 个字', code: 400);
  }
  final gender = req.str('gender');
  if (!_genders.contains(gender)) {
    throw const DemoApiException('性别只能是男、女或不限', code: 400);
  }
  final sort = req.intOf('sort');
  final existing = id.isEmpty ? null : _requireBuilding(id);
  final duplicate = DemoDormStore.buildings().any(
    (b) => '${b['name']}' == name && '${b['id']}' != id,
  );
  if (duplicate) {
    throw const DemoApiException('已有同名楼栋', code: 409);
  }
  final building =
      existing ??
      () {
        final created = <String, dynamic>{'id': DemoDormStore.nextId('7')};
        DemoDormStore.buildings().add(created);
        return created;
      }();
  building
    ..['name'] = name
    ..['gender'] = gender
    ..['sort'] = sort;
  DemoDormStore.save();
  return _buildingJson(building);
}

Object? _buildingDelete(DemoRequest req) {
  _requireManager(req);
  final building = _requireBuilding(req.str('id'));
  final id = '${building['id']}';
  final rooms = DemoDormStore.roomsOf(id);
  final occupied = rooms.any(
    (r) => DemoDormStore.bedsOf(r).any((b) => DemoDormStore.personOf(b) != null),
  );
  if (occupied) {
    throw const DemoApiException('楼里还有学生入住，先把学生迁出', code: 409);
  }
  DemoDormStore.rooms().removeWhere((r) => '${r['buildingId']}' == id);
  DemoDormStore.buildings().remove(building);
  DemoDormStore.save();
  DemoStaffRoleStore.dropBuilding(id);
  return true;
}

// ── 房间 ──────────────────────────────────────────────────────────────

List<Map<String, dynamic>> _sortedRooms(String buildingId) =>
    DemoDormStore.roomsOf(buildingId)..sort(DemoDormStore.compareRooms);

Object? _roomList(DemoRequest req) {
  _requireManager(req);
  final building = _requireBuilding(req.str('buildingId'));
  return [for (final r in _sortedRooms('${building['id']}')) _roomJson(r)];
}

int _floorNo(DemoRequest req, String key) {
  final floor = req.intOf(key);
  if (floor < 1 || floor > 50) {
    throw const DemoApiException('楼层在 1 至 50 之间', code: 400);
  }
  return floor;
}

int _bedCount(DemoRequest req) {
  final count = req.intOf('bedCount');
  if (count < 1 || count > 12) {
    throw const DemoApiException('每间 1 至 12 张床', code: 400);
  }
  return count;
}

Map<String, dynamic> _requireRoom(String id) {
  final room = id.isEmpty ? null : DemoDormStore.room(id);
  if (room == null) {
    throw const DemoApiException('房间不存在', code: 404);
  }
  return room;
}

Object? _roomSave(DemoRequest req) {
  _requireManager(req);
  final id = req.str('id');
  final existing = id.isEmpty ? null : _requireRoom(id);
  final buildingId = existing == null
      ? '${_requireBuilding(req.str('buildingId'))['id']}'
      : '${existing['buildingId']}';
  final floorNo = _floorNo(req, 'floorNo');
  final name = req.str('name');
  if (name.isEmpty) {
    throw const DemoApiException('请填写房号', code: 400);
  }
  if (name.runes.length > 20) {
    throw const DemoApiException('房号不能超过 20 个字', code: 400);
  }
  final bedCount = _bedCount(req);
  final duplicate = DemoDormStore.roomsOf(
    buildingId,
  ).any((r) => '${r['name']}' == name && '${r['id']}' != id);
  if (duplicate) {
    throw const DemoApiException('这栋楼已有这个房号', code: 409);
  }

  if (existing == null) {
    final room = DemoDormStore.newRoom(
      id: DemoDormStore.nextId('8'),
      buildingId: buildingId,
      floorNo: floorNo,
      name: name,
      bedCount: bedCount,
    );
    DemoDormStore.rooms().add(room);
    DemoDormStore.save();
    return _roomJson(room);
  }

  final beds = DemoDormStore.bedsOf(existing);
  final removed = beds.where((b) => (b['bedNo'] as num) > bedCount).toList();
  if (removed.any((b) => DemoDormStore.personOf(b) != null)) {
    throw const DemoApiException('要减少的床位上还有学生，先迁出', code: 409);
  }
  beds.removeWhere(removed.contains);
  final top = beds.fold<int>(
    0,
    (m, b) => (b['bedNo'] as num).toInt() > m ? (b['bedNo'] as num).toInt() : m,
  );
  for (var n = top + 1; n <= bedCount; n++) {
    beds.add(<String, dynamic>{
      'id': '${existing['id']}-$n',
      'bedNo': n,
      'personIndex': null,
      'checkInDate': '',
    });
  }
  existing
    ..['floorNo'] = floorNo
    ..['name'] = name;
  DemoDormStore.save();
  return _roomJson(existing);
}

Object? _roomDelete(DemoRequest req) {
  _requireManager(req);
  final room = _requireRoom(req.str('id'));
  if (DemoDormStore.bedsOf(room).any((b) => DemoDormStore.personOf(b) != null)) {
    throw const DemoApiException('房间里还有学生，先迁出', code: 409);
  }
  DemoDormStore.rooms().remove(room);
  DemoDormStore.save();
  return true;
}

Object? _roomBatchSave(DemoRequest req) {
  _requireManager(req);
  final buildingId = '${_requireBuilding(req.str('buildingId'))['id']}';
  final from = _floorNo(req, 'floorFrom');
  final to = _floorNo(req, 'floorTo');
  if (from > to) {
    throw const DemoApiException('起始楼层不能高于结束楼层', code: 400);
  }
  final perFloor = req.intOf('roomsPerFloor');
  if (perFloor < 1 || perFloor > 40) {
    throw const DemoApiException('每层 1 至 40 间', code: 400);
  }
  final bedCount = _bedCount(req);
  if ((to - from + 1) * perFloor > 400) {
    throw const DemoApiException('一次最多建 400 间', code: 400);
  }
  final names = {
    for (final r in DemoDormStore.roomsOf(buildingId)) '${r['name']}',
  };
  var created = 0;
  var skipped = 0;
  for (var floor = from; floor <= to; floor++) {
    for (var i = 1; i <= perFloor; i++) {
      final name = '${floor * 100 + i}';
      if (!names.add(name)) {
        skipped++;
        continue;
      }
      DemoDormStore.rooms().add(
        DemoDormStore.newRoom(
          id: DemoDormStore.nextId('8'),
          buildingId: buildingId,
          floorNo: floor,
          name: name,
          bedCount: bedCount,
        ),
      );
      created++;
    }
  }
  DemoDormStore.save();
  return <String, dynamic>{'created': created, 'skipped': skipped};
}

// ── 床位 ──────────────────────────────────────────────────────────────

Object? _bedAssign(DemoRequest req) {
  _requireManager(req);
  final bedId = req.str('bedId');
  final found = bedId.isEmpty ? null : DemoDormStore.bed(bedId);
  if (found == null) {
    throw const DemoApiException('床位不存在', code: 404);
  }
  final studentId = req.str('studentId');
  if (studentId.isEmpty) {
    found.bed
      ..['personIndex'] = null
      ..['checkInDate'] = '';
    DemoDormStore.save();
    return _roomJson(found.room);
  }
  final p = cbPerson(studentId);
  if (p == null) {
    throw const DemoApiException('学生不存在', code: 404);
  }
  if (!cbIsActive(p)) {
    throw const DemoApiException('只有在籍学生可以入住', code: 400);
  }
  final previous = DemoDormStore.bedOfPerson(p.index);
  if (previous != null && !identical(previous, found.bed)) {
    previous
      ..['personIndex'] = null
      ..['checkInDate'] = '';
  }
  found.bed
    ..['personIndex'] = p.index
    ..['checkInDate'] = DemoDormStore.today();
  DemoDormStore.save();
  return _roomJson(found.room);
}

Object? _unassignedStudents(DemoRequest req) {
  _requireManager(req);
  final keyword = req.str('keyword');
  final classId = req.str('classId');
  final gender = req.str('gender');
  final size = req.size > 100 ? 100 : req.size;
  final rows = <Map<String, dynamic>>[];
  for (final p in cbPersons) {
    if (!cbIsActive(p) || DemoDormStore.bedOfPerson(p.index) != null) continue;
    if (gender.isNotEmpty && p.gender != gender) continue;
    final home = cbHomeClassOf(p);
    if (classId.isNotEmpty && cbStr(home?['id']) != classId) continue;
    final no = cbStudentNo(p);
    if (keyword.isNotEmpty &&
        !p.name.contains(keyword) &&
        !no.contains(keyword)) {
      continue;
    }
    rows.add(<String, dynamic>{
      'id': cbStudentId(p),
      'name': p.name,
      'className': cbStr(home?['name']),
      'gender': p.gender,
      'studentNo': no,
    });
  }
  return demoPage(rows, req, size: size);
}
