import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/data/toolbox_dock_preferences.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/state/toolbox_dock_controller.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/state/page_tools_controller.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/data/toolbox_catalog.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/ui/floating_toolbox_host.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/ui/toolbox_route_observer.dart';
import 'package:the_road_of_art_flutter/features/art_toolbox/ui/widgets/toolbox_companion.dart';

const _handleKey = ValueKey('floating-toolbox-handle');

Future<GlobalKey<NavigatorState>> _pumpHost(
  WidgetTester tester,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final observer = ToolboxRouteObserver();
  addTearDown(observer.dispose);
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  final navigator = GlobalKey<NavigatorState>();
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('token', DemoAccounts.student.token);
  final storage = AppStorage(prefs);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appStorageProvider.overrideWithValue(storage)],
      child: MaterialApp(
        navigatorKey: navigator,
        navigatorObservers: [observer],
        builder: (_, child) =>
            FloatingToolboxHost(observer: observer, child: child!),
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) =>
              Scaffold(body: Center(child: Text('业务页面 ${settings.name}'))),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.getSize(find.byType(ToolboxCompanion)).height, 64);
  // 默认停在右边：入口一直占到屏幕右缘，休息时小画贴着真正的屏幕边。
  expect(tester.getRect(find.byType(ToolboxCompanion)).right, size.width);
  expect(tester.getSize(find.byType(ToolboxCompanion)).width, 72);
  await tester.tap(find.byKey(_handleKey));
  await tester.pumpAndSettle();
  return navigator;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'snap uses nearest of all four safe edges and adapts to resized bounds',
    () {
      const bounds = Rect.fromLTRB(8, 8, 1112, 752);
      final cases = <Offset, ToolboxDockEdge>{
        const Offset(15, 320): ToolboxDockEdge.left,
        const Offset(1100, 320): ToolboxDockEdge.right,
        const Offset(500, 15): ToolboxDockEdge.top,
        const Offset(500, 740): ToolboxDockEdge.bottom,
      };
      for (final entry in cases.entries) {
        final dock = ToolboxDockGeometry.snap(entry.key, bounds);
        expect(dock.edge, entry.value);
        const resized = Rect.fromLTRB(32, 20, 700, 310);
        final position = ToolboxDockGeometry.resolve(dock, resized);
        expect(position.dx, inInclusiveRange(resized.left, resized.right));
        expect(position.dy, inInclusiveRange(resized.top, resized.bottom));
      }
      expect(
        ToolboxDockGeometry.snap(const Offset(-500, -500), Rect.zero).fraction,
        0,
      );
    },
  );

  test(
    'position survives a new controller and corrupt preferences fall back',
    () async {
      final repository = ToolboxDockPreferences();
      await repository.save(
        const ToolboxDockPosition(edge: ToolboxDockEdge.left, fraction: 0.3),
      );
      final controller = ToolboxDockController(repository);
      await Future<void>.delayed(Duration.zero);
      expect(controller.state.edge, ToolboxDockEdge.left);
      expect(controller.state.fraction, 0.3);
      controller.dispose();
      SharedPreferences.setMockInitialValues({
        ToolboxDockPreferences.edgeKey: 'invalid',
        ToolboxDockPreferences.fractionKey: double.nan,
      });
      final fallback = await repository.load();
      expect(fallback.edge, ToolboxDockEdge.right);
      expect(fallback.fraction, 0.64);
    },
  );

  for (final size in [
    const Size(1180, 820),
    const Size(1024, 768),
    const Size(720, 400),
  ]) {
    testWidgets('single column tools and bounded options at $size', (
      tester,
    ) async {
      final nav = await _pumpHost(tester, size);
      final rail = find.byKey(const ValueKey('professional-tool-rail'));
      expect(tester.getSize(rail).width, 52);
      expect(tester.getRect(rail).bottom, lessThanOrEqualTo(size.height));
      await tester.tap(find.bySemanticsLabel('在当前页面使用构图网格'));
      await tester.pumpAndSettle();
      final options = tester.getRect(
        find.byKey(const ValueKey('page-tool-options')),
      );
      expect(options.width, 300);
      expect(options.bottom, lessThanOrEqualTo(size.height));
      expect(options.left, greaterThanOrEqualTo(0));
      expect(find.byKey(const ValueKey('page-tool-lines')), findsOneWidget);
      final c = ProviderScope.containerOf(
        tester.element(find.byType(FloatingToolboxHost)),
      );
      await tester.tap(find.text('4 × 4'));
      await tester.pump();
      expect(c.read(pageToolsProvider).grid, 4);
      await tester.tap(find.bySemanticsLabel('撤销工具调整'));
      await tester.pump();
      expect(c.read(pageToolsProvider).grid, 3);
      await tester.tap(find.bySemanticsLabel('收起工具参数'));
      await tester.pumpAndSettle();
      expect(c.read(pageToolsProvider).tool, ArtTool.grid);
      await tester.tap(find.bySemanticsLabel('在当前页面使用明度检查'));
      await tester.pumpAndSettle();
      expect(c.read(pageToolsProvider).tool, ArtTool.value);
      await nav.currentState!.maybePop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('page-tool-options')), findsNothing);
      expect(find.text('业务页面 /'), findsOneWidget);
      nav.currentState!.pushNamed<void>('/notes');
      await tester.pumpAndSettle();
      expect(c.read(pageToolsProvider).tool, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('precision mode frees canvas, supports exit and restores rail', (
    tester,
  ) async {
    await _pumpHost(tester, const Size(1024, 768));
    await tester.tap(find.bySemanticsLabel('在当前页面使用取色与色卡'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('page-color-sampler')), findsOneWidget);
    expect(find.byKey(const ValueKey('professional-tool-rail')), findsNothing);
    expect(find.byType(ToolboxCompanion), findsOneWidget);
    expect(find.byKey(const ValueKey('page-tool-options')), findsNothing);
    await tester.tap(find.text('调整'));
    await tester.pumpAndSettle();
    expect(find.text('复制色值'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('page-color-sampler')), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('结束当前页面工具'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('page-color-sampler')), findsNothing);
    expect(find.bySemanticsLabel('恢复页面操作'), findsOneWidget);
  });

  testWidgets('the rail lists eight quick tools and fits both iPad sizes', (
    tester,
  ) async {
    for (final size in [const Size(1180, 820), const Size(1024, 768)]) {
      await _pumpHost(tester, size);
      final rail = tester.getRect(
        find.byKey(const ValueKey('professional-tool-rail')),
      );
      expect(rail.height, 156 + 8 * 44);
      expect(rail.bottom, lessThanOrEqualTo(size.height));
      for (final name in [
        '构图网格',
        '明度检查',
        '冷暖分布',
        '镜像翻转',
        '比例测量',
        '透视辅助',
        '取色与色卡',
        '速写计时',
      ]) {
        expect(find.bySemanticsLabel('在当前页面使用$name'), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('perspective guides: type chips and draggable vanishing points', (
    tester,
  ) async {
    await _pumpHost(tester, const Size(1024, 768));
    await tester.tap(find.bySemanticsLabel('在当前页面使用透视辅助'));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(FloatingToolboxHost)),
    );
    expect(find.byKey(const ValueKey('page-tool-lines')), findsOneWidget);
    expect(find.byKey(const ValueKey('vanishing-point-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('vanishing-point-1')), findsNothing);
    final options = tester.getRect(
      find.byKey(const ValueKey('page-tool-options')),
    );
    expect(options.bottom, lessThanOrEqualTo(768));

    await tester.tap(find.text('两点透视'));
    await tester.pump();
    expect(c.read(pageToolsProvider).vanishingCount, 2);
    await tester.tap(find.bySemanticsLabel('收起工具参数'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('vanishing-point-1')), findsOneWidget);
    // 右边的灭点默认不在贴边的工具栏下面，拖得到。
    expect(
      tester.getCenter(find.byKey(const ValueKey('vanishing-point-1'))).dx + 12,
      lessThan(
        tester
            .getRect(find.byKey(const ValueKey('professional-tool-rail')))
            .left,
      ),
    );

    // 拖左边的灭点：它移动，右边的灭点跟着换到同一条视平线上。
    await tester.drag(
      find.byKey(const ValueKey('vanishing-point-0')),
      const Offset(200, 100),
    );
    await tester.pump();
    final points = c.read(pageToolsProvider).vanishing;
    expect(points[0].dx, greaterThan(.15));
    expect(points[0].dy, greaterThan(.5));
    expect(points[1].dy, points[0].dy);
    expect(points[1].dx, .9);
    // 辅助线不挡页面：下面的业务页面还在。
    expect(find.text('业务页面 /'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('temperature map covers the page until the page is shown', (
    tester,
  ) async {
    await _pumpHost(tester, const Size(1024, 768));
    await tester.tap(find.bySemanticsLabel('在当前页面使用冷暖分布'));
    await tester.pump();
    expect(find.text('正在分析当前页面'), findsOneWidget);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    final c = ProviderScope.containerOf(
      tester.element(find.byType(FloatingToolboxHost)),
    );
    final shares = c.read(pageToolsProvider).shares;
    expect(shares, isNotNull);
    expect(shares!.reduce((a, b) => a + b), moreOrLessEquals(1));
    // 测试页面是白底黑字：几乎全是中性灰。
    expect(shares[2], greaterThan(.9));
    expect(find.byKey(const ValueKey('page-temperature-map')), findsOneWidget);
    expect(find.text('中性灰'), findsOneWidget);

    // 调「中性灰范围」后重新分析，占比会更新。
    expect(c.read(pageToolsProvider).neutralChroma, 24);
    await tester.ensureVisible(find.bySemanticsLabel('增大中性灰范围'));
    await tester.tap(find.bySemanticsLabel('增大中性灰范围'));
    await tester.pump();
    expect(c.read(pageToolsProvider).neutralChroma, 25);
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(c.read(pageToolsProvider).shares, isNotNull);

    await tester.ensureVisible(find.text('显示原页面'));
    await tester.tap(find.text('显示原页面'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('page-temperature-map')), findsNothing);
    expect(c.read(pageToolsProvider).shares, isNull);

    await tester.tap(find.bySemanticsLabel('收起工具参数'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('结束当前页面工具'));
    await tester.pumpAndSettle();
    expect(c.read(pageToolsProvider).tool, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drag handle moves rail without opening options, tap collapses', (
    tester,
  ) async {
    await _pumpHost(tester, const Size(1180, 820));
    await tester.drag(find.byKey(_handleKey), const Offset(-1000, -100));
    await tester.pumpAndSettle();
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('professional-tool-rail')))
          .dx,
      8,
    );
    expect(find.byKey(const ValueKey('page-tool-options')), findsNothing);
    // 工具栏顶部是关闭图标，点它收回小画。
    expect(
      find.descendant(
        of: find.byKey(_handleKey),
        matching: find.byIcon(Icons.close_rounded),
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('收起工具栏，拖动可移动'), findsOneWidget);
    await tester.tap(find.byKey(_handleKey));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('恢复页面操作'), findsNothing);
    expect(find.byKey(_handleKey), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(find.byType(ToolboxCompanion), findsOneWidget);
  });

  testWidgets(
    'mascot drag stays collapsed and expansion preserves dock anchor',
    (tester) async {
      await _pumpHost(tester, const Size(1024, 768));
      await tester.tap(find.byKey(_handleKey));
      await tester.pumpAndSettle();
      final mascot = find.byType(ToolboxCompanion);
      await tester.drag(find.byKey(_handleKey), const Offset(-850, -200));
      await tester.pumpAndSettle();
      expect(mascot, findsOneWidget);
      expect(
        find.byKey(const ValueKey('professional-tool-rail')),
        findsNothing,
      );
      final anchor = tester.getTopLeft(mascot);
      await tester.tap(find.byKey(_handleKey));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(mascot), anchor);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dialogs, direct toolbox and logout hide global rail', (
    tester,
  ) async {
    final nav = await _pumpHost(tester, const Size(1024, 768));
    showDialog<void>(
      context: nav.currentContext!,
      builder: (_) => const AlertDialog(title: Text('确认操作')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(_handleKey), findsNothing);
    nav.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(_handleKey), findsOneWidget);
    nav.currentState!.pushNamed<void>('/toolbox');
    await tester.pumpAndSettle();
    expect(find.byKey(_handleKey), findsNothing);
    nav.currentState!.pushNamedAndRemoveUntil('/login', (_) => false);
    await tester.pumpAndSettle();
    expect(find.byKey(_handleKey), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'timer continues collapsed, pauses in full toolbox, restores source',
    (tester) async {
      await _pumpHost(tester, const Size(1024, 768));
      await tester.tap(find.bySemanticsLabel('在当前页面使用速写计时'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始计时'));
      await tester.tap(find.bySemanticsLabel('收起工具参数'));
      await tester.pump();
      final c = ProviderScope.containerOf(
        tester.element(find.byType(FloatingToolboxHost)),
      );
      expect(c.read(pageToolsProvider).running, isTrue);
      await tester.tap(find.bySemanticsLabel('打开完整工具箱，17 个工具'));
      await tester.pumpAndSettle();
      // 全局工作台自己有「画室工具箱」的页头，首页不再画一遍；分组标题只有一处。
      expect(find.text('画室工具箱'), findsOneWidget);
      expect(find.text('看画分析'), findsOneWidget);
      expect(find.byKey(_handleKey), findsNothing);
      expect(c.read(pageToolsProvider).running, isFalse);
      await tester.tap(find.text('收起工具'));
      await tester.pumpAndSettle();
      expect(find.text('业务页面 /'), findsOneWidget);
      expect(c.read(pageToolsProvider).tool, ArtTool.quickSketch);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
