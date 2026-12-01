import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/data/demo_campus_data.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_fixtures.dart';

Future<dynamic> _call(
  String path,
  DemoAccount account, {
  Map<String, dynamic> body = const <String, dynamic>{},
}) async {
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

void main() {
  setUpAll(registerDemoFixtures);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await DemoStore.init();
    await DemoStore.reset();
  });

  test('每个演示账号都有一条加入示范画室的已通过记录，与学校列表一致', () async {
    final school =
        await _call('/app/school/v2/user/schoolList', DemoAccounts.student)
            as List;
    final schoolMap = school.single as Map;
    for (final account in DemoAccounts.all) {
      final joins =
          await _call('/app/school/v2/user/schoolJoinList', account) as List;
      final first = joins.first as Map;
      expect(first['status'], 1, reason: account.name);
      expect(first['schoolId'], schoolMap['id']);
      expect(first['schoolName'], DemoCampusData.schoolName);
      expect(first['schoolCode'], schoolMap['schoolCode']);
      expect(first['realname'], account.name);
      expect(first['mobile'], account.mobile);
    }
  });

  test('加入学校：编码格式和编码不对给出提示，填对后多一条待审批记录', () async {
    const path = '/app/school/v2/user/schoolJoin';
    final teacher = DemoAccounts.teacher;
    expect(
      () => _call(path, teacher, body: {'schoolCode': '12'}),
      throwsA(isA<DemoApiException>()),
    );
    expect(
      () => _call(path, teacher, body: {'schoolCode': '000000'}),
      throwsA(isA<DemoApiException>()),
    );
    expect(
      await _call(path, teacher, body: {'schoolCode': demoSchoolCode}),
      isTrue,
    );
    final joins =
        await _call('/app/school/v2/user/schoolJoinList', teacher) as List;
    expect(joins, hasLength(2));
    expect((joins.first as Map)['status'], 0);
    expect((joins.last as Map)['status'], 1);
    final other =
        await _call('/app/school/v2/user/schoolJoinList', DemoAccounts.student)
            as List;
    expect(other, hasLength(1));
  });
}
