import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/today/today_fixtures.dart';
import 'package:the_road_of_art_flutter/features/today/data/today_models.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/today/today_support.dart';

Future<dynamic> _call(
  String method,
  String path,
  DemoAccount account, {
  Map<String, dynamic> body = const <String, dynamic>{},
  DemoRouter? router,
}) async {
  final target = router ?? DemoBackend.platform;
  final match = target.match(method, path);
  expect(match, isNotNull, reason: '$method $path should be registered');
  return match!.handler(
    DemoRequest(
      method: method,
      path: path,
      query: const <String, dynamic>{},
      body: body,
      headers: <String, dynamic>{'app-token': account.token},
      pathParams: match.params,
    ),
  );
}

Matcher _demoError(int code) => throwsA(
      isA<DemoApiException>().having((error) => error.code, 'code', code),
    );

void main() {
  setUpAll(registerDemoFixtures);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await DemoStore.init();
    await DemoStore.reset();
  });

  test('招生线索最多三轮沟通，校长可查看而学生无权查看', () async {
    final first = await _call(
      'GET',
      '/app/admissions/overview',
      DemoAccounts.admissionsTeacher,
    ) as Map;
    expect(first['total'], 4);

    for (var round = 0; round < 2; round++) {
      await _call(
        'POST',
        '/app/admissions/leads/lead-1004/communications',
        DemoAccounts.admissionsTeacher,
        body: <String, dynamic>{
          'summary': '第 ${round + 1} 轮沟通记录',
          'purpose': round == 0 ? '需求了解' : '方案匹配',
          'outcome': '继续了解',
          'nextAction': '安排下一次沟通',
          'stage': 'following',
          'intent': '继续了解',
        },
      );
    }
    await _call(
      'POST',
      '/app/admissions/leads/lead-1004/communications',
      DemoAccounts.admissionsTeacher,
      body: <String, dynamic>{
        'summary': '第 3 轮沟通记录',
        'purpose': '确认下一步',
        'outcome': '已报名',
        'nextAction': '完成入班交接',
        'stage': 'won',
        'intent': '已报名',
      },
    );
    await expectLater(
      _call(
        'POST',
        '/app/admissions/leads/lead-1004/communications',
        DemoAccounts.admissionsTeacher,
        body: <String, dynamic>{'summary': '超出的第 4 轮'},
      ),
      _demoError(500),
    );

    final principal = await _call(
      'GET',
      '/app/admissions/overview',
      DemoAccounts.principal,
    ) as Map;
    expect(principal['wonCount'], 2);
    await expectLater(
      _call(
        'GET',
        '/app/admissions/overview',
        DemoAccounts.student,
      ),
      _demoError(403),
    );
  });

  test('学生问题按身份隔离，教师可解决自己的问题，校长可看全校统计', () async {
    final teacherIssue = await _call(
      'POST',
      '/app/learning-issues',
      DemoAccounts.teacher,
      router: DemoBackend.marking,
      body: <String, dynamic>{
        'studentId': '900001',
        'subject': '素描',
        'title': '构图主次需要加强',
        'observation': '主体和背景的边缘关系接近。',
        'suggestion': '完成一张构图练习后复查。',
        'sourceType': 'artwork',
        'sourceId': 'art-1001',
        'sourceTitle': '几何体明暗关系',
        'reviewAt': '2026-12-04',
      },
    ) as Map;
    expect(teacherIssue['openCount'], 2);

    final student = await _call(
      'GET',
      '/app/learning-issues',
      DemoAccounts.student,
      router: DemoBackend.marking,
    ) as Map;
    expect(student['issues'], everyElement(predicate<Map>((row) => row['studentId'] == '900001')));

    final teacher = await _call(
      'GET',
      '/app/learning-issues',
      DemoAccounts.teacher,
      router: DemoBackend.marking,
    ) as Map;
    expect(teacher['issues'], everyElement(predicate<Map>((row) => row['teacherId'] == 't-1')));

    await _call(
      'POST',
      '/app/learning-issues/issue-1001/resolve',
      DemoAccounts.teacher,
      router: DemoBackend.marking,
      body: <String, dynamic>{'note': '复查练习后已经稳定。'},
    );
    await expectLater(
      _call(
        'POST',
        '/app/learning-issues/issue-1002/resolve',
        DemoAccounts.teacher,
        router: DemoBackend.marking,
        body: <String, dynamic>{'note': '无权处理别的老师的问题'},
      ),
      _demoError(403),
    );

    final principal = await _call(
      'GET',
      '/app/learning-issues',
      DemoAccounts.principal,
      router: DemoBackend.marking,
    ) as Map;
    expect(principal['total'], 4);
    expect(principal['resolvedCount'], 2);
  });

  test('学生和教师今日看板包含待处理或待复查的问题', () async {
    Future<TodayBoard> boardFor(DemoAccount account) async =>
        TodayBoard.fromJson(
          await buildTodayBoard(
            TodayContext(
              DemoRequest(
                method: 'POST',
                path: '/app/today/board',
                query: const <String, dynamic>{},
                body: const <String, dynamic>{},
                headers: <String, dynamic>{'app-token': account.token},
              ),
            ),
          ),
        );

    final studentSteps = (await boardFor(DemoAccounts.student)).steps;
    expect(studentSteps.any((step) => step.id == 'learning-issues'), isTrue);
    expect(
      studentSteps.firstWhere((step) => step.id == 'learning-issues').action!.route,
      '/learning-issues',
    );

    final teacherSteps = (await boardFor(DemoAccounts.teacher)).steps;
    expect(teacherSteps.any((step) => step.id == 'learning-issues'), isTrue);
  });
}
