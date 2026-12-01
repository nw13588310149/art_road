import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../constants/app_constants.dart';
import '../demo/demo_backend.dart';
import '../network/api_client.dart';
import '../network/api_unauthorized_handler.dart';
import '../network/chat_socket_service.dart';
import '../storage/app_storage.dart';
import '../../features/shell/state/school_binding_controller.dart';
import '../../features/shell/state/shell_controller.dart';
import '../../features/smart_campus/state/smart_campus_controller.dart';
import '../../features/ai_chat/state/ai_chat_controller.dart';

final appStorageProvider = Provider<AppStorage>((ref) {
  throw UnimplementedError('AppStorage provider must be overridden in main().');
});

final demoSessionProvider = Provider<bool>((ref) {
  final storage = ref.watch(appStorageProvider);
  final session = storage.sessionToken;
  session.addListener(ref.invalidateSelf);
  ref.onDispose(() => session.removeListener(ref.invalidateSelf));
  return storage.isDemoSession;
});

/// 是否展示应用内的交易入口：顶栏算力胶囊、集市的价格、购买、订单与发布。
/// iOS 上数字内容只能走苹果内购（App Store 审核准则 3.1.1），接入之前一律关闭。
final inAppCommerceEnabledProvider = Provider<bool>(
  (ref) => kIsWeb || defaultTargetPlatform != TargetPlatform.iOS,
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(appStorageProvider);
  final client = ApiClient(
    storage: storage,
    legacyBaseUrl: AppConstants.legacyApiBaseUrl,
    demoRouter: DemoBackend.platform,
  );
  ref.onDispose(client.dispose);
  return client;
});

/// 艺考网阅卷系统客户端：学生接口认 `app-token`，教职接口认 `school-token`。
/// 平台账号与阅卷账号打通前，两者均携带当前登录 token。
final markingApiClientProvider = Provider<ApiClient>((ref) {
  final storage = ref.watch(appStorageProvider);
  final client = ApiClient(
    storage: storage,
    baseUrl: AppConstants.markingApiBaseUrl,
    legacyBaseUrl: AppConstants.legacyApiBaseUrl,
    demoRouter: DemoBackend.marking,
    authHeaders: (s) => <String, dynamic>{
      'app-token': s.token,
      'school-token': s.token,
    },
  );
  ref.onDispose(client.dispose);
  return client;
});

/// 在 [MyApp] 挂载后绑定一次，避免 [apiClientProvider] 与 shell 模块循环依赖。
void bindApiUnauthorizedSessionCleanup(WidgetRef ref) {
  ApiUnauthorizedHandler.instance.bindSessionCleared(() {
    ref.read(chatSocketServiceProvider).disconnect();
    if (ref.exists(shellControllerProvider)) {
      ref.read(shellControllerProvider.notifier).pausePolling();
    }
    if (ref.exists(schoolBindingControllerProvider)) {
      ref.invalidate(schoolBindingControllerProvider);
    }
    if (ref.exists(smartCampusControllerProvider)) {
      ref.invalidate(smartCampusControllerProvider);
    }
    if (ref.exists(aiChatControllerProvider)) {
      ref.invalidate(aiChatControllerProvider);
    }
  });
}
