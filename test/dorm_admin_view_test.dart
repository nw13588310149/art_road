import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/api_client.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/data/dorm_admin_repository.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/ui/admin_dorm_management_view.dart';

class _FakeDormRepo implements DormAdminRepository {
  _FakeDormRepo();

  final buildings = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': '61',
      'name': '女生公寓1号楼',
      'gender': '女',
      'sort': 1,
      'floorCount': 1,
      'roomCount': 1,
      'bedCount': 2,
      'occupiedCount': 1,
      'managers': [
        <String, dynamic>{'userId': 'u4', 'name': '马红梅'},
      ],
    },
  ];

  final rooms = <String, List<Map<String, dynamic>>>{
    '61': [
      <String, dynamic>{
        'id': '6101',
        'buildingId': '61',
        'floorNo': 1,
        'name': '101',
        'bedCount': 2,
        'beds': [
          <String, dynamic>{
            'id': '6101-1',
            'bedNo': 1,
            'studentId': 's1',
            'studentName': '林晓雨',
            'className': '联考冲刺1班',
            'gender': '女',
            'checkInDate': '2026-08-01',
          },
          <String, dynamic>{
            'id': '6101-2',
            'bedNo': 2,
            'studentId': null,
            'studentName': '',
            'className': '',
            'gender': '',
            'checkInDate': '',
          },
        ],
      },
    ],
  };

  final unassigned = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 's9',
      'name': '周小白',
      'className': '联考冲刺2班',
      'gender': '女',
      'studentNo': '2026009',
    },
  ];

  final assigns = <Map<String, dynamic>>[];

  @override
  ApiClient get client => throw UnimplementedError();

  @override
  Future<ApiResponse> buildingList() async =>
      ApiResponse(code: 0, msg: 'ok', data: buildings);

  @override
  Future<ApiResponse> buildingSave({
    String? id,
    required String name,
    required String gender,
    int sort = 0,
  }) async {
    final row = <String, dynamic>{
      'id': id ?? '7${buildings.length + 1}',
      'name': name,
      'gender': gender,
      'sort': sort,
      'floorCount': 0,
      'roomCount': 0,
      'bedCount': 0,
      'occupiedCount': 0,
      'managers': const <Map<String, dynamic>>[],
    };
    if (id == null || id.isEmpty) {
      buildings.add(row);
      rooms[row['id'] as String] = <Map<String, dynamic>>[];
    } else {
      final i = buildings.indexWhere((b) => b['id'] == id);
      buildings[i] = {...buildings[i], ...row};
    }
    return ApiResponse(code: 0, msg: 'ok', data: row);
  }

  @override
  Future<ApiResponse> buildingDelete({required String id}) async {
    buildings.removeWhere((b) => b['id'] == id);
    rooms.remove(id);
    return const ApiResponse(code: 0, msg: 'ok', data: true);
  }

  @override
  Future<ApiResponse> roomList({required String buildingId}) async =>
      ApiResponse(code: 0, msg: 'ok', data: rooms[buildingId] ?? const []);

  @override
  Future<ApiResponse> roomSave({
    String? id,
    String? buildingId,
    required int floorNo,
    required String name,
    required int bedCount,
  }) async {
    final bid = buildingId ?? '61';
    final list = rooms.putIfAbsent(bid, () => <Map<String, dynamic>>[]);
    final row = <String, dynamic>{
      'id': id ?? '8${list.length + 1}',
      'buildingId': bid,
      'floorNo': floorNo,
      'name': name,
      'bedCount': bedCount,
      'beds': [
        for (var n = 1; n <= bedCount; n++)
          <String, dynamic>{
            'id': 'tmp-$n',
            'bedNo': n,
            'studentId': null,
            'studentName': '',
            'className': '',
            'gender': '',
            'checkInDate': '',
          },
      ],
    };
    if (id == null) {
      list.add(row);
    } else {
      final i = list.indexWhere((r) => r['id'] == id);
      list[i] = row;
    }
    return ApiResponse(code: 0, msg: 'ok', data: row);
  }

  @override
  Future<ApiResponse> roomDelete({required String id}) async {
    for (final list in rooms.values) {
      list.removeWhere((r) => r['id'] == id);
    }
    return const ApiResponse(code: 0, msg: 'ok', data: true);
  }

  @override
  Future<ApiResponse> roomBatchSave({
    required String buildingId,
    required int floorFrom,
    required int floorTo,
    required int roomsPerFloor,
    required int bedCount,
  }) async => const ApiResponse(
    code: 0,
    msg: 'ok',
    data: <String, dynamic>{'created': 2, 'skipped': 0},
  );

  @override
  Future<ApiResponse> bedAssign({
    required String bedId,
    String studentId = '',
  }) async {
    assigns.add(<String, dynamic>{'bedId': bedId, 'studentId': studentId});
    final list = rooms['61']!;
    final room = Map<String, dynamic>.from(list.first);
    final beds = [
      for (final b in room['beds'] as List)
        Map<String, dynamic>.from(b as Map),
    ];
    for (final b in beds) {
      if (b['id'] == bedId) {
        if (studentId.isEmpty) {
          b
            ..['studentId'] = null
            ..['studentName'] = ''
            ..['className'] = ''
            ..['gender'] = ''
            ..['checkInDate'] = '';
        } else {
          final s = unassigned.firstWhere((u) => u['id'] == studentId);
          b
            ..['studentId'] = studentId
            ..['studentName'] = s['name']
            ..['className'] = s['className']
            ..['gender'] = s['gender']
            ..['checkInDate'] = '2026-12-02';
        }
      }
    }
    room['beds'] = beds;
    list[0] = room;
    buildings[0] = {
      ...buildings[0],
      'occupiedCount': beds.where((b) => b['studentId'] != null).length,
    };
    return ApiResponse(code: 0, msg: 'ok', data: room);
  }

  @override
  Future<ApiResponse> unassignedStudents({
    String keyword = '',
    String gender = '',
    int current = 1,
    int size = 20,
  }) async {
    final matched = [
      for (final s in unassigned)
        if (keyword.isEmpty || '${s['name']}'.contains(keyword)) s,
    ];
    return ApiResponse(
      code: 0,
      msg: 'ok',
      data: <String, dynamic>{
        'records': matched,
        'total': matched.length,
        'current': current,
        'pages': 1,
        'size': size,
      },
    );
  }
}

