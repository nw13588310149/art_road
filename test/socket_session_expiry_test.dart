import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/network/api_unauthorized_handler.dart';
import 'package:the_road_of_art_flutter/core/network/chat_socket_service.dart';
import 'package:the_road_of_art_flutter/core/network/socket_session_expiry.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';

ChatSocketEvent _event(
  ChatSocketEventType type, [
  Map<String, dynamic> payload = const {},
]) => ChatSocketEvent(type: type, payload: payload);

void main() {
  test('被踢下线和令牌失效给出原因，服务端的 msg 优先，其他事件不处理', () {
    expect(
      socketSessionExpiryMessage(_event(ChatSocketEventType.kicked)),
      socketKickedMessage,
    );
    expect(
      socketSessionExpiryMessage(_event(ChatSocketEventType.tokenError)),
      socketTokenErrorMessage,
    );
    expect(
      socketSessionExpiryMessage(
        _event(ChatSocketEventType.kicked, {'msg': '账号在另一台 iPad 登录'}),
      ),
      '账号在另一台 iPad 登录',
    );
    expect(
      socketSessionExpiryMessage(_event(ChatSocketEventType.loginTimeout)),
      isNull,
    );
    expect(
      socketSessionExpiryMessage(_event(ChatSocketEventType.connected)),
      isNull,
    );
  });

  test('收到被踢下线后走统一登出：清掉会话并通知清理', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await AppStorage.create();
    await storage.saveToken('real-token');
    ApiUnauthorizedHandler.instance.reset();
    var cleared = 0;
    ApiUnauthorizedHandler.instance.bindSessionCleared(() => cleared++);
    addTearDown(() {
      ApiUnauthorizedHandler.instance.bindSessionCleared(null);
      ApiUnauthorizedHandler.instance.reset();
    });

    final events = StreamController<ChatSocketEvent>.broadcast();
    final subscription = listenSocketSessionExpiry(
      events: events.stream,
      storage: storage,
    );
    events.add(_event(ChatSocketEventType.chatNewMessage));
    await Future<void>.delayed(Duration.zero);
    expect(storage.token, 'real-token');

    events.add(_event(ChatSocketEventType.kicked));
    for (var i = 0; i < 20 && storage.token.isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(storage.token, isEmpty);
    expect(cleared, 1);

    await subscription.cancel();
    await events.close();
  });
}
