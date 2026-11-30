// 班级学情核心阅卷接口在演示后端都已登记，避免页面提示「接口未接入」。
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';

Future<dynamic> _call(
  String method,
  String path,
  DemoAccount account, {
  Map<String, dynamic> body = const <String, dynamic>{},
}) async {
  final match = DemoBackend.marking.match(method, path);
  expect(match, isNotNull, reason: '$method $path should be registered');
  return match!.handler(
    DemoRequest(
      method: method,
      path: path,
      query: const <String, dynamic>{},
      body: body,
      headers: <String, dynamic>{
        'app-token': account.token,
        'school-token': account.token,
      },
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

  test('班级学情核心接口可调通', () async {
    final teacher = DemoAccounts.teacher;
    final exams = await _call('GET', '/school/teacher/exams', teacher) as List;
    expect(exams, isNotEmpty);
    final published = exams
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .where((item) => item['reviewStatus'] == 1);
    expect(published, isNotEmpty);
    final exam = published.first;
    final examId = '${exam['examId']}';
    expect(examId, isNotEmpty);
    expect(exam['reviewStatus'], 1);

    final page = Map<String, dynamic>.from(
      await _call(
            'POST',
            '/school/score-query/page',
            teacher,
            body: <String, dynamic>{
              'examId': examId,
              'current': 1,
              'size': 20,
            },
          )
          as Map,
    );
    expect(page['records'], isNotEmpty);

    final subjects = exam['subjects'] as List;
    final subjectId = '${(subjects.first as Map)['subjectId']}';
    final rule = await _call(
      'POST',
      '/school/marking/gradeRule',
      teacher,
      body: <String, dynamic>{'examId': examId, 'subjectId': subjectId},
    );
    expect(rule, isA<Map>());

    final student = DemoAccounts.student;
    final overview = await _call('GET', '/app/study/overview', student);
    expect(overview, isA<Map>());
  });
}
