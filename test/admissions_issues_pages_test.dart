// 招生工作台和学生问题两页的交互：一屏一个主按钮、在抽屉里记一轮沟通、校长只读、
// 老师复查后标记已解决，以及 1024×768 下不溢出。招生老师的工作台保留渐变头图，
// 只读的招生数据和学生问题用普通页头。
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
import 'package:the_road_of_art_flutter/features/admissions/ui/admissions_hero.dart';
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

/// 页签的名称和数量画在同一段文字里。
Finder _tab(String label) => find
    .descendant(
      of: find.byWidgetPredicate((widget) => widget is AppViewTabs),
      matching: find.textContaining(label, findRichText: true),
    )
    .first;

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.ensureVisible(_tab(label));
  await tester.pump();
  await tester.tap(_tab(label));
  await _settle(tester);
}

void main() {
  setUpAll(registerDemoFixtures);

  group('招生工作台', () {
    testWidgets('默认打开「今天要联系」：下一位要联系的人、唯一的主按钮和跟进规则', (tester) async {
      await _mount(tester, DemoAccounts.admissionsTeacher, const AdmissionsPage());
      // 招生老师有真实的「下一位要联系」，头图保留。
      expect(
        find.descendant(
          of: find.byType(AdmissionsHero),
          matching: find.text('招生工作台'),
        ),
        findsOneWidget,
      );
      expect(find.byType(AppTitleBar), findsNothing);
      expect(find.textContaining('下一位要联系'), findsOneWidget);
      expect(find.text('今天还要联系 4 位'), findsOneWidget);
      expect(_primary('去跟进'), findsOneWidget);
      expect(_primary('新增线索'), findsNothing);
      expect(find.byType(AppButton), findsOneWidget);
      expect(find.text('跟进规则'), findsOneWidget);
      expect(find.text('转化漏斗'), findsOneWidget);
      // 下一位不在下面的清单里再出现一次。
      expect(find.byType(AdmissionsLeadRow), findsNWidgets(4));
    });

    testWidgets('「全部线索」按该什么时候联系分组，可以按阶段细分', (tester) async {
      await _mount(tester, DemoAccounts.admissionsTeacher, const AdmissionsPage());
      await _openTab(tester, '全部线索');
      expect(find.byType(AdmissionsGroupTitle), findsNWidgets(6));
      for (final group in ['已超时 2', '今天 3', '之后 2', '暂缓 1', '已结束 3']) {
        expect(
          find.textContaining(group, findRichText: true),
          findsOneWidget,
          reason: group,
        );
      }
      expect(find.byType(AdmissionsLeadRow), findsNWidgets(12));
      expect(_primary('新增线索'), findsOneWidget);

      await tester.tap(find.text('全部阶段'));
      await _settle(tester);
      await tester.tap(find.text('已成交 2'));
      await _settle(tester);
      expect(find.byType(AdmissionsLeadRow), findsNWidgets(2));
    });

    testWidgets('第 3 次沟通选「继续跟进」时提示保存后进入公共池', (tester) async {
      await _mount(tester, DemoAccounts.admissionsTeacher, const AdmissionsPage());
      await tester.ensureVisible(find.textContaining('秦朗月').first);
      await tester.tap(find.textContaining('秦朗月').first);
      await _settle(tester);
      expect(find.text('第 3 次沟通'), findsOneWidget);
      expect(find.textContaining('保存后线索会进入公共池'), findsOneWidget);
      expect(find.text('下次什么时候联系'), findsNothing);

      Finder inDrawer(Finder finder) =>
          find.descendant(of: find.byType(AppDrawer), matching: finder);
      await tester.tap(inDrawer(find.text('已报名')));
      await tester.pump();
      expect(find.textContaining('保存后线索会进入公共池'), findsNothing);
      expect(find.textContaining('保存后登记为成交'), findsOneWidget);
    });

    testWidgets('在抽屉里记下第 2 次沟通，次数随之更新', (tester) async {
      await _mount(tester, DemoAccounts.admissionsTeacher, const AdmissionsPage());
      expect(find.textContaining('1/3 次'), findsWidgets);
      await tester.ensureVisible(find.textContaining('顾以宁').first);
      await tester.tap(find.textContaining('顾以宁').first);
      await _settle(tester);
      expect(find.text('第 2 次沟通'), findsOneWidget);
      expect(_primary('保存第 2 次沟通'), findsOneWidget);

      await tester.tap(find.text('保存第 2 次沟通'));
      await _settle(tester);
      expect(find.text('请写下这次沟通的摘要'), findsOneWidget);

      Finder inDrawer(Finder finder) =>
          find.descendant(of: find.byType(AppDrawer), matching: finder);
      await tester.enterText(
        inDrawer(find.byType(EditableText)).first,
        '介绍了周末素描课安排，家长约周六来试听。',
      );
      // 结果选项就在表单里，不用滚动。
      await tester.tap(inDrawer(find.text('已约到访')));
      await tester.pump();
      await tester.tap(find.text('保存第 2 次沟通'));
      await _settle(tester);
      expect(find.text('保存第 2 次沟通'), findsNothing);
      // 约到明天，顾以宁离开「今天要联系」；在全部线索里是「已约到访」、2/3 次。
      expect(find.textContaining('顾以宁'), findsNothing);
      // 等「已记录」的提示消失，它盖在页签上面。
      await tester.pump(const Duration(seconds: 5));
      await _settle(tester);
      await _openTab(tester, '全部线索');
      final row = find.ancestor(
        of: find.textContaining('顾以宁'),
        matching: find.byType(AdmissionsLeadRow),
      );
      expect(
        find.descendant(of: row, matching: find.text('已约到访 · 沟通 2/3 次')),
        findsOneWidget,
      );
    });

    testWidgets('校长看到只读的招生数据和招生老师的工作情况', (tester) async {
      await _mount(tester, DemoAccounts.principal, const AdmissionsPage());
      // 只读没有「下一位」，不用头图：页头写名称，右侧刷新，数字卡照旧。
      expect(find.byType(AppDataHero), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppTitleBar),
          matching: find.text('招生数据'),
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('刷新招生数据'), findsOneWidget);
      for (final label in ['今天要联系', '已超时', '公共池', '近 7 日成交']) {
        expect(
          find.descendant(
            of: find.byType(AppDataTiles),
            matching: find.text(label),
          ),
          findsOneWidget,
          reason: label,
        );
      }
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
      expect(find.text('今天还要联系 4 位'), findsOneWidget);
      expect(find.text('跟进规则'), findsOneWidget);
    });

    testWidgets('1024×768 下只读的招生数据页头和数字卡不溢出', (tester) async {
      await _mount(
        tester,
        DemoAccounts.principal,
        const AdmissionsPage(),
        size: const Size(814, 680),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('招生数据'), findsOneWidget);
      expect(find.text('跟进规则'), findsOneWidget);
    });
  });

  group('学生问题', () {
    testWidgets('老师复查后标记为已解决，问题移到「已解决」', (tester) async {
      await _mount(tester, DemoAccounts.teacher, const LearningIssuesPage());
      // 普通页头，没有头图；解决率写在「已解决」那张卡上。
      expect(find.byType(AppDataHero), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppTitleBar),
          matching: find.text('学生问题'),
        ),
        findsOneWidget,
      );
      expect(find.text('解决率 33%'), findsOneWidget);
      // 到了复查时间的问题只在清单里出现一次，排在最前并标「待复查」。
      expect(find.text('待复查'), findsOneWidget);
      expect(find.textContaining('画面主次层次偏弱'), findsOneWidget);
      expect(
        tester.getTopLeft(find.textContaining('画面主次层次偏弱')).dy,
        lessThan(tester.getTopLeft(find.textContaining('明暗交界线不够稳定')).dy),
      );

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
      expect(find.byType(AppDataHero), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppTitleBar),
          matching: find.text('老师提出的问题'),
        ),
        findsOneWidget,
      );
      expect(find.text('怎么解决'), findsOneWidget);
      await tester.tap(find.textContaining('明暗交界线不够稳定'));
      await _settle(tester);
      expect(find.text('老师看到的表现'), findsOneWidget);
      expect(find.text('标记为已解决'), findsNothing);
    });

    testWidgets('1024×768 下页头和四张数字卡不溢出', (tester) async {
      await _mount(
        tester,
        DemoAccounts.principal,
        const LearningIssuesPage(),
        size: const Size(814, 680),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('学生问题'), findsOneWidget);
      expect(find.text('提出老师'), findsOneWidget);
    });
  });
}

