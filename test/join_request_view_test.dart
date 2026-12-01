import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/api_client.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/data/admin_repository.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/data/manager_org_repository.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/ui/admin_join_request_view.dart';

Map<String, dynamic> _row(String id, String name, String mobile, int status) =>
    <String, dynamic>{
      'id': id,
      'name': name,
      'mobile': mobile,
      'createTime': '2026-12-01 09:30:00',
      'status': status,
      'rejectReason': status == 2 ? '请先到前台登记' : '',
      'reviewTime': status == 0 ? '' : '2026-12-01 10:00:00',
    };

class _FakeOrgRepo implements ManagerOrgRepository {
  final rows = <Map<String, dynamic>>[
    _row('12', '', '139****0021', 0),
    _row('11', '韩雨桐', '139****0022', 0),
    _row('9', '苏念', '139****0024', 1),
  ];
  final audits = <Map<String, dynamic>>[];

  /// 返回 null 时按正常规则处理。
  ApiResponse? Function(Map<String, dynamic> body)? onAudit;

  @override
  ApiClient get client => throw UnimplementedError();

  @override
  Future<ApiResponse> joinRequestList({
    int status = 0,
    int current = 1,
    int size = 20,
  }) async {
    final matched = rows.where((r) => r['status'] == status).toList();
    return ApiResponse(
      code: 0,
      msg: 'ok',
      data: <String, dynamic>{
        'records': matched.take(size).toList(),
        'total': matched.length,
        'pendingCount': rows.where((r) => r['status'] == 0).length,
      },
    );
  }

  @override
  Future<ApiResponse> joinRequestAudit({
    required String id,
    required bool pass,
    String? classId,
    String? reason,
  }) async {
    final body = <String, dynamic>{
      'id': id,
      'pass': pass,
      'classId': classId,
      'reason': reason,
    };
    audits.add(body);
    final custom = onAudit?.call(body);
    if (custom != null) return custom;
    final row = rows.firstWhere((r) => r['id'] == id);
    row['status'] = pass ? 1 : 2;
    return ApiResponse(
      code: 0,
      msg: 'ok',
      data: <String, dynamic>{
        'id': id,
        'status': row['status'],
        'className': classId == '501' ? '联考冲刺1班' : null,
        'classAssigned': classId == null ? null : true,
      },
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAdminRepo implements AdminRepository {
  @override
  ApiClient get client => throw UnimplementedError();

  @override
  Future<ApiResponse> classList({int? isHeadTeacher}) async =>
      const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <Map<String, dynamic>>[
          {'id': '501', 'name': '联考冲刺1班'},
          {'id': '502', 'name': '联考冲刺2班'},
        ],
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, _FakeOrgRepo repo) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        managerOrgRepositoryProvider.overrideWithValue(repo),
        adminRepositoryProvider.overrideWithValue(_FakeAdminRepo()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 950,
            height: 780,
            child: AdminJoinRequestView(onBack: () {}),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _button(String label) => find.widgetWithText(AppButton, label);

void main() {
  testWidgets('待审批显示打码手机号和数量；通过时选班级，通过后列表和数量跟着变', (tester) async {
    final repo = _FakeOrgRepo();
    await _pump(tester, repo);

    expect(find.text('待审批（2）'), findsOneWidget);
    expect(find.text('已通过（1）'), findsOneWidget);
    // 没有姓名时只显示手机号。
    expect(find.text('139****0021'), findsNWidgets(2));
    expect(find.text('韩雨桐'), findsOneWidget);

    await tester.tap(_button('通过').first);
    await tester.pumpAndSettle();
    expect(find.text('通过申请'), findsOneWidget);
    await tester.tap(find.text('暂不分班'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('联考冲刺1班').last);
    await tester.pumpAndSettle();
    await tester.tap(_button('通过').last);
    await tester.pumpAndSettle();

    expect(repo.audits.single, <String, dynamic>{
      'id': '12',
      'pass': true,
      'classId': '501',
      'reason': null,
    });
    expect(find.text('已通过，已分到联考冲刺1班'), findsOneWidget);
    expect(find.text('待审批（1）'), findsOneWidget);
    expect(find.text('已通过（2）'), findsOneWidget);
    expect(find.text('139****0021'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('拒绝必须填原因，填好后提交原因', (tester) async {
    final repo = _FakeOrgRepo();
    await _pump(tester, repo);

    await tester.tap(_button('拒绝').last);
    await tester.pumpAndSettle();
    expect(find.text('拒绝申请'), findsOneWidget);
    await tester.tap(_button('拒绝').last);
    await tester.pump();
    expect(find.text('请填写拒绝原因'), findsOneWidget);
    expect(repo.audits, isEmpty);

    await tester.enterText(find.byType(EditableText).last, '请先到前台登记报名');
    await tester.pump();
    await tester.tap(_button('拒绝').last);
    await tester.pumpAndSettle();

    expect(repo.audits.single['pass'], isFalse);
    expect(repo.audits.single['reason'], '请先到前台登记报名');
    expect(repo.audits.single['id'], '11');
    expect(find.text('已拒绝 韩雨桐 的申请'), findsOneWidget);
    expect(find.text('韩雨桐'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('别人已经处理过：接口 400 文案原样提示并刷新列表', (tester) async {
    final repo = _FakeOrgRepo();
    repo.onAudit = (body) {
      repo.rows.firstWhere((r) => r['id'] == body['id'])['status'] = 1;
      return ApiResponse.failure('这条申请已经处理过了', code: 400);
    };
    await _pump(tester, repo);

    await tester.tap(_button('通过').first);
    await tester.pumpAndSettle();
    await tester.tap(_button('通过').last);
    await tester.pumpAndSettle();

    expect(find.text('这条申请已经处理过了'), findsOneWidget);
    expect(find.text('待审批（1）'), findsOneWidget);
    expect(find.text('139****0021'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('通过了但分班没成功时提示到班级管理里分班', (tester) async {
    final repo = _FakeOrgRepo();
    repo.onAudit = (body) {
      repo.rows.firstWhere((r) => r['id'] == body['id'])['status'] = 1;
      return const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'id': '12',
          'status': 1,
          'className': null,
          'classAssigned': false,
        },
      );
    };
    await _pump(tester, repo);

    await tester.tap(_button('通过').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('暂不分班'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('联考冲刺2班').last);
    await tester.pumpAndSettle();
    await tester.tap(_button('通过').last);
    await tester.pumpAndSettle();

    expect(find.text('已通过，分班没成功，请到班级管理里分班'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
