// 首页首屏：myInfo / schoolList 各只请求一次（外壳、绑定学校、首页共用），
// 未读数和消息列表同时发出，本周课表和轮播、资讯同一批发出。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/campus/campus_a_registry.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/campus/campus_b_registry.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_fixtures.dart';
import 'package:the_road_of_art_flutter/core/network/api_client.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/features/home/state/home_dashboard_controller.dart';
import 'package:the_road_of_art_flutter/features/shell/state/school_binding_controller.dart';
import 'package:the_road_of_art_flutter/features/shell/state/shell_controller.dart';

class _RecordingRouter extends DemoRouter {
  _RecordingRouter(this.clock) : super('platform');

  final DateTime Function() clock;
  final calls = <({String path, DateTime at})>[];

  @override
  DemoRouteMatch? match(String method, String path) {
    calls.add((path: path, at: clock()));
    return DemoBackend.platform.match(method, path);
  }

  int count(String path) => calls.where((c) => c.path == path).length;

  DateTime firstAt(String path) => calls.firstWhere((c) => c.path == path).at;
}

const _myInfo = '/app/user/myInfo';
const _schoolList = '/app/school/v2/user/schoolList';
const _banner = '/app/user/bannerList';
const _weekCourses = '/app/school/v2/student/courseList';
const _unread = '/app/msg/getUnReadMsgCount';
const _messages = '/app/msg/list';

Future<_RecordingRouter> _coldStart(
  WidgetTester tester, {
  required String cachedRole,
}) async {
  final account = DemoAccounts.student;
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': account.token,
    'schoolId': '1',
    'mobile': account.mobile,
    if (cachedRole.isNotEmpty) 'role': cachedRole,
  });
  final storage = AppStorage(await SharedPreferences.getInstance());
  final router = _RecordingRouter(() => tester.binding.clock.now());
  final container = ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(storage),
      apiClientProvider.overrideWith((ref) {
        final client = ApiClient(storage: storage, demoRouter: router);
        ref.onDispose(client.dispose);
        return client;
      }),
    ],
  );
  // 与 ShellScaffold + HomePage 挂载时的顺序一致。
  container.read(shellControllerProvider.notifier);
  container.read(schoolBindingControllerProvider.notifier);
  container.listen(homeDashboardControllerProvider, (_, _) {});
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(container.read(homeDashboardControllerProvider).loading, isFalse);
  expect(container.read(homeDashboardControllerProvider).role, 'student');
  container.dispose();
  return router;
}

void main() {
  setUpAll(() {
    registerPlatformCoreFixtures(DemoBackend.platform);
    registerCampusFixturesPartA(DemoBackend.platform);
    registerCampusFixturesPartB(DemoBackend.platform);
  });

  testWidgets('cold start with a cached role', (tester) async {
    final router = await _coldStart(tester, cachedRole: 'student');
    expect(router.count(_myInfo), 1);
    expect(router.count(_schoolList), 1);
    expect(router.count(_weekCourses), 1);
    expect(router.firstAt(_weekCourses), router.firstAt(_banner));
    expect(router.firstAt(_unread), router.firstAt(_messages));
  });

  testWidgets('first login without a cached role', (tester) async {
    final router = await _coldStart(tester, cachedRole: '');
    expect(router.count(_myInfo), 1);
    expect(router.count(_schoolList), 1);
    expect(router.count(_weekCourses), 1);
    expect(
      router.firstAt(_weekCourses).isAfter(router.firstAt(_myInfo)),
      isTrue,
    );
  });
}
