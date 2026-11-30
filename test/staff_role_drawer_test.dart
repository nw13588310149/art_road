import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/api_client.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/data/manager_org_repository.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/ui/admin_staff_role_drawer.dart';

Map<String, dynamic> _detail({bool dormLocal = true}) => <String, dynamic>{
  'teacherId': '1880000000000000002',
  'name': '李静',
  'workNo': 'MS001',
  'roles': [
    {
      'role': 'teacher',
      'name': '任课老师',
      'source': 'legacy',
      'sourceName': '机构端',
      'revocable': false,
      'lockedReason': '请在机构端修改',
    },
    if (dormLocal)
      {
        'role': 'dormManager',
        'name': '宿管',
        'source': 'local',
        'sourceName': '本校',
        'revocable': true,
        'lockedReason': '',
      },
  ],
  'grantable': [
    {'role': 'admissionsTeacher', 'name': '招生老师'},
  ],
  'subjects': [
    {'id': 38, 'name': '素描', 'leading': true},
    {'id': 39, 'name': '色彩', 'leading': false},
  ],
  'buildings': [
    {'id': '61', 'name': '女生公寓1号楼', 'managed': dormLocal},
    {'id': '62', 'name': '男生公寓2号楼', 'managed': false},
  ],
};

class _FakeRepo implements ManagerOrgRepository {
  ApiResponse detailResponse = ApiResponse(code: 0, msg: 'ok', data: _detail());
  ApiResponse? saveResponse;
  final saves = <Map<String, dynamic>>[];

  @override
  ApiClient get client => throw UnimplementedError();

  @override
  Future<ApiResponse> staffRoleDetail({required String teacherId}) async =>
      detailResponse;

  @override
  Future<ApiResponse> staffRoleSave({
    required String teacherId,
    required List<String> roles,
    required List<int> leaderSubjectIds,
    required List<String> dormBuildingIds,
  }) async {
    saves.add(<String, dynamic>{
      'roles': roles,
      'leaderSubjectIds': leaderSubjectIds,
      'dormBuildingIds': dormBuildingIds,
    });
    return saveResponse ??
        ApiResponse(code: 0, msg: 'ok', data: _detail(dormLocal: false));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _open(WidgetTester tester, _FakeRepo repo, {List<bool?>? out}) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [managerOrgRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => AppButton(
              label: '打开任职设置',
              onTap: () async {
                final saved = await showStaffRoleDrawer(
                  context,
                  teacherId: '1880000000000000002',
                  name: '李静',
                );
                out?.add(saved);
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开任职设置'));
  await tester.pumpAndSettle();
}

AppCheckbox _checkbox(WidgetTester tester, String label) =>
    tester.widget<AppCheckbox>(find.widgetWithText(AppCheckbox, label));

void main() {
  testWidgets('机构端角色置灰并显示原因，可授予的角色只来自接口', (tester) async {
    final repo = _FakeRepo();
    await _open(tester, repo);

    expect(find.text('任职设置'), findsOneWidget);
    expect(find.text('李静 · MS001'), findsOneWidget);
    expect(find.text('请在机构端修改'), findsOneWidget);
    expect(find.text('机构端'), findsOneWidget);
    final teacher = _checkbox(tester, '任课老师');
    expect(teacher.value, isTrue);
    expect(teacher.enabled, isFalse);
    expect(_checkbox(tester, '宿管').enabled, isTrue);
    expect(_checkbox(tester, '招生老师').value, isFalse);
    expect(_checkbox(tester, '招生老师').enabled, isTrue);
    // 接口没给的角色不出现。
    expect(find.text('管理员'), findsNothing);
    expect(find.text('校长'), findsNothing);

    // 点置灰的角色没有变化，保存仍不可点。
    await tester.tap(find.text('任课老师'));
    await tester.pump();
    expect(_checkbox(tester, '任课老师').value, isTrue);
    expect(
      tester.widget<AppButton>(find.widgetWithText(AppButton, '保存')).onTap,
      isNull,
    );
  });

  testWidgets('收回角色前先危险确认，确认后整体提交并清空楼栋', (tester) async {
    final repo = _FakeRepo();
    final results = <bool?>[];
    await _open(tester, repo, out: results);

    await tester.tap(find.text('宿管'));
    await tester.pump();
    expect(_checkbox(tester, '宿管').value, isFalse);
    await tester.tap(find.widgetWithText(AppButton, '保存'));
    await tester.pumpAndSettle();

    expect(find.text('收回角色'), findsOneWidget);
    expect(find.textContaining('将收回李静的「宿管」角色，所管宿舍楼一并清空'), findsOneWidget);
    final confirm = tester.widget<AppButton>(
      find.widgetWithText(AppButton, '确定'),
    );
    expect(confirm.variant, AppButtonVariant.danger);

    await tester.tap(find.widgetWithText(AppButton, '取消').last);
    await tester.pumpAndSettle();
    expect(repo.saves, isEmpty);

    await tester.tap(find.widgetWithText(AppButton, '保存'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppButton, '确定'));
    await tester.pumpAndSettle();

    expect(repo.saves.single, <String, dynamic>{
      'roles': ['teacher'],
      'leaderSubjectIds': [38],
      'dormBuildingIds': <String>[],
    });
    expect(results, [true]);
    expect(find.text('任职设置已保存'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('授予角色不弹确认；接口的 403 文案原样提示，抽屉不关', (tester) async {
    final repo = _FakeRepo()
      ..saveResponse = ApiResponse.failure('只有校长能设置管理员和校长', code: 403);
    await _open(tester, repo);

    await tester.tap(find.text('招生老师'));
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, '保存'));
    await tester.pumpAndSettle();

    expect(find.text('收回角色'), findsNothing);
    expect(repo.saves.single['roles'], [
      'teacher',
      'dormManager',
      'admissionsTeacher',
    ]);
    expect(find.text('只有校长能设置管理员和校长'), findsOneWidget);
    expect(find.text('任职设置'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('选了楼栋自动勾上宿管；没权限时显示无权限状态', (tester) async {
    final repo = _FakeRepo()
      ..detailResponse = ApiResponse(
        code: 0,
        msg: 'ok',
        data: _detail(dormLocal: false)
          ..['grantable'] = [
            {'role': 'dormManager', 'name': '宿管'},
          ],
      );
    await _open(tester, repo);
    expect(_checkbox(tester, '宿管').value, isFalse);
    await tester.tap(find.text('男生公寓2号楼'));
    await tester.pump();
    expect(_checkbox(tester, '宿管').value, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    final forbidden = _FakeRepo()
      ..detailResponse = ApiResponse.failure('没有权限执行此操作', code: 403);
    await _open(tester, forbidden);
    expect(find.byType(AppForbiddenState), findsOneWidget);
    expect(find.text('没有权限执行此操作'), findsOneWidget);
    expect(find.widgetWithText(AppButton, '保存'), findsNothing);
  });
}
