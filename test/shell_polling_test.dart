// 外壳轮询：回包和当前一致时不通知监听者；应用退到后台时停止轮询，回到前台立即补拉一次。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_fixtures.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/features/shell/data/shell_repository.dart';
import 'package:the_road_of_art_flutter/features/shell/state/school_binding_state.dart';
import 'package:the_road_of_art_flutter/features/shell/state/shell_controller.dart';
import 'package:the_road_of_art_flutter/features/shell/state/shell_state.dart';

class _CountingShellRepository extends ShellRepository {
  _CountingShellRepository({required super.storage, required super.client});

  int myInfoCalls = 0;
  int unreadCalls = 0;

  @override
  Future<ApiResponse> getMyInfo() {
    myInfoCalls++;
    return super.getMyInfo();
  }

  @override
  Future<ApiResponse> getUnreadCount() {
    unreadCalls++;
    return super.getUnreadCount();
  }
}

Future<ProviderContainer> _setUp() async {
  final account = DemoAccounts.teacher;
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': account.token,
    'schoolId': '1',
    'mobile': account.mobile,
  });
  final prefs = await SharedPreferences.getInstance();
  return ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(AppStorage(prefs)),
      shellRepositoryProvider.overrideWith(
        (ref) => _CountingShellRepository(
          storage: ref.watch(appStorageProvider),
          client: ref.watch(apiClientProvider),
        ),
      ),
    ],
  );
}

Future<void> _advance(WidgetTester tester, Duration total) async {
  const step = Duration(seconds: 5);
  for (var t = Duration.zero; t < total; t += step) {
    await tester.pump(step);
  }
}

void main() {
  setUpAll(() => registerPlatformCoreFixtures(DemoBackend.platform));

  test('shell state classes compare by value', () {
    ShellState build() => ShellState(
      navItems: buildDefaultNavItems(
        schoolCoursewareEnabled: true,
        isStaff: true,
        role: 'teacher',
      ),
      footerNavItem: buildFeedbackFooterNavItem(),
      user: const ShellUser(
        id: '1',
        nickname: '林老师',
        groupLeaderSubjects: ['素描'],
      ),
      noticeItems: const [
        ShellNoticeItem(id: 1, targetType: 2, content: '作品待点评', createTime: ''),
      ],
    );
    final a = build();
    final b = build();
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(
      a.copyWith(
        navItems: [a.navItems.first.copyWith(badge: 3), ...a.navItems.skip(1)],
      ),
      isNot(b),
    );
    expect(
      a.copyWith(user: a.user.copyWith(groupLeaderSubjects: ['色彩'])),
      isNot(b),
    );
    expect(
      const SchoolBindingState(resolved: true),
      const SchoolBindingState(resolved: true),
    );
  });

  testWidgets('unchanged polls do not notify; background pauses polling', (
    tester,
  ) async {
    final container = await _setUp();
    final controller = container.read(shellControllerProvider.notifier);
    final repository =
        container.read(shellRepositoryProvider) as _CountingShellRepository;
    await _advance(tester, const Duration(seconds: 10));
    expect(container.read(shellControllerProvider).user.id, isNotEmpty);

    var notifications = 0;
    final sub = container.listen(
      shellControllerProvider,
      (_, _) => notifications++,
    );
    final myInfoBefore = repository.myInfoCalls;
    await _advance(tester, const Duration(minutes: 2));
    expect(repository.myInfoCalls, greaterThan(myInfoBefore + 2));
    expect(notifications, 0, reason: '轮询回包不变时不应通知外壳的监听者');

    controller.pauseForBackground();
    final myInfoPaused = repository.myInfoCalls;
    final unreadPaused = repository.unreadCalls;
    await _advance(tester, const Duration(minutes: 3));
    expect(repository.myInfoCalls, myInfoPaused);
    expect(repository.unreadCalls, unreadPaused);

    controller.resumeFromBackground();
    await tester.pump(const Duration(seconds: 1));
    expect(repository.unreadCalls, unreadPaused + 1);
    await _advance(tester, const Duration(seconds: 35));
    expect(repository.myInfoCalls, greaterThan(myInfoPaused));

    sub.close();
    container.dispose();
  });
}
