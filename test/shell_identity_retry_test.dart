// 外壳身份：myInfo 失败一次后自动重试，作品、学情页不会停在「正在确认账号身份」。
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
import 'package:the_road_of_art_flutter/features/shell/state/shell_controller.dart';

class _FlakyShellRepository extends ShellRepository {
  _FlakyShellRepository({
    required super.storage,
    required super.client,
    required this.failures,
  });

  int failures;
  int myInfoCalls = 0;

  @override
  Future<ApiResponse> getMyInfo() {
    myInfoCalls++;
    if (failures > 0) {
      failures--;
      return Future.value(ApiResponse.failure('网络连接失败'));
    }
    return super.getMyInfo();
  }
}

Future<ProviderContainer> _setUp(int failures) async {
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
        (ref) => _FlakyShellRepository(
          storage: ref.watch(appStorageProvider),
          client: ref.watch(apiClientProvider),
          failures: failures,
        ),
      ),
    ],
  );
}

void main() {
  setUpAll(() => registerPlatformCoreFixtures(DemoBackend.platform));

  testWidgets('a failed myInfo is retried without waiting for the poll', (
    tester,
  ) async {
    final container = await _setUp(2);
    container.read(shellControllerProvider.notifier);
    final repository =
        container.read(shellRepositoryProvider) as _FlakyShellRepository;

    await tester.pump(const Duration(seconds: 1));
    expect(repository.myInfoCalls, 1);
    expect(container.read(shellControllerProvider).user.role, isEmpty);

    // 第一次重试 2 秒后仍失败，第二次 5 秒后成功，远早于 30 秒轮询。
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(repository.myInfoCalls, 3);
    expect(container.read(shellControllerProvider).user.role, 'teacher');

    // 拿到身份后不再额外重试。
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(repository.myInfoCalls, 3);

    container.dispose();
  });

  testWidgets('retries stop after the backoff list and leave the poll', (
    tester,
  ) async {
    final container = await _setUp(100);
    container.read(shellControllerProvider.notifier);
    final repository =
        container.read(shellRepositoryProvider) as _FlakyShellRepository;

    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(
      repository.myInfoCalls,
      1 + ShellController.identityRetryDelays.length,
    );

    container.dispose();
  });
}
