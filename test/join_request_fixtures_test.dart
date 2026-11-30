import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_fixtures.dart';

const _list = '/app/school/v2/manager/joinRequestList';
const _audit = '/app/school/v2/manager/joinRequestAudit';
const _join = '/app/school/v2/user/schoolJoin';
const _joinList = '/app/school/v2/user/schoolJoinList';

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

List<Map> _records(Object? page) => [
  for (final r in (page as Map)['records'] as List) r as Map,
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
  const student = DemoAccounts.student;

  test('待审批列表：新的在前、手机号打码、没实名的没有姓名，带待审批总数', () async {
    final page = await _call(_list, admin) as Map;
    final records = _records(page);
    expect(records.map((r) => r['mobile']), [
      '139****0021',
      '139****0022',
      '139****0023',
    ]);
    expect(records.map((r) => r['name']), ['', '韩雨桐', '']);
    expect(records.every((r) => r['reviewTime'] == ''), isTrue);
    expect(page['pendingCount'], 3);
    expect(page['total'], 3);

    final approved = await _call(_list, admin, {'status': 1}) as Map;
    // 八个演示账号 + 苏念。
    expect(approved['total'], DemoAccounts.all.length + 1);
    expect(approved['pendingCount'], 3);
    final rejected = await _call(_list, admin, {'status': 2}) as Map;
    expect(_records(rejected).single['rejectReason'], isNotEmpty);

    await expectLater(
      () => _call(_list, admin, {'status': 5}),
      _apiError(400, '状态不正确'),
    );
    await expectLater(
      () => _call(_list, DemoAccounts.teacher),
      _apiError(403, '没有权限执行此操作'),
    );
  });

  test('学生提交的申请出现在管理端，通过并分班后回到学生的申请记录和消息里', () async {
    expect(await _call(_join, student, {'schoolCode': demoSchoolCode}), isTrue);
    final pending = _records(await _call(_list, admin));
    final mine = pending.first;
    expect(mine['name'], student.name);
    expect(mine['mobile'], '138****0001');
    expect((await _call(_list, admin) as Map)['pendingCount'], 4);

    final result =
        await _call(_audit, admin, {
              'id': mine['id'],
              'pass': 'true',
              'classId': '501',
            })
            as Map;
    expect(result['status'], 1);
    expect(result['className'], '联考冲刺1班');
    expect(result['classAssigned'], isTrue);

    final joins = await _call(_joinList, student) as List;
    final latest = joins.first as Map;
    expect(latest['status'], 1);
    expect(latest['auditTime'], isNotEmpty);
    expect((await _call(_list, admin) as Map)['pendingCount'], 3);

    final notices = await _call('/app/msg/list', student) as List;
    expect(
      notices.cast<Map>().any(
        (n) =>
            n['targetType'] == 3 &&
            n['content'] == '【系统】你加入「示范画室」的申请已通过，已分到联考冲刺1班',
      ),
      isTrue,
    );

    // 重复处理：400，记录不变。
    await expectLater(
      () => _call(_audit, DemoAccounts.principal, {
        'id': mine['id'],
        'pass': false,
        'reason': '重复',
      }),
      _apiError(400, '这条申请已经处理过了'),
    );
  });

  test('拒绝必须写原因（不超过 100 字），原因原样回到学生端；重置后恢复', () async {
    await _call(_join, student, {'schoolCode': demoSchoolCode});
    final id = _records(await _call(_list, admin)).first['id'];

    await expectLater(
      () => _call(_audit, admin, {'id': id}),
      _apiError(400, '请选择通过或拒绝'),
    );
    await expectLater(
      () => _call(_audit, admin, {'id': id, 'pass': 0}),
      _apiError(400, '请填写拒绝原因'),
    );
    await expectLater(
      () => _call(_audit, admin, {'id': id, 'pass': 0, 'reason': '字' * 101}),
      _apiError(400, '拒绝原因不能超过 100 个字'),
    );
    await expectLater(
      () => _call(_audit, admin, {'id': id, 'pass': 1, 'classId': '999'}),
      _apiError(404, '班级不存在'),
    );
    await expectLater(
      () => _call(_audit, admin, {'id': 'nope', 'pass': 1}),
      _apiError(404, '申请不存在'),
    );

    const reason = '请先到前台登记报名信息后再申请。';
    final result =
        await _call(_audit, admin, {'id': id, 'pass': false, 'reason': reason})
            as Map;
    expect(result['status'], 2);
    expect(result['className'], isNull);
    expect(result['classAssigned'], isNull);
    final latest = (await _call(_joinList, student) as List).first as Map;
    expect(latest['status'], 2);
    expect(latest['rejectReason'], reason);

    await DemoStore.reset();
    expect((await _call(_list, admin) as Map)['pendingCount'], 3);
    expect(await _call(_joinList, student) as List, hasLength(1));
  });
}
