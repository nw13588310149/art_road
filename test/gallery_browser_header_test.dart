import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/app/router/route_paths.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/gallery/ui/gallery_page.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  setUpAll(registerDemoFixtures);

  // 外壳内容区 950 / 814 对应 1180×820 和 1024×768。
  for (final width in [950.0, 814.0]) {
    testWidgets('素材中心是普通页头加白卡，页头里能切科目、进我的收藏（$width）', (tester) async {
      SharedPreferences.setMockInitialValues({
        'token': DemoAccounts.student.token,
      });
      final prefs = await SharedPreferences.getInstance();
      await DemoStore.init();
      await DemoStore.reset();
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final opened = <String?>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [appStorageProvider.overrideWithValue(AppStorage(prefs))],
          child: MaterialApp(
            theme: AppTheme.light,
            onGenerateRoute: (settings) {
              if (settings.name != '/') opened.add(settings.name);
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => Scaffold(
                  backgroundColor: AppColors.page,
                  body: settings.name == '/'
                      ? const GalleryPage()
                      : const SizedBox.shrink(),
                ),
              );
            },
          ),
        ),
      );
      await _settle(tester);

      // 没有头图和数字卡。
      expect(find.byType(AppDataHero), findsNothing);
      expect(find.byType(AppDataTiles), findsNothing);
      for (final gone in ['名师范画', '看这幅', '素材总数', '学生优秀作品']) {
        expect(find.text(gone), findsNothing, reason: gone);
      }

      // 页头：名称、四个科目、搜索、排序和「我的收藏」在同一行。
      final bar = find.byType(AppTitleBar);
      expect(bar, findsOneWidget);
      for (final label in ['素材中心', '全部', '素描', '色彩', '速写', '最新', '我的收藏']) {
        expect(
          find.descendant(of: bar, matching: find.text(label)),
          findsOneWidget,
          reason: label,
        );
      }
      expect(
        find.descendant(of: bar, matching: find.byType(AppSearchField)),
        findsOneWidget,
      );
      expect(find.text('全部题材'), findsOneWidget);
      expect(find.textContaining('共 24 幅'), findsOneWidget);

      await tester.tap(find.descendant(of: bar, matching: find.text('素描')));
      await _settle(tester);
      expect(find.textContaining('共 9 幅'), findsOneWidget);
      expect(find.text('石膏'), findsOneWidget);

      await tester.tap(find.text('我的收藏'));
      await _settle(tester);
      expect(opened, [RoutePaths.myCollection]);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  }
}