Future<void> _pump(WidgetTester tester, _FakeDormRepo repo) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [dormAdminRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 950,
            height: 780,
            child: AdminDormManagementView(onBack: () {}),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AppButton, label);

void main() {
  testWidgets('管理端宿舍页展示楼栋、房间和床位，能打开新建楼栋抽屉', (tester) async {
    final repo = _FakeDormRepo();
    await _pump(tester, repo);

    expect(find.text('宿舍管理'), findsOneWidget);
    expect(find.text('女生公寓1号楼'), findsWidgets);
    expect(find.text('101 室'), findsOneWidget);
    expect(find.textContaining('林晓雨'), findsOneWidget);
    expect(find.textContaining('2 号空床'), findsOneWidget);

    await tester.tap(_button('新建楼栋').first);
    await tester.pumpAndSettle();
    expect(find.text('名称、性别与排序'), findsOneWidget);
    expect(find.textContaining('楼栋名称'), findsOneWidget);
  });

  testWidgets('点空床打开选人抽屉并完成分床', (tester) async {
    final repo = _FakeDormRepo();
    await _pump(tester, repo);

    await tester.tap(find.textContaining('2 号空床'));
    await tester.pumpAndSettle();
    expect(find.text('分到 2 号床'), findsOneWidget);
    expect(find.text('周小白'), findsOneWidget);

    await tester.tap(find.text('周小白'));
    await tester.pumpAndSettle();

    expect(repo.assigns.single['studentId'], 's9');
    expect(find.textContaining('周小白 已入住'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
