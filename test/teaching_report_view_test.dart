import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/data/teaching_overview_repository.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/state/teaching_overview_controller.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/state/teaching_report_stats.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/state/teaching_student_query.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/ui/teaching_overview_page.dart';

class _FakeRepo implements TeachingOverviewRepository {
  _FakeRepo(this.data);

  final Object data;
  final requests = <TeachingRequest>[];

  @override
  Future<ApiResponse> load(TeachingRequest request) async {
    requests.add(request);
    return ApiResponse(code: 0, msg: 'ok', data: data);
  }

  @override
  Future<ApiResponse> artworkSync() async =>
      const ApiResponse(code: 0, msg: 'ok');

  @override
  Future<ApiResponse> followUp(String id, String status, String note) async =>
      const ApiResponse(code: 0, msg: 'ok');
}

Map<String, dynamic> _student(
  String id,
  String name, {
  List<String> reasons = const [],
  String className = '联考冲刺1班',
  String latest = '2026-11-30 10:00:00',
  String status = '',
}) => {
  'id': id,
  'name': name,
  'className': className,
  'campus': '城东校区',
  'reasons': reasons,
  'latestWork': latest,
  'workCount': 3,
  'followUp': status.isEmpty ? <String, dynamic>{} : {'status': status},
  'subjectInsights': <Object>[],
};

Map<String, dynamic> _teacher(String id, String subject, num? timely) => {
  'id': id,
  'name': '老师$id',
  'subject': subject,
  'timely': timely,
};

Future<ProviderContainer> _container(Object data) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(AppStorage(prefs)),
      teachingOverviewRepositoryProvider.overrideWithValue(_FakeRepo(data)),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _load(ProviderContainer container, TeachingRequest request) async {
  container.listen(teachingOverviewProvider(request), (_, _) {});
  await container.read(teachingOverviewProvider(request).notifier).refresh();
}

