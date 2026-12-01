/// 宿舍楼、房间、床位的演示数据，管理端「宿舍管理」在这里改。
///
/// 种子取自 [DemoCampusData.seedBeds]：女生公寓1号楼（61）、男生公寓2号楼（62），
/// 每间 4 床，有人住的楼层补齐到每层 5 间，再往上留一层空房间。查寝、学生的
/// 「我的宿舍」、任职设置里的楼栋都从这里读，管理端改完别处马上看到。
library;

import '../demo_clock.dart';
import '../demo_store.dart';
import 'demo_campus_data.dart';

abstract final class DemoDormStore {
  static const _key = 'org:dorm_layout';

  /// 种子里的两栋楼；宿管马红梅没在管理端改过任职时管的就是它们。
  static const seedBuildingIds = <String>['61', '62'];

  static const _roomsPerSeedFloor = 5;
  static const _seedBedsPerRoom = 4;

  static int _revision = 0;
  static Object? _cacheOwner;
  static int _cacheRevision = -1;
  static List<DemoDormBed> _cache = const <DemoDormBed>[];

  static Map<String, dynamic> _data() => DemoStore.map(_key, _seed);

  static List<Map<String, dynamic>> _rows(
    Map<String, dynamic> owner,
    String field,
  ) {
    final raw = owner[field];
    if (raw is List<Map<String, dynamic>>) return raw;
    final rows = <Map<String, dynamic>>[
      if (raw is List)
        for (final item in raw)
          if (item is Map) Map<String, dynamic>.from(item),
    ];
    owner[field] = rows;
    return rows;
  }

  static List<Map<String, dynamic>> buildings() => _rows(_data(), 'buildings');

  static List<Map<String, dynamic>> rooms() => _rows(_data(), 'rooms');

  static List<Map<String, dynamic>> bedsOf(Map<String, dynamic> room) =>
      _rows(room, 'beds');

  static Map<String, dynamic>? building(String id) {
    for (final b in buildings()) {
      if ('${b['id']}' == id) return b;
    }
    return null;
  }

  static Map<String, dynamic>? room(String id) {
    for (final r in rooms()) {
      if ('${r['id']}' == id) return r;
    }
    return null;
  }

  static List<Map<String, dynamic>> roomsOf(String buildingId) => [
    for (final r in rooms())
      if ('${r['buildingId']}' == buildingId) r,
  ];

  /// 床位和它所在的房间。
  static ({Map<String, dynamic> room, Map<String, dynamic> bed})? bed(
    String id,
  ) {
    for (final r in rooms()) {
      for (final b in bedsOf(r)) {
        if ('${b['id']}' == id) return (room: r, bed: b);
      }
    }
    return null;
  }

  static int? personOf(Map<String, dynamic> bed) {
    final raw = bed['personIndex'];
    return raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
  }

  /// 这名学生现在的床位。
  static Map<String, dynamic>? bedOfPerson(int personIndex) {
    for (final r in rooms()) {
      for (final b in bedsOf(r)) {
        if (personOf(b) == personIndex) return b;
      }
    }
    return null;
  }

  static String nextId(String prefix) {
    final data = _data();
    final seq = ((data['seq'] as num?)?.toInt() ?? 1000) + 1;
    data['seq'] = seq;
    return '$prefix$seq';
  }

  static void save() {
    _revision++;
    DemoStore.save(_key);
  }

  static String today() {
    final d = DemoClock.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  /// 数字房号按数值排，其余按字面。
  static int compareRoomName(String a, String b) {
    final x = int.tryParse(a);
    final y = int.tryParse(b);
    if (x != null && y != null) return x.compareTo(y);
    if (x != null) return -1;
    if (y != null) return 1;
    return a.compareTo(b);
  }

  static int compareRooms(Map<String, dynamic> a, Map<String, dynamic> b) {
    final floor = (a['floorNo'] as num).compareTo(b['floorNo'] as num);
    return floor != 0
        ? floor
        : compareRoomName('${a['name']}', '${b['name']}');
  }

  /// 有人住的床位（查寝等模块读的形状）；写入后重新生成。
  static List<DemoDormBed> occupiedBeds() {
    final data = _data();
    if (identical(data, _cacheOwner) && _cacheRevision == _revision) {
      return _cache;
    }
    final names = {for (final b in buildings()) '${b['id']}': '${b['name']}'};
    final sorted = [...rooms()]..sort(compareRooms);
    final result = <DemoDormBed>[];
    for (final r in sorted) {
      final buildingId = '${r['buildingId']}';
      for (final b in bedsOf(r)) {
        final person = personOf(b);
        if (person == null) continue;
        result.add(
          DemoDormBed(
            buildingId: buildingId,
            building: names[buildingId] ?? '',
            floor: '${r['floorNo']}层',
            room: '${r['name']}',
            bed: (b['bedNo'] as num).toInt(),
            personIndex: person,
          ),
        );
      }
    }
    _cacheOwner = data;
    _cacheRevision = _revision;
    _cache = List.unmodifiable(result);
    return _cache;
  }

  static Map<String, dynamic> newRoom({
    required String id,
    required String buildingId,
    required int floorNo,
    required String name,
    required int bedCount,
  }) => <String, dynamic>{
    'id': id,
    'buildingId': buildingId,
    'floorNo': floorNo,
    'name': name,
    'beds': [
      for (var n = 1; n <= bedCount; n++)
        <String, dynamic>{
          'id': '$id-$n',
          'bedNo': n,
          'personIndex': null,
          'checkInDate': '',
        },
    ],
  };

  static Map<String, dynamic> _seed() {
    final seedBeds = DemoCampusData.seedBeds();
    final checkIn = DemoClock.now().subtract(const Duration(days: 96));
    String two(int v) => v.toString().padLeft(2, '0');
    final checkInDate =
        '${checkIn.year}-${two(checkIn.month)}-${two(checkIn.day)}';
    final buildings = <Map<String, dynamic>>[
      {'id': '61', 'name': '女生公寓1号楼', 'gender': '女', 'sort': 1},
      {'id': '62', 'name': '男生公寓2号楼', 'gender': '男', 'sort': 2},
    ];
    final rooms = <Map<String, dynamic>>[];
    for (final b in buildings) {
      final id = '${b['id']}';
      final mine = seedBeds.where((bed) => bed.buildingId == id).toList();
      var topFloor = 0;
      for (final bed in mine) {
        final floor = int.tryParse(bed.floor.replaceAll('层', '')) ?? 1;
        if (floor > topFloor) topFloor = floor;
      }
      for (var floor = 1; floor <= topFloor + 1; floor++) {
        for (var i = 1; i <= _roomsPerSeedFloor; i++) {
          final name = '$floor${two(i)}';
          final room = newRoom(
            id: '$id$name',
            buildingId: id,
            floorNo: floor,
            name: name,
            bedCount: _seedBedsPerRoom,
          );
          for (final bed in bedsOf(room)) {
            bed['id'] = '$id$name${bed['bedNo']}';
            for (final s in mine) {
              if (s.room == name && s.bed == bed['bedNo']) {
                bed['personIndex'] = s.personIndex;
                bed['checkInDate'] = checkInDate;
              }
            }
          }
          rooms.add(room);
        }
      }
    }
    return <String, dynamic>{
      'buildings': buildings,
      'rooms': rooms,
      'seq': 1000,
    };
  }
}
