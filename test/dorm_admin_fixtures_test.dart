import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/data/demo_dorm_store.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';

const _buildings = '/app/school/v2/manager/dormBuildingList';
const _buildingSave = '/app/school/v2/manager/dormBuildingSave';
const _buildingDelete = '/app/school/v2/manager/dormBuildingDelete';
const _rooms = '/app/school/v2/manager/dormRoomList';
const _roomSave = '/app/school/v2/manager/dormRoomSave';
const _roomDelete = '/app/school/v2/manager/dormRoomDelete';
const _batch = '/app/school/v2/manager/dormRoomBatchSave';
const _assign = '/app/school/v2/manager/dormBedAssign';
const _unassigned = '/app/school/v2/manager/dormUnassignedStudents';

Future<dynamic> _call(
  String path,
  DemoAccount account, [
  Map<String, dynamic> body = const <String, dynamic>{},
]) async {
  final match = DemoBackend.platform.match('POST', path);
  expect(match, isNotNull, reason: '$path should be registered');
  return match!.handler(
    DemoRequest(
      method: 'POST',
      path: path,
      query: const <String, dynamic>{},
      body: body,
      headers: <String, dynamic>{'app-token': account.token},
      pathParams: match.params,
    ),
  );
}

Matcher _apiError(int code, String message) => throwsA(
  isA<DemoApiException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', message),
);