void main() {
  group('学生名单的派生状态', () {
    const request = (
      report: TeachingReport.attention,
      campus: '',
      parameter: '',
    );
    const scope = (request: request, classId: '');

    test('关注信号多的排前；搜索、班级和跟进状态按条件筛', () async {
      final container = await _container([
        _student('1', '林小雨', reasons: ['a']),
        _student('2', '冯俊熙', reasons: ['a', 'b'], status: 'following'),
        _student('3', '黄静怡', className: '联考冲刺2班', latest: '2026-12-01'),
      ]);
      await _load(container, request);
      container.listen(teachingStudentViewProvider(scope), (_, _) {});
      var view = container.read(teachingStudentViewProvider(scope));
      expect(view.lines.map((l) => l.student.name), ['冯俊熙', '林小雨', '黄静怡']);
      expect(view.total, 3);
      expect(view.classes, ['联考冲刺1班', '联考冲刺2班']);
      expect(view.lines.first.summary, 'a；b');

      final query = container.read(
        teachingStudentQueryProvider(scope).notifier,
      );
      query.setSort('recent');
      view = container.read(teachingStudentViewProvider(scope));
      expect(view.lines.first.student.name, '黄静怡');

      query.setClass('联考冲刺1班');
      query.setStatus('pending');
      view = container.read(teachingStudentViewProvider(scope));
      expect(view.lines.map((l) => l.student.name), ['林小雨']);

      query.setKeyword('没有这个人');
      expect(container.read(teachingStudentViewProvider(scope)).lines, isEmpty);
      query.clear();
      expect(
        container.read(teachingStudentViewProvider(scope)).lines,
        hasLength(3),
      );
    });

    test('从提醒点进来只看那一位，查看完整名单后恢复', () async {
      const focused = (
        report: TeachingReport.attention,
        campus: '',
        parameter: '3',
      );
      const focusedScope = (request: focused, classId: '');
      final container = await _container([
        _student('1', '林小雨'),
        _student('3', '黄静怡'),
      ]);
      await _load(container, focused);
      container.listen(teachingStudentViewProvider(focusedScope), (_, _) {});
      var view = container.read(teachingStudentViewProvider(focusedScope));
      expect(view.focused, isTrue);
      expect(view.lines.single.student.name, '黄静怡');
      container
          .read(teachingStudentQueryProvider(focusedScope).notifier)
          .showAll();
      view = container.read(teachingStudentViewProvider(focusedScope));
      expect(view.focused, isFalse);
      expect(view.lines, hasLength(2));
    });
  });

  test('履职表按科目筛、按指标排序，没有数的排最后', () async {
    const request = (
      report: TeachingReport.teachers,
      campus: '',
      parameter: '',
    );
    final container = await _container([
      _teacher('1', '素描', 80),
      _teacher('2', '色彩', null),
      _teacher('3', '素描', 95),
    ]);
    await _load(container, request);
    container.listen(teacherTableProvider(request), (_, _) {});
    final query = container.read(teacherTableQueryProvider(request).notifier);
    query.setSort('timely');
    var table = container.read(teacherTableProvider(request))!;
    expect(table.rows.map((r) => r['id']), ['3', '1', '2']);
    query.toggleDirection();
    table = container.read(teacherTableProvider(request))!;
    expect(table.rows.map((r) => r['id']), ['1', '3', '2']);
    query.setSubject('素描');
    table = container.read(teacherTableProvider(request))!;
    expect(table.rows.map((r) => r['id']), ['1', '3']);
    expect(table.total, 3);
    expect(table.metrics, teacherMetrics);
  });

  testWidgets('长名单按需构建：两百位学生只建出看得见的几行', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          teachingOverviewRepositoryProvider.overrideWithValue(
            _FakeRepo([
              for (var i = 0; i < 200; i++)
                _student('$i', '学生$i', reasons: ['a']),
            ]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: TeachingReportPage(
              initial: (
                report: TeachingReport.myAttention,
                campus: '',
                parameter: '',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('需要关注的学生'), findsOneWidget);
    // 报表没有渐变头图：报表名在普通页头里，名单的搜索框和刷新在页头右侧。
    expect(find.byType(AppDataHero), findsNothing);
    final titleBar = find.byType(AppTitleBar);
    expect(
      find.descendant(of: titleBar, matching: find.text('需要关注的学生')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: titleBar, matching: find.byType(AppSearchField)),
      findsOneWidget,
    );
    expect(find.byTooltip('刷新报表'), findsOneWidget);
    // 原来环上的「已跟进」写在第一张数字卡下面。
    final tiles = tester.widget<AppDataTiles>(find.byType(AppDataTiles));
    expect(tiles.items, hasLength(4));
    expect(tiles.items.first.caption, '共 200 人，已跟进 0 人');
    expect(find.text('200 人 · 点一行查看学情与作品'), findsOneWidget);
    expect(find.textContaining('学生0'), findsWidgets);
    expect(find.textContaining('学生199'), findsNothing);
    expect(
      find.byIcon(Icons.edit_note_rounded).evaluate().length,
      lessThan(30),
    );
  });

  testWidgets('老师履职：平均及时率这张卡写出最低的一位，校长点开他的档案', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pushed = <RouteSettings>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          teachingOverviewRepositoryProvider.overrideWithValue(
            _FakeRepo([
              _teacher('1', '素描', 80),
              _teacher('2', '色彩', null),
              _teacher('3', '素描', 95),
            ]),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: TeachingReportPage(
              initial: (
                report: TeachingReport.teachers,
                campus: '',
                parameter: '',
              ),
            ),
          ),
          onGenerateRoute: (settings) {
            pushed.add(settings);
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('已打开下一页')),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppDataHero), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppTitleBar),
        matching: find.text('老师履职'),
      ),
      findsOneWidget,
    );
    expect(find.text('先关注'), findsNothing);
    final tiles = tester.widget<AppDataTiles>(find.byType(AppDataTiles));
    expect(tiles.items.map((tile) => tile.label), [
      '平均及时率',
      '签到准时率',
      '批改率',
      '点评质量',
    ]);
    expect(tiles.items.first.value, '87.5');
    expect(tiles.items.first.caption, '最低 老师1 80%');

    await tester.tap(find.text('平均及时率'));
    await tester.pumpAndSettle();
    final request = pushed.single.arguments! as TeachingRequest;
    expect(request.report, TeachingReport.teacher);
    expect(request.parameter, '1');
  });

  testWidgets('点评链概况、作品行、翻页和点超时数筛选', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo({
      'date': '',
      'dates': ['2026-11-30', '2026-12-01'],
      'total': 30,
      'reviewed': 20,
      'inReview': 2,
      'done': 5,
      'overdue': 1,
      'leadOverdue': 0,
      'current': 1,
      'size': 24,
      'records': [
        {
          'id': 'w1',
          'title': '石膏头像写生',
          'subject': '素描',
          'studentName': '林小雨',
          'overdue': true,
        },
      ],
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          teachingOverviewRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: TeachingReportPage(
              initial: (
                report: TeachingReport.reviewChain,
                campus: '',
                parameter: '',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('作品点评链'), findsOneWidget);
    expect(find.byType(AppDataHero), findsNothing);
    final tiles = tester.widget<AppDataTiles>(find.byType(AppDataTiles));
    expect(tiles.items.map((tile) => tile.label), [
      '已点评',
      '已复核',
      '点评超时',
      '复核超时',
    ]);
    expect(tiles.items.first.value, '20');
    expect(tiles.items.first.caption, '共提交 30 份');
    expect(tiles.items[1].caption, '另有 2 份在复核中');
    expect(find.text('全部日期'), findsOneWidget);
    expect(find.text('12-01'), findsOneWidget);
    expect(find.text('石膏头像写生'), findsOneWidget);
    expect(find.text('点评超时'), findsWidgets);
    expect(find.textContaining('第 1 / 2 页'), findsOneWidget);
    expect(find.widgetWithText(AppPlainButton, '下一页'), findsOneWidget);

    await tester.tap(find.text('点一下只看这些'));
    await tester.pumpAndSettle();
    expect(Uri.splitQueryString(repo.requests.last.parameter), {
      'filter': 'overdue',
      'current': '1',
    });
    expect(find.text('作品点评链'), findsOneWidget);
    expect(find.textContaining('只看点评超时'), findsOneWidget);

    await tester.tap(find.text('再点一下看全部'));
    await tester.pumpAndSettle();
    expect(Uri.splitQueryString(repo.requests.last.parameter), {
      'current': '1',
    });
  });
}
