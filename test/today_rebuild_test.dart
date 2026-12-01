// 今日页的重建范围：打勾、切换筛选、取回同样的看板时，只重建受影响的区块。
// 数的是 TodayPage 子树里重建的 Element 个数（debugOnRebuildDirtyWidget）。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/features/today/data/today_repository.dart';
import 'package:the_road_of_art_flutter/features/today/state/today_controller.dart';
import 'package:the_road_of_art_flutter/features/today/ui/today_page.dart';

class _Repo implements TodayRepository {
  _Repo(this.account);

  final DemoAccount account;

  Future<ApiResponse> _post(
    String path, [
    Map<String, dynamic> body = const {},
  ]) async {
    final match = DemoBackend.platform.match('POST', path)!;
    final data = await match.handler(
      DemoRequest(
        method: 'POST',
        path: path,
        query: const <String, dynamic>{},
        body: body,
        headers: <String, dynamic>{'app-token': account.token},
      ),
    );
    return ApiResponse(code: 0, msg: 'ok', data: data);
  }

  @override
  Future<ApiResponse> board() => _post('/app/today/board');

  @override
  Future<ApiResponse> complete(String id) =>
      _post('/app/today/step/complete', {'id': id});

  @override
  Future<ApiResponse> reopen(String id) =>
      _post('/app/today/step/reopen', {'id': id});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

late ProviderContainer _container;

Future<void> _pump(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final storage = AppStorage(await SharedPreferences.getInstance());
  await DemoStore.init();
  await DemoStore.reset();
  registerDemoFixtures();
  final repository = _Repo(DemoAccounts.student);
  _container = ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(storage),
      todayRepositoryProvider.overrideWithValue(repository),
      todayRoleProvider.overrideWith((ref) => 'student'),
      todayControllerProvider.overrideWith(
        (ref) => TodayController(repository, enabled: true),
      ),
    ],
  );
  addTearDown(_container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: _container,
      child: MaterialApp(
        home: Scaffold(body: SizedBox(width: 950, height: 732, child: page)),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 数一段操作里 TodayPage 子树重建了多少个 Element。
Future<int> _count(WidgetTester tester, Future<void> Function() body) async {
  var count = 0;
  final previous = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    if (element.widget is TodayPage ||
        element.findAncestorWidgetOfExactType<TodayPage>() != null) {
      count++;
    }
  };
  try {
    await body();
  } finally {
    debugOnRebuildDirtyWidget = previous;
  }
  return count;
}

void main() {
  setUpAll(() async {
    for (final font in {
      'Barlow': 'assets/fonts/Barlow-SemiBold.ttf',
      'Manrope': 'assets/fonts/Manrope Medium.ttf',
      'PingFang SC': 'assets/fonts/ttf/PingFangSC-Regular.otf',
    }.entries) {
      await (FontLoader(font.key)..addFont(rootBundle.load(font.value))).load();
    }
  });

  testWidgets('rebuild counts', (tester) async {
    await _pump(tester, const TodayPage());
    final board = _container.read(todayControllerProvider).board!;
    final practice = board.steps.firstWhere((s) => s.kind == 'practice');

    final mark = find.bySemanticsLabel('打勾：${practice.title}');
    await tester.ensureVisible(mark);
    await _settle(tester);
    final tick = await _count(tester, () async {
      await tester.tap(mark);
      await _settle(tester);
    });

    final refresh = await _count(tester, () async {
      await _container.read(todayControllerProvider.notifier).refresh();
      await _settle(tester);
    });

    final filter = await _count(tester, () async {
      _container
          .read(todayControllerProvider.notifier)
          .setFilter(TodayFilter.open);
      await _settle(tester);
    });

    // ignore: avoid_print
    print('REBUILDS tick=$tick refresh=$refresh filter=$filter');
    await tester.pump(const Duration(seconds: 3));
  });
}
