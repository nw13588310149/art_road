// 招生工作台和学生问题两页的交互：一屏一个主按钮、在抽屉里记一轮沟通、校长只读、
// 老师复查后标记已解决，以及 1024×768 下不溢出。
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/admissions/ui/admissions_page.dart';
import 'package:the_road_of_art_flutter/features/admissions/ui/admissions_parts.dart';
import 'package:the_road_of_art_flutter/features/learning_issues/ui/learning_issues_page.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _mount(
  WidgetTester tester,
  DemoAccount account,
  Widget page, {
  Size size = const Size(970, 748),
}) async {
  SharedPreferences.setMockInitialValues({'token': account.token});
  final prefs = await SharedPreferences.getInstance();
  await DemoStore.init();
  await DemoStore.reset();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: page),
      ),
    ),
  );
  await _settle(tester);
}

Finder _primary(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(AppButton));

void main() {
  setUpAll(registerDemoFixtures);

  group('招生工作台', () {
    testWidgets('首屏是下一位要跟进的线索，「去跟进」是唯一的主按钮', (tester) async {
      await _mount(tester, DemoAccounts.admissionsTeacher, const AdmissionsPage());
      expect(find.text('招生工作台'), findsOneWidget);
      expect(find.textContaining('下一位'), findsOneWidget);
      expect(_primary('去跟进'), findsOneWidget);
      expect(_primary('新增线索'), findsNothing);
      expect(find.text('转化漏斗'), findsOneWidget);
      expect(find.byType(AppButton), findsOneWidget);
    });

    testWidgets('在抽屉里记下第 2 轮沟通，线索的轮数随之更新', (tester) async {
      await _mount(tester, DemoAccounts.admissionsTeacher, const AdmissionsPage());
      expect(find.text('1/3 轮'), findsWidgets);
      await tester.ensureVisible(find.textContaining('顾以宁').first);
      await tester.tap(find.textContaining('顾以宁').first);
      await _settle(tester);
      expect(find.text('第 2 轮 · 方案匹配'), findsOneWidget);
      expect(_primary('保存第 2 轮沟通'), findsOneWidget);

      await tester.tap(find.text('保存第 2 轮沟通'));
      await _settle(tester);
      expect(find.text('请写下这一轮沟通的摘要'), findsOneWidget);

      Finder inDrawer(Finder finder) =>
          find.descendant(of: find.byType(AppDrawer), matching: finder);
      await tester.enterText(
        inDrawer(find.byType(EditableText)).first,
        '介绍了周末素描课安排，家长约周六来试听。',
      );
      await tester.ensureVisible(inDrawer(find.text('已约到访')));
      await tester.pump();
      await tester.tap(inDrawer(find.text('已约到访')));
      await tester.pump();
      await tester.tap(find.text('保存第 2 轮沟通'));
      await _settle(tester);
      expect(find.text('第 2 轮 · 方案匹配'), findsNothing);
      // 顾以宁这一行变成「已约到访」、2/3 轮。
      final row = find.ancestor(
        of: find.textContaining('顾以宁'),
        matching: find.byType(AdmissionsLeadRow),
      );
      expect(
        find.descendant(of: row, matching: find.text('2/3 轮')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('已约到访')),
        findsOneWidget,
      );
    });

    testWidgets('校长看到只读的招生数据和招生老师的工作情况', (tester) async {
      await _mount(tester, DemoAccounts.principal, const AdmissionsPage());
      expect(find.text('招生数据'), findsOneWidget);
      expect(find.widgetWithText(AppPlainButton, '新增线索'), findsNothing);
      expect(find.text('招生老师'), findsWidgets);
      expect(find.byType(AppButton), findsNothing);

      await tester.ensureVisible(find.textContaining('顾以宁').first);
      await tester.tap(find.textContaining('顾以宁').first);
      await _settle(tester);
      expect(find.text('只读查看，线索由招生老师跟进。'), findsOneWidget);
      expect(find.textContaining('保存第'), findsNothing);
    });

    testWidgets('1024×768 下线索列表和侧栏并排，不溢出', (tester) async {
      await _mount(
        tester,
        DemoAccounts.admissionsTeacher,
        const AdmissionsPage(),
        size: const Size(814, 680),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('线索'), findsOneWidget);
      expect(find.text('转化漏斗'), findsOneWidget);
    });
  });

  group('学生问题', () {
    testWidgets('老师复查后标记为已解决，问题移到「已解决」', (tester) async {
      await _mount(tester, DemoAccounts.teacher, const LearningIssuesPage());
      expect(find.text('学生问题'), findsOneWidget);
      expect(find.text('待复查'), findsOneWidget);

      await tester.tap(find.textContaining('明暗交界线不够稳定').first);
      await _settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(AppDrawer),
          matching: find.byType(EditableText),
        ),
        '两张几何体练习的交界线已经稳定。',
      );
      await tester.tap(find.text('标记为已解决'));
      await _settle(tester);
      await tester.tap(find.text('标记为已解决').last);
      await _settle(tester);
      expect(find.text('复查说明'), findsNothing);
      expect(find.textContaining('明暗交界线不够稳定'), findsNothing);

      await tester.tap(find.text('已解决').first);
      await _settle(tester);
      expect(find.textContaining('明暗交界线不够稳定'), findsOneWidget);
    });

    testWidgets('学生看到「老师提出的问题」，不能标记解决', (tester) async {
      await _mount(tester, DemoAccounts.student, const LearningIssuesPage());
      expect(find.text('老师提出的问题'), findsOneWidget);
      expect(find.text('怎么解决'), findsOneWidget);
      await tester.tap(find.text('明暗交界线不够稳定'));
      await _settle(tester);
      expect(find.text('老师看到的表现'), findsOneWidget);
      expect(find.text('标记为已解决'), findsNothing);
    });
  });
}

