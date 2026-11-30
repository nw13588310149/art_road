import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../storage/app_storage.dart';
import 'api_unauthorized_handler.dart';
import 'chat_socket_service.dart';

const socketKickedMessage = '账号已在其他设备登录，请重新登录';
const socketTokenErrorMessage = '登录已失效，请重新登录';

/// 长连接的被踢下线 / 令牌失效事件要提示的原因；其他事件返回 null。
/// 服务端带了 `msg` / `message` 时用它，否则用默认说明。
String? socketSessionExpiryMessage(ChatSocketEvent event) {
  final fallback = switch (event.type) {
    ChatSocketEventType.kicked => socketKickedMessage,
    ChatSocketEventType.tokenError => socketTokenErrorMessage,
    _ => null,
  };
  if (fallback == null) return null;
  for (final key in const ['msg', 'message']) {
    final text = event.payload[key]?.toString().trim() ?? '';
    if (text.isNotEmpty && text != 'null') return text;
  }
  return fallback;
}

/// 收到被踢下线 / 令牌失效时交给 [ApiUnauthorizedHandler]：清掉当前会话、
/// 回到登录页并在登录页提示原因，与接口 401 走同一套登出流程。
StreamSubscription<ChatSocketEvent> listenSocketSessionExpiry({
  required Stream<ChatSocketEvent> events,
  required AppStorage storage,
}) {
  final target = ApiUnauthorizedHandler.instance;
  return events.listen((event) {
    final message = socketSessionExpiryMessage(event);
    if (message == null) return;
    unawaited(
      target.handle(
        storage: storage,
        message: message,
        requestToken: storage.token,
        requestGeneration: target.sessionGeneration,
      ),
    );
  });
}

/// 应用启动时读一次，之后跟着长连接服务一直监听。
final socketSessionExpiryProvider = Provider<void>((ref) {
  final subscription = listenSocketSessionExpiry(
    events: ref.watch(chatSocketServiceProvider).events,
    storage: ref.watch(appStorageProvider),
  );
  ref.onDispose(subscription.cancel);
});
