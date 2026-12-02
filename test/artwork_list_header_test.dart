import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/app/router/route_paths.dart';
import 'package:the_road_of_art_flutter/core/demo/data/demo_artwork_store.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/excellent_artworks_page.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/lead_reviews_page.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/student_artworks_view.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/teacher_artworks_view.dart';
import 'package:the_road_of_art_flutter/features/teaching_overview/data/teaching_overview_repository.dart';

/// 从列表页推出去的路由，按顺序记下来。
final _pushed = <RouteSettings>[];

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required DemoAccount account,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': account.token,
  });
  final prefs = await SharedPreferences.getInstance();
  await DemoStore.init();
  await DemoStore.reset();
  DemoArtworkStore.clearCache();
  _pushed.clear();
  tester.view.physicalSize = const Size(814, 680);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
      child: MaterialApp(
        theme: AppTheme.light,
        onGenerateRoute: (settings) {
          if (settings.name == Navigator.defaultRouteName) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) =>
                  Scaffold(backgroundColor: AppColors.page, body: page),
            );
          }
          _pushed.add(settings);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('已打开下一页')),
          );
        },
      ),
    ),
  );
  await _settle(tester);
}

/// 演示接口有模拟延迟，加载指示器会一直出帧，所以按固定时长推进。
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

Finder _inTitleBar(Finder matching) =>
    find.descendant(of: find.byType(AppTitleBar), matching: matching);

void main() {
  setUpAll(registerDemoFixtures);

  testWidgets('作品档案：普通页头，上传作品是唯一的主按钮，四张数字卡', (tester) async {
    await _pump(
      tester,
      const StudentArtworksView(),
      account: DemoAccounts.student,
    );
    expect(find.byType(AppDataHero), findsNothing);
    expect(_inTitleBar(find.text('作品档案')), findsOneWidget);
    expect(_inTitleBar(find.widgetWithText(AppButton, '上传作品')), findsOneWidget);
    expect(find.byType(AppButton), findsOneWidget);
    expect(
      _inTitleBar(find.widgetWithText(AppPlainButton, '优秀作品墙')),
      findsOneWidget,
    );
    final tiles = tester.widget<AppDataTiles>(find.byType(AppDataTiles));
    expect(tiles.items.map((tile) => tile.label), [
      '全部作品',
      '已点评',
      '平均分',
      '连续练习',
    ]);
    // 原来环上的已点评比例并进了数字卡。
    expect(tiles.items[1].unit, '%');
    expect(tiles.items[1].ratio, isNotNull);

    await tester.tap(find.text('优秀作品墙'));
    await _settle(tester);
    expect(_pushed.single.name, RoutePaths.excellentArtworks);
    await _unmount(tester);
  });

  testWidgets('校长的全部作品：普通页头，已超时这张卡打开只看超时的点评链', (tester) async {
    await _pump(
      tester,
      const TeacherArtworksView(),
      account: DemoAccounts.principal,
    );
    expect(find.byType(AppDataHero), findsNothing);
    expect(_inTitleBar(find.text('全部作品')), findsOneWidget);
    expect(_inTitleBar(find.text('点评设置')), findsOneWidget);
    expect(_inTitleBar(find.text('优秀作品墙')), findsOneWidget);
    expect(find.byType(AppButton), findsNothing);
    expect(find.text('看作品点评链'), findsNothing);
    final tiles = tester.widget<AppDataTiles>(find.byType(AppDataTiles));
    expect(tiles.items.map((tile) => tile.label), ['待点评', '已超时', '已点评']);
    final overdue = tiles.items[1];
    expect(int.parse(overdue.value), greaterThan(0));

    await tester.tap(find.text('已超时'));
    await _settle(tester);
    expect(_pushed.single.name, RoutePaths.teachingOverview);
    final request = _pushed.single.arguments! as TeachingRequest;
    expect(request.report, TeachingReport.reviewChain);
    expect(request.parameter, 'filter=overdue');
    await _unmount(tester);
  });

  testWidgets('老师的作品点评保留头图和「开始点评」', (tester) async {
    await _pump(
      tester,
      const TeacherArtworksView(),
      account: DemoAccounts.teacher,
    );
    expect(find.byType(AppDataHero), findsOneWidget);
    expect(find.byType(AppTitleBar), findsNothing);
    expect(find.text('作品点评'), findsOneWidget);
    expect(find.text('开始点评'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('组长的复核池保留头图', (tester) async {
    await _pump(
      tester,
      const LeadReviewsPage(),
      account: DemoAccounts.groupLeader,
    );
    expect(find.byType(AppDataHero), findsOneWidget);
    expect(find.text('复核池'), findsOneWidget);
    await _unmount(tester);
  });

  testWidgets('优秀作品墙：只有页头、科目筛选和作品墙', (tester) async {
    await _pump(
      tester,
      const ExcellentArtworksPage(),
      account: DemoAccounts.student,
    );
    expect(find.byType(AppDataHero), findsNothing);
    expect(find.byType(AppDataTiles), findsNothing);
    expect(_inTitleBar(find.text('优秀作品墙')), findsOneWidget);
    expect(find.byType(AppFilterBar<String>), findsOneWidget);
    expect(find.byType(AppImageTile), findsWidgets);

    await tester.tap(find.text('色彩'));
    await _settle(tester);
    expect(find.byType(AppImageTile), findsWidgets);
    await _unmount(tester);
  });
}