void main() {
  setUpAll(registerDemoFixtures);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await DemoStore.init();
    await DemoStore.reset();
  });

  const admin = DemoAccounts.admin;
  const principal = DemoAccounts.principal;
  const teacher = DemoAccounts.teacher;

  test('楼栋一览：种子两栋，带宿管与入住数；非管理端 403', () async {
    final list = await _call(_buildings, admin) as List;
    expect(list.map((b) => (b as Map)['name']), [
      '女生公寓1号楼',
      '男生公寓2号楼',
    ]);
    final girls = list.first as Map;
    expect(girls['gender'], '女');
    expect(girls['roomCount'], greaterThan(0));
    expect(girls['bedCount'], greaterThan(0));
    expect(girls['occupiedCount'], greaterThan(0));
    expect(
      (girls['managers'] as List).map((m) => (m as Map)['name']),
      contains('马红梅'),
    );

    final asPrincipal = await _call(_buildings, principal) as List;
    expect(asPrincipal.length, 2);

    await expectLater(
      () => _call(_buildings, teacher),
      _apiError(403, '需要宿舍管理权限'),
    );
  });

  test('新建、改名、重名、有人住不能删；空楼可删', () async {
    final created =
        await _call(_buildingSave, admin, {
              'name': '画室过渡楼',
              'gender': '',
              'sort': 9,
            })
            as Map;
    expect(created['name'], '画室过渡楼');
    expect(created['gender'], '');
    expect(created['roomCount'], 0);

    await expectLater(
      () => _call(_buildingSave, admin, {'name': '画室过渡楼'}),
      _apiError(409, '已有同名楼栋'),
    );

    final renamed =
        await _call(_buildingSave, admin, {
              'id': created['id'],
              'name': '画室过渡楼A',
              'gender': '女',
              'sort': 3,
            })
            as Map;
    expect(renamed['name'], '画室过渡楼A');
    expect(renamed['gender'], '女');

    await expectLater(
      () => _call(_buildingDelete, admin, {'id': '61'}),
      _apiError(409, '楼里还有学生入住，先把学生迁出'),
    );

    expect(await _call(_buildingDelete, admin, {'id': created['id']}), isTrue);
    final names = [
      for (final b in await _call(_buildings, admin) as List)
        (b as Map)['name'],
    ];
    expect(names, isNot(contains('画室过渡楼A')));
  });

  test('房间：列表排序、新建、改床数、有人住不能减、批量建房跳过已有', () async {
    final rooms = await _call(_rooms, admin, {'buildingId': '61'}) as List;
    expect(rooms, isNotEmpty);
    final first = rooms.first as Map;
    expect(first['buildingId'], '61');
    expect((first['beds'] as List), isNotEmpty);

    final created =
        await _call(_roomSave, admin, {
              'buildingId': '61',
              'floorNo': 9,
              'name': '901',
              'bedCount': 2,
            })
            as Map;
    expect(created['name'], '901');
    expect((created['beds'] as List).length, 2);

    await expectLater(
      () => _call(_roomSave, admin, {
        'buildingId': '61',
        'floorNo': 9,
        'name': '901',
        'bedCount': 4,
      }),
      _apiError(409, '这栋楼已有这个房号'),
    );

    final grown =
        await _call(_roomSave, admin, {
              'id': created['id'],
              'floorNo': 9,
              'name': '901',
              'bedCount': 4,
            })
            as Map;
    expect((grown['beds'] as List).length, 4);

    final occupiedRoom = rooms.firstWhere(
      (r) =>
          ((r as Map)['beds'] as List).any(
            (b) => (b as Map)['studentId'] != null,
          ),
    ) as Map;
    await expectLater(
      () => _call(_roomSave, admin, {
        'id': occupiedRoom['id'],
        'floorNo': occupiedRoom['floorNo'],
        'name': occupiedRoom['name'],
        'bedCount': 1,
      }),
      _apiError(409, '要减少的床位上还有学生，先迁出'),
    );

    final batch =
        await _call(_batch, admin, {
              'buildingId': '61',
              'floorFrom': 1,
              'floorTo': 1,
              'roomsPerFloor': 5,
              'bedCount': 4,
            })
            as Map;
    expect(batch['created'], 0);
    expect(batch['skipped'], 5);

    final more =
        await _call(_batch, admin, {
              'buildingId': '61',
              'floorFrom': 8,
              'floorTo': 8,
              'roomsPerFloor': 2,
              'bedCount': 4,
            })
            as Map;
    expect(more['created'], 2);
    expect(more['skipped'], 0);

    expect(await _call(_roomDelete, admin, {'id': created['id']}), isTrue);
  });

  test('分床位：迁出、再入住、原床腾空；未分配列表不含已有床位的学生', () async {
    final rooms = await _call(_rooms, admin, {'buildingId': '61'}) as List;
    Map? occupiedBed;
    for (final room in rooms) {
      for (final bed in (room as Map)['beds'] as List) {
        final b = bed as Map;
        if (b['studentId'] != null) {
          occupiedBed = b;
          break;
        }
      }
      if (occupiedBed != null) break;
    }
    expect(occupiedBed, isNotNull);
    final bedId = '${occupiedBed!['id']}';
    final studentId = '${occupiedBed['studentId']}';
    final studentName = '${occupiedBed['studentName']}';

    final vacated =
        await _call(_assign, admin, {'bedId': bedId, 'studentId': ''}) as Map;
    expect(
      (vacated['beds'] as List).any(
        (b) => (b as Map)['id'] == bedId && b['studentId'] == null,
      ),
      isTrue,
    );

    final page =
        await _call(_unassigned, admin, {'keyword': studentName, 'size': 20})
            as Map;
    final records = page['records'] as List;
    expect(records.any((r) => (r as Map)['id'] == studentId), isTrue);

    final assigned =
        await _call(_assign, admin, {
              'bedId': bedId,
              'studentId': studentId,
            })
            as Map;
    expect(
      (assigned['beds'] as List).any(
        (b) => (b as Map)['id'] == bedId && b['studentId'] == studentId,
      ),
      isTrue,
    );

    final again =
        await _call(_unassigned, admin, {'keyword': studentName}) as Map;
    expect(
      (again['records'] as List).any((r) => (r as Map)['id'] == studentId),
      isFalse,
    );
  });

  test('DemoStore 重置后楼栋回到种子', () async {
    await _call(_buildingSave, admin, {'name': '临时楼', 'gender': '男'});
    expect(DemoDormStore.buildings().any((b) => b['name'] == '临时楼'), isTrue);
    await DemoStore.reset();
    expect(DemoDormStore.buildings().map((b) => b['name']), [
      '女生公寓1号楼',
      '男生公寓2号楼',
    ]);
  });
}
