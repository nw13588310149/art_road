// 改密码：后端改密成功会作废全部令牌，App 清掉本地会话回登录页重新登录，不再调退出接口。
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_fixtures.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/features/personal_center/data/personal_center_repository.dart';
import 'package:the_road_of_art_flutter/features/personal_center/state/personal_center_controller.dart';
import 'package:the_road_of_art_flutter/features/shell/data/shell_repository.dart';
import 'package:the_road_of_art_flutter/features/shell/state/shell_controller.dart';

class _PasswordRepository extends PersonalCenterRepository {
  _PasswordRepository({required super.client, required this.result});

  final ApiResponse result;

  @override
  Future<ApiResponse> updatePassword({
    required String oldPassword,
    required String newPassword,
  }) async => result;
}

class _LogoutCountingShellRepository extends ShellRepository {
  _LogoutCountingShellRepository({
    required super.storage,
    required super.client,
  });

  int logoutCalls = 0;

  @override
  Future<ApiResponse> logout() {
    logoutCalls++;
    return super.logout();
  }
}

Future<(ProviderContainer, AppStorage)> _setUp(ApiResponse result) async {
  final account = DemoAccounts.student;
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': account.token,
    'schoolId': '1',
    'mobile': account.mobile,
  });
  final storage = AppStorage(await SharedPreferences.getInstance());
  final container = ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(storage),
      personalCenterRepositoryProvider.overrideWith(
        (ref) => _PasswordRepository(
          client: ref.watch(apiClientProvider),
          result: result,
        ),
      ),
      shellRepositoryProvider.overrideWith(
        (ref) => _LogoutCountingShellRepository(
          storage: ref.watch(appStorageProvider),
          client: ref.watch(apiClientProvider),
        ),
      ),
    ],
  );
  return (container, storage);
}

/// 等个人中心首次加载回包，避免容器销毁后它还在写状态。
Future<void> _loaded(ProviderContainer container) async {
  for (var i = 0; i < 100; i++) {
    if (!container.read(personalCenterControllerProvider).loading) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  setUpAll(() => registerPlatformCoreFixtures(DemoBackend.platform));

  test(
    'a successful change clears the session without calling logout',
    () async {
      final (container, storage) = await _setUp(
        const ApiResponse(code: 0, msg: 'ok', data: {'relogin': true}),
      );
      final sub = container.listen(personalCenterControllerProvider, (_, _) {});
      await _loaded(container);
      final controller = container.read(
        personalCenterControllerProvider.notifier,
      );

      final error = await controller.changePassword(
        oldPassword: 'old123456',
        newPassword: 'new123456',
      );

      expect(error, isNull);
      expect(storage.token, isEmpty);
      final shellRepository =
          container.read(shellRepositoryProvider)
              as _LogoutCountingShellRepository;
      expect(shellRepository.logoutCalls, 0);
      sub.close();
      container.dispose();
    },
  );

  test('relogin is required even when the backend omits the flag', () async {
    final (container, storage) = await _setUp(
      const ApiResponse(code: 0, msg: 'ok'),
    );
    final sub = container.listen(personalCenterControllerProvider, (_, _) {});
    await _loaded(container);
    final error = await container
        .read(personalCenterControllerProvider.notifier)
        .changePassword(oldPassword: 'old123456', newPassword: 'new123456');
    expect(error, isNull);
    expect(storage.token, isEmpty);
    sub.close();
    container.dispose();
  });

  test(
    'the top-bar logout still calls the server and clears the session',
    () async {
      final (container, storage) = await _setUp(
        const ApiResponse(code: 0, msg: 'ok'),
      );
      await container.read(shellControllerProvider.notifier).logout();
      final shellRepository =
          container.read(shellRepositoryProvider)
              as _LogoutCountingShellRepository;
      expect(shellRepository.logoutCalls, 1);
      expect(storage.token, isEmpty);
      container.dispose();
    },
  );

  test('a rejected change keeps the session and returns the message', () async {
    final (container, storage) = await _setUp(ApiResponse.failure('原密码不正确'));
    final sub = container.listen(personalCenterControllerProvider, (_, _) {});
    await _loaded(container);
    final error = await container
        .read(personalCenterControllerProvider.notifier)
        .changePassword(oldPassword: 'old123456', newPassword: 'new123456');
    expect(error, '原密码不正确');
    expect(storage.token, isNotEmpty);
    expect(passwordChangedReloginMessage, '密码已修改，请重新登录');
    sub.close();
    container.dispose();
  });
}
