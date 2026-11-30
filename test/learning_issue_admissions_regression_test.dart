// 招生线索与学生问题：演示接口的权限、三轮沟通上限、采单校验、解决权限，以及它们在
// 今日看板里的步骤。
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/data/demo_campus_data.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/today/today_fixtures.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/today/today_support.dart';
import 'package:the_road_of_art_flutter/features/admissions/data/admissions_models.dart';
import 'package:the_road_of_art_flutter/features/learning_issues/data/learning_issue_models.dart';
import 'package:the_road_of_art_flutter/features/today/data/today_models.dart';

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

Future<AdmissionsOverview> _admissions(DemoAccount account) async =>
    AdmissionsOverview.fromJson(
      Map<String, dynamic>.from(
        await _call('GET', '/app/admissions/overview', account) as Map,
      ),
    );

Future<LearningIssueSummary> _issues(DemoAccount account) async =>
    LearningIssueSummary.fromJson(
      Map<String, dynamic>.from(
        await _call(
              'GET',
              '/app/learning-issues',
              account,
              router: DemoBackend.marking,
            )
            as Map,
      ),
    );

Future<TodayBoard> _board(DemoAccount account) async => TodayBoard.fromJson(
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

Map<String, dynamic> _round(String summary, String outcome, String stage) => {
  'summary': summary,
  'outcome': outcome,
  'stage': stage,
  'nextAction': '安排下一次沟通',
};

void main() {
  setUpAll(registerDemoFixtures);

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await DemoStore.init();
    await DemoStore.reset();
  });

  group('招生线索', () {
    test('演示数据覆盖每个阶段，并且有超时和今天要跟进的线索', () async {
      final overview = await _admissions(DemoAccounts.admissionsTeacher);
      expect(overview.total, 12);
      expect(overview.canEdit, isTrue);
      for (final (stage, _) in admissionsStages) {
        expect(overview.byStage[stage], greaterThan(0), reason: stage);
      }
      expect(overview.overdueCount, greaterThan(0));
      expect(overview.poolCount, greaterThan(0));
      expect(overview.funnel.map((s) => s.label), ['采单', '已沟通', '成交']);
      expect(overview.funnel.first.count, overview.total);
      expect(overview.funnel.last.count, overview.wonCount);
      expect(overview.owners.single.name, DemoAccounts.admissionsTeacher.name);
      for (final lead in overview.leads) {
        expect(lead.usedRounds, lessThanOrEqualTo(admissionsMaxRounds));
        if (lead.closed) expect(lead.followUpState, 'closed');
        if (lead.inPool) {
          expect(lead.owner, isEmpty);
          expect(lead.followUpState, 'pool');
        }
      }
    });

    test('意向校区读接口的 campuses，与演示校区一致；缺失时退回默认列表', () async {
      final overview = await _admissions(DemoAccounts.admissionsTeacher);
      expect(overview.campuses, DemoCampusData.campuses);
      expect(overview.campusOptions, DemoCampusData.campuses);
      final custom = AdmissionsOverview.fromJson({
        'campuses': ['本部', {'name': '分部'}, ''],
      });
      expect(custom.campusOptions, ['本部', '分部']);
      final missing = AdmissionsOverview.fromJson(const <String, dynamic>{});
      expect(missing.campuses, isEmpty);
      expect(missing.campusOptions, admissionsDefaultCampuses);
    });

    test('同一负责人最多三次沟通，未成交进入公共池，认领后可再沟通', () async {
      final teacher = DemoAccounts.admissionsTeacher;
      const path = '/app/admissions/leads/lead-1001/communications';
      await _call(
        'POST',
        path,
        teacher,
        body: _round('了解基础', '继续跟进', 'following'),
      );
      await _call(
        'POST',
        path,
        teacher,
        body: _round('介绍课程安排', '继续跟进', 'following'),
      );
      final third = AdmissionsOverview.fromJson(
        Map<String, dynamic>.from(
          await _call(
                'POST',
                path,
                teacher,
                body: _round('第三次仍未决定', '继续跟进', 'following'),
              )
              as Map,
        ),
      );
      final pooled = third.lead('lead-1001')!;
      expect(pooled.communicationCount, 3);
      expect(pooled.stage, 'pool');
      expect(pooled.owner, isEmpty);
      expect(pooled.canCommunicate, isFalse);
      expect(pooled.canClaim, isTrue);
      await expectLater(
        _call(
          'POST',
          path,
          teacher,
          body: _round('第四次', '继续跟进', 'following'),
        ),
        _demoError(409),
      );

      final claimed = AdmissionsOverview.fromJson(
        Map<String, dynamic>.from(
          await _call(
                'POST',
                '/app/admissions/leads/lead-1001/claim',
                teacher,
              )
              as Map,
        ),
      );
      final mine = claimed.lead('lead-1001')!;
      expect(mine.stage, 'following');
      expect(mine.owner, teacher.name);
      expect(mine.roundBase, 3);
      expect(mine.usedRounds, 0);
      expect(mine.canCommunicate, isTrue);

      await expectLater(
        _call(
          'POST',
          '/app/admissions/leads/lead-1004/communications',
          teacher,
          body: const {'summary': ''},
        ),
        _demoError(400),
      );
    });

    test('采单：校验手机号和来源，同一手机号不能重复录入', () async {
      final teacher = DemoAccounts.admissionsTeacher;
      const path = '/app/admissions/leads';
      await expectLater(
        _call('POST', path, teacher, body: const {
          'name': '白若溪',
          'mobile': '1390931',
          'source': '线上咨询',
        }),
        _demoError(400),
      );
      await expectLater(
        _call('POST', path, teacher, body: const {
          'name': '白若溪',
          'mobile': '13909310088',
        }),
        _demoError(400),
      );
      final created = await _call('POST', path, teacher, body: const {
        'name': '白若溪',
        'guardian': '白女士',
        'mobile': '13909310088',
        'source': '线上咨询',
        'grade': '高一',
      }) as Map;
      final overview = AdmissionsOverview.fromJson(
        Map<String, dynamic>.from(created),
      );
      final lead = overview.lead('${created['createdId']}')!;
      expect(lead.stage, 'new');
      expect(lead.followUpState, 'today');
      expect(overview.total, 13);
      await expectLater(
        _call('POST', path, teacher, body: const {
          'name': '重复',
          'mobile': '13909310088',
          'source': '线上咨询',
        }),
        _demoError(409),
      );
    });

    test('校长只读，学生没有权限', () async {
      final principal = await _admissions(DemoAccounts.principal);
      expect(principal.total, 12);
      expect(principal.canEdit, isFalse);
      await expectLater(
        _call(
          'POST',
          '/app/admissions/leads/lead-1001/update',
          DemoAccounts.principal,
          body: const {'stage': 'won'},
        ),
        _demoError(403),
      );
      await expectLater(
        _call('GET', '/app/admissions/overview', DemoAccounts.student),
        _demoError(403),
      );
    });

    test('招生老师的今日工作：要跟进的线索是自动完成的事，记过一轮就算完成', () async {
      final board = await _board(DemoAccounts.admissionsTeacher);
      expect(board.title, '今日工作');
      final follow = board.steps.where((s) => s.kind == 'follow').toList();
      expect(follow, isNotEmpty);
      expect(follow.every((s) => !s.manual), isTrue);
      expect(follow.any((s) => s.status == TodayStepStatus.overdue), isTrue);
      expect(board.steps.any((s) => s.kind == 'approval'), isFalse);
      expect(board.chart('funnel'), isNotNull);

      final step = follow.firstWhere((s) => s.id == 'lead:lead-1002');
      expect(step.action!.route, '/admissions');
      expect(step.action!.arguments, {'leadId': 'lead-1002'});
      await _call(
        'POST',
        '/app/admissions/leads/lead-1002/communications',
        DemoAccounts.admissionsTeacher,
        body: _round('首次联系，家长寒假有时间', '继续跟进', 'following'),
      );
      final after = await _board(DemoAccounts.admissionsTeacher);
      expect(
        after.steps.firstWhere((s) => s.id == 'lead:lead-1002').done,
        isTrue,
      );
    });
  });

  group('学生问题', () {
    test('学生只看自己的，老师只看自己提的，校长看全部；姓名和名册一致', () async {
      final student = await _issues(DemoAccounts.student);
      expect(student.issues, isNotEmpty);
      expect(student.issues.every((i) => i.studentName == '林小雨'), isTrue);
      expect(student.issues.every((i) => !i.canResolve), isTrue);

      final teacher = await _issues(DemoAccounts.teacher);
      expect(teacher.issues.every((i) => i.teacherName == '李静'), isTrue);
      expect(teacher.dueCount, 1);
      expect(
        teacher.issues.firstWhere((i) => i.id == 'issue-1003').studentName,
        '林小舟',
      );
      expect(
        teacher.issues.where((i) => !i.resolved).every((i) => i.canResolve),
        isTrue,
      );

      final principal = await _issues(DemoAccounts.principal);
      expect(principal.total, 6);
      expect(principal.teachers.map((t) => t.name), contains('赵雪'));
      expect(
        await _issues(DemoAccounts.admissionsTeacher),
        isA<LearningIssueSummary>().having((s) => s.total, 'total', 0),
      );
    });

    test('老师提出问题后返回自己的全部问题；只能解决自己提的', () async {
      final created = LearningIssueSummary.fromJson(
        Map<String, dynamic>.from(
          await _call(
                'POST',
                '/app/learning-issues',
                DemoAccounts.teacher,
                router: DemoBackend.marking,
                body: const {
                  'studentId': '900001',
                  'subject': '素描',
                  'title': '构图主次需要加强',
                  'suggestion': '完成一张构图练习后复查。',
                  'sourceType': 'artwork',
                  'sourceId': 'aw-lin-09',
                  'sourceTitle': '石膏头像结构练习',
                },
              )
              as Map,
        ),
      );
      expect(created.total, 4);
      expect(created.openCount, 3);
      expect(created.issues.first.reviewAt, isNotEmpty);

      await _call(
        'POST',
        '/app/learning-issues/issue-1001/resolve',
        DemoAccounts.teacher,
        router: DemoBackend.marking,
        body: const {'note': '复查练习后已经稳定。'},
      );
      await expectLater(
        _call(
          'POST',
          '/app/learning-issues/issue-1002/resolve',
          DemoAccounts.teacher,
          router: DemoBackend.marking,
        ),
        _demoError(403),
      );
      await expectLater(
        _call(
          'POST',
          '/app/learning-issues',
          DemoAccounts.student,
          router: DemoBackend.marking,
          body: const {'studentId': '900001', 'title': 'x', 'suggestion': 'y'},
        ),
        _demoError(403),
      );

      final principal = await _issues(DemoAccounts.principal);
      expect(principal.total, 7);
      expect(principal.resolvedCount, 3);
      final student = await _issues(DemoAccounts.student);
      final resolved = student.issues.firstWhere((i) => i.id == 'issue-1001');
      expect(resolved.resolved, isTrue);
      expect(resolved.resolutionNote, '复查练习后已经稳定。');
    });

    test('学生的今日学习有一件练习，老师的今日工作有到期的复查', () async {
      final student = await _board(DemoAccounts.student);
      final practice = student.steps.firstWhere(
        (s) => s.id == 'learning-issues',
      );
      expect(practice.title, contains('明暗交界线不够稳定'));
      expect(practice.action!.route, '/learning-issues');

      final teacher = await _board(DemoAccounts.teacher);
      final review = teacher.steps.firstWhere((s) => s.id == 'learning-issues');
      expect(review.title, '复查学生问题');
      expect(review.detail, contains('林小舟'));
      expect(review.manual, isFalse);
    });
  });
}
