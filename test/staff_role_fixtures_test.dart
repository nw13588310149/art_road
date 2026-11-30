import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';

const _detail = '/app/school/v2/manager/staffRoleDetail';
const _save = '/app/school/v2/manager/staffRoleSave';

// 演示名册里的教职（平台用户 id）。
const _liJing = '1880000000000000002';
const _maHongmei = '1880000000000000004';
const _wangMin = '1880000000000000005';
const _chenJianhua = '1880000000000000006';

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

Map<String, dynamic> _role(Map detail, String role) =>
    Map<String, dynamic>.from(
      (detail['roles'] as List).firstWhere((r) => (r as Map)['role'] == role)
          as Map,
    );

List<String> _grantable(Map detail) => [
  for (final r in detail['grantable'] as List) '${(r as Map)['role']}',
];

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

  test('详情：机构端角色只读，管理员只能授予教学类角色，校长还能授予管理员和校长', () async {
    final byAdmin = await _call(_detail, admin, {'teacherId': _liJing}) as Map;
    expect(byAdmin['name'], '李静');
    expect(byAdmin['workNo'], 'MS001');
    final teacher = _role(byAdmin, 'teacher');
    expect(teacher['source'], 'legacy');
    expect(teacher['sourceName'], '机构端');
    expect(teacher['revocable'], isFalse);
    expect(teacher['lockedReason'], '请在机构端修改');
    expect(_grantable(byAdmin), ['dormManager', 'admissionsTeacher']);
    expect((byAdmin['subjects'] as List).map((s) => (s as Map)['id']), [
      38,
      39,
      40,
      41,
      42,
    ]);
    expect(
      (byAdmin['buildings'] as List).map((b) => (b as Map)['name']),
      ['女生公寓1号楼', '男生公寓2号楼'],
    );

    final byPrincipal =
        await _call(_detail, principal, {'teacherId': _liJing}) as Map;
    expect(_grantable(byPrincipal), [
      'principal',
      'admin',
      'dormManager',
      'admissionsTeacher',
    ]);

    // 组长张明远的素描组、宿管马红梅的两栋楼。
    final leader =
        await _call(_detail, admin, {'teacherId': '1880000000000000012'})
            as Map;
    expect(
      (leader['subjects'] as List)
          .where((s) => (s as Map)['leading'] == true)
          .map((s) => (s as Map)['name']),
      ['素描'],
    );
    final dorm = await _call(_detail, admin, {'teacherId': _maHongmei}) as Map;
    expect(_role(dorm, 'dormManager')['revocable'], isTrue);
    expect(
      (dorm['buildings'] as List).every((b) => (b as Map)['managed'] == true),
      isTrue,
    );
  });

  test('详情：自己的管理权限、别人的管理员角色按调用者给出不能收回的原因', () async {
    final self = await _call(_detail, admin, {'teacherId': _wangMin}) as Map;
    expect(_role(self, 'admin')['lockedReason'], '不能收回自己的管理权限');

    final byPrincipal =
        await _call(_detail, principal, {'teacherId': _wangMin}) as Map;
    expect(_role(byPrincipal, 'admin')['revocable'], isTrue);

    final principalByAdmin =
        await _call(_detail, admin, {'teacherId': _chenJianhua}) as Map;
    expect(_role(principalByAdmin, 'principal')['lockedReason'], '请在机构端修改');
  });

  test('保存：授予宿管和楼栋立即反映到详情和教师名册，重置后恢复', () async {
    final saved =
        await _call(_save, admin, {
              'teacherId': _liJing,
              'roles': ['teacher', 'dormManager'],
              'leaderSubjectIds': <int>[],
              'dormBuildingIds': ['61'],
            })
            as Map;
    final dorm = _role(saved, 'dormManager');
    expect(dorm['source'], 'local');
    expect(dorm['revocable'], isTrue);
    expect(
      (saved['buildings'] as List)
          .where((b) => (b as Map)['managed'] == true)
          .map((b) => (b as Map)['id']),
      ['61'],
    );

    final list =
        await _call('/app/school/v2/manager/teacherList', admin) as Map;
    final row = (list['records'] as List).firstWhere(
      (r) => (r as Map)['id'] == _liJing,
    ) as Map;
    expect('${row['roles']}'.split(','), contains('dormitory'));

    // 只传楼栋也会带上宿管；去掉宿管时楼栋一起清空。
    final onlyBuildings =
        await _call(_save, admin, {
              'teacherId': '1880000000000000013',
              'dormBuildingIds': '62',
            })
            as Map;
    expect(_role(onlyBuildings, 'dormManager')['source'], 'local');
    final removed =
        await _call(_save, admin, {
              'teacherId': '1880000000000000013',
              'roles': 'teacher',
            })
            as Map;
    expect(
      (removed['buildings'] as List).any((b) => (b as Map)['managed'] == true),
      isFalse,
    );

    await DemoStore.reset();
    final after = await _call(_detail, admin, {'teacherId': _liJing}) as Map;
    expect((after['roles'] as List).map((r) => (r as Map)['role']), [
      'teacher',
    ]);
  });

  test('保存：权限与联动规则和后端一致', () async {
    await expectLater(
      () => _call(_save, admin, {
        'teacherId': _liJing,
        'roles': ['teacher', 'admin'],
      }),
      _apiError(403, '只有校长能设置管理员和校长'),
    );
    await expectLater(
      () => _call(_save, admin, {
        'teacherId': _wangMin,
        'roles': ['admissionsTeacher'],
      }),
      _apiError(400, '不能收回自己的管理权限'),
    );
    await expectLater(
      () => _call(_save, principal, {
        'teacherId': _liJing,
        'roles': ['dormManager'],
      }),
      _apiError(400, '任课老师是机构端带来的角色，请在机构端修改'),
    );
    await expectLater(
      () => _call(_save, principal, {'teacherId': _maHongmei, 'roles': []}),
      _apiError(400, '至少保留一个角色'),
    );
    await expectLater(
      () => _call(_save, admin, {
        'teacherId': _maHongmei,
        'leaderSubjectIds': [38],
      }),
      _apiError(400, '组长科目只能设给任课老师'),
    );
    await expectLater(
      () => _call(_save, admin, {
        'teacherId': _liJing,
        'roles': ['teacher', 'student'],
      }),
      _apiError(400, '角色不正确'),
    );
    await expectLater(
      () => _call(_save, admin, {
        'teacherId': _liJing,
        'leaderSubjectIds': [99],
      }),
      _apiError(400, '科目不存在'),
    );
    await expectLater(
      () => _call(_save, admin, {
        'teacherId': _liJing,
        'dormBuildingIds': ['70'],
      }),
      _apiError(400, '宿舍楼不存在'),
    );
    await expectLater(
      () => _call(_detail, admin, {'teacherId': '1880000000000000001'}),
      _apiError(404, '教师不存在'),
    );
    for (final account in [DemoAccounts.teacher, DemoAccounts.student]) {
      await expectLater(
        () => _call(_detail, account, {'teacherId': _liJing}),
        _apiError(403, '没有权限执行此操作'),
      );
    }

    // 校长可以收回管理员王敏的管理员角色，本校仍有校长。
    final demoted =
        await _call(_save, principal, {
              'teacherId': _wangMin,
              'roles': ['admissionsTeacher'],
            })
            as Map;
    expect((demoted['roles'] as List).map((r) => (r as Map)['role']), [
      'admissionsTeacher',
    ]);
  });
}
