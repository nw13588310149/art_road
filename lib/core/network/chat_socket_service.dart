import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../constants/app_constants.dart';
import '../demo/demo_accounts.dart';
import '../demo/demo_socket_bridge.dart';
import '../providers/app_providers.dart';
import '../storage/app_storage.dart';
import 'big_int_safe_transformer.dart';
import 'chat_sync_payload.dart';
import 'chat_websocket_connect.dart';
import 'snowflake_id.dart';

/// 全局长连接服务。承担三类下行事件：
///
/// 1. AI 助手（流式增量片段 / 整包响应 / 思考过程）；
/// 2. 系统事件（被踢、token 失效、登录超时）；
/// 3. 群聊推送（新消息 / 撤回 / 公告更新）。
///
/// 行为对齐 1.0 `utils/wsClient.js`：
/// * 仅在本地存在 `token` 时连接；连接成功后发送 `{type:1000, token}`；
/// * 每 60s 上行心跳 `{type:100}`；
/// * 非主动断开时按 5 / 10 / 20 / 40 / 60 秒退避（带抖动）自动重连，握手成功后
///   退避归零，应用回到前台时立即重连一次；
/// * 全部事件以广播 `Stream<ChatSocketEvent>` 暴露，业务侧按 `type` 过滤。
///
/// 与 1.0 的差异：
/// * 1.0 群聊走 HTTP `syncMsg` 轮询；2.0 增加 [ChatSocketEventType.chatNewMessage]
///   等事件，由后端在 WS 上推。客户端遇到 `chatNewMessage` 后既可以
///   直接合并 payload（若服务端带上完整消息体），也可以触发一次
///   `syncMsg` 作为兜底。
///
/// 注意：本服务在应用整个生命周期内活着，Provider 默认不会被销毁；
/// 想强制断开请显式调 [disconnect]。
final chatSocketServiceProvider = Provider<ChatSocketService>((ref) {
  final storage = ref.watch(appStorageProvider);
  final service = ChatSocketService(storage: storage);
  ref.onDispose(service.dispose);
  return service;
});

/// 事件类型。`stream`/`full`/`message` 三个值与 1.0 兼容，旧的
/// `AiChatSocketEventType` 通过 typedef 指向同一个枚举。
enum ChatSocketEventType {
  /// 任意原始下行帧 —— 不做语义判定，订阅方可自行解析。
  message,

  /// AI 助手流式增量字符片段（type=0 / 10004 / 10013 或匹配的 type=1 / 10014 增量）。
  stream,

  /// AI 助手整包响应（type=1 / 10005 / 10014 或带 `role=assistant` 的 envelope）。
  full,

  /// 群聊新消息。payload 可能直接带完整消息体；若只是个信号位，
  /// 业务侧应触发一次 `syncMsg` 兜底拉取。
  chatNewMessage,

  /// 群聊消息撤回。
  chatMessageDeleted,

  /// 群公告更新。
  chatAnnouncementUpdated,

  /// WebSocket 连接就绪（含重连成功）。业务侧应触发一次 `syncMsg` 补齐。
  connected,

  /// 被踢下线（type=10003）。
  kicked,

  /// token 失效（type=10000）。
  tokenError,

  /// 登录超时（type=10002）。
  loginTimeout,
}

/// 旧名称别名 —— `features/ai_chat` 模块沿用此名，避免大面积改 import。
typedef AiChatSocketEventType = ChatSocketEventType;

class ChatSocketEvent {
  const ChatSocketEvent({required this.type, required this.payload});

  final ChatSocketEventType type;
  final Map<String, dynamic> payload;
}

/// 旧名称别名。
typedef AiChatSocketEvent = ChatSocketEvent;

class ChatSocketService {
  ChatSocketService({
    required AppStorage storage,
    String? baseUrl,
    WebSocketChannel Function(Uri) openChannel = connectChatWebSocket,
    math.Random? random,
  }) : _storage = storage,
       _baseUrl = AppConstants.secureApiBase(
         baseUrl ?? AppConstants.apiBaseUrl,
       ),
       _openChannel = openChannel,
       _random = random ?? math.Random();

  final AppStorage _storage;
  final String _baseUrl;
  final WebSocketChannel Function(Uri) _openChannel;
  final math.Random _random;

  /// 连续重连的退避（秒）；握手成功或主动断开后从头开始。
  static const reconnectBackoffSeconds = <int>[5, 10, 20, 40, 60];

  /// 每次等待在退避值的 80%–100% 之间随机，避免大量设备同一秒重连。
  static const reconnectJitter = 0.2;

  int _reconnectAttempt = 0;
  final StreamController<ChatSocketEvent> _events =
      StreamController<ChatSocketEvent>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _intentionallyClosed = false;
  bool _connecting = false;
  bool _demoOnline = false;
  String? _connectedToken;
  bool _authenticated = false;

  /// 全部下行事件流。订阅方按 [ChatSocketEvent.type] 过滤即可。
  Stream<ChatSocketEvent> get events => _events.stream;

  /// 服务端已确认握手，可依赖推送；握手中仍需要 HTTP 兜底。
  bool get isConnected => _authenticated || _demoOnline;

  /// 演示模式：把模拟下行帧注入与线上相同的解析链路。
  void injectDemoFrame(Map<String, dynamic> frame) {
    if (!_demoOnline || _connectedToken != _storage.token) {
      return;
    }
    _handleRawMessage(jsonEncode(frame));
  }

  /// 需要时建立连接。切换账号后用 [reconnect] 重新握手。
  void connect() {
    if (_disposed) {
      return;
    }
    final token = _storage.token;
    if (_connectedToken != null && _connectedToken != token) disconnect();
    if (token.isEmpty ||
        isGuestSessionToken(token) ||
        DemoAccounts.isObsoleteDemoToken(token)) {
      return;
    }
    if (_connecting) {
      return;
    }
    if (_channel != null || _demoOnline) {
      return;
    }
    if (DemoAccounts.isDemoToken(token)) {
      _intentionallyClosed = false;
      _connectedToken = token;
      _demoOnline = true;
      DemoSocketBridge.instance.attach(this);
      _emit(ChatSocketEventType.connected, const {});
      return;
    }

    if (_baseUrl.isEmpty) return;
    _connectedToken = token;
    _intentionallyClosed = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _closeChannel();

    _connecting = true;
    try {
      // _wsUri() 含 Uri.parse —— apiBaseUrl 异常 / 网络栈异常都不能让启动
      // 期同步抛出，全部捕获后走重连兜底。
      final uri = _wsUri();
      final channel = _openChannel(uri);
      _channel = channel;
      void closed() {
        if (!identical(_channel, channel)) return;
        if (channel.closeCode == 4009 ||
            channel.closeCode == 4010 ||
            channel.closeCode == 4401) {
          disconnect();
        } else {
          _handleClosed();
        }
      }

      _subscription = channel.stream.listen(
        (raw) {
          if (identical(_channel, channel) && _storage.token == token) {
            _handleRawMessage(raw);
          }
        },
        onError: (_) => closed(),
        onDone: closed,
        cancelOnError: true,
      );
      try {
        channel.sink.add(
          jsonEncode(<String, dynamic>{'type': 1000, 'token': token}),
        );
      } catch (_) {
        // sink 在 channel 还没就绪时偶发抛同步异常；交给底层 stream 的
        // onError 关闭，不影响后续重连。
      }
      _startHeartbeat();
    } catch (_) {
      _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  /// 主动断开并不再自动重连。退出登录、切换账号时调用。
  void disconnect() {
    _intentionallyClosed = true;
    if (_demoOnline) DemoSocketBridge.instance.detach(this);
    _demoOnline = false;
    _connectedToken = null;
    _reconnectAttempt = 0;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _closeChannel();
  }

  /// 等价于 disconnect + connect，保证用最新 token 走一次握手。
  void reconnect() {
    disconnect();
    _intentionallyClosed = false;
    connect();
  }

  /// 应用回到前台：后台期间断开、正在等退避的连接立即重连一次（不重置退避，
  /// 这次失败仍按下一档等待）。已在线或已主动断开时不动。
  void resumeFromBackground() {
    if (_disposed || _intentionallyClosed || _demoOnline || _connecting) {
      return;
    }
    if (_channel != null && _reconnectTimer == null) return;
    if (_storage.token.isEmpty) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    connect();
  }

  void dispose() {
    _disposed = true;
    disconnect();
    unawaited(_events.close());
  }

  Uri _wsUri() {
    final base = Uri.parse(_baseUrl);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${base.path.replaceFirst(RegExp(r'/$'), '')}/websocket',
    );
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      try {
        _channel?.sink.add(jsonEncode(<String, dynamic>{'type': 100}));
      } catch (_) {
        _handleClosed();
      }
    });
  }

  void _handleRawMessage(dynamic raw) {
    final text = raw?.toString() ?? '';
    if (text.isEmpty) {
      return;
    }
    try {
      final decoded = decodeBigIntSafeJson(text);
      final map = _toMap(decoded);
      if (map == null) {
        return;
      }

      // 始终先以 message 维度广播一次，方便排查 / 调试 / 自定义解析。
      _emit(ChatSocketEventType.message, map);

      final envelope = ChatSyncPayload.normalizePush(map);
      final normalizedType = _normalizeWsType(envelope);
      final rootType = _normalizeWsType(map);

      // 系统事件。
      if (rootType == 1001 && !_authenticated) {
        _authenticated = true;
        _reconnectAttempt = 0;
        _emit(ChatSocketEventType.connected, map);
        return;
      }
      if (rootType == 10003 || normalizedType == 10003) {
        _emit(ChatSocketEventType.kicked, map);
        disconnect();
        return;
      }
      if (rootType == 10000 || normalizedType == 10000) {
        _emit(ChatSocketEventType.tokenError, map);
        disconnect();
        return;
      }
      if (rootType == 10002 || normalizedType == 10002) {
        _emit(ChatSocketEventType.loginTimeout, map);
        return;
      }

      // 群聊推送 —— 必须在 AI 分支之前判定。
      //
      // 群聊消息 type 与 AI 复用 0/1 等编号（文本=1）；若先走 AI 分支，
      // chatNewMessage 永远触发不了，页面只能切会话后靠 msgList 刷新。
      //
      // 约定（推荐让后端就近选用 2001 / 2002 / 2003）：
      //   2001：新消息
      //   2002：消息撤回
      //   2003：公告变更
      final chatType = normalizedType ?? rootType;
      if (_looksLikeChatPayload(envelope, chatType) ||
          _looksLikeChatPayload(map, rootType)) {
        final payload = ChatSyncPayload.hasChatIdentity(envelope)
            ? envelope
            : ChatSyncPayload.normalizePush(map);
        if (_isChatPushType(chatType, 2002) ||
            _looksLikeChatMessageDeleted(payload, chatType)) {
          _emit(ChatSocketEventType.chatMessageDeleted, payload);
          return;
        }
        if (_isChatPushType(chatType, 2003) ||
            _looksLikeChatAnnouncementChanged(payload, chatType)) {
          _emit(ChatSocketEventType.chatAnnouncementUpdated, payload);
          return;
        }
        _emit(ChatSocketEventType.chatNewMessage, payload);
        return;
      }

      // AI 助手 —— 流式增量（type=1/10014 在协议里几乎全是 delta，整包只认 10005）。
      if (rootType == 0 ||
          rootType == 1 ||
          rootType == 10004 ||
          rootType == 10013 ||
          rootType == 10014 ||
          _isLikelyChatGptStreamChunk(map, rootType)) {
        _emit(ChatSocketEventType.stream, map);
        return;
      }

      // AI 助手 —— 整包响应（仅 10005 或无 type 的 assistant envelope）。
      if (rootType == 10005 || _isAssistantFullPayload(map, rootType)) {
        _emit(ChatSocketEventType.full, map);
        return;
      }
    } catch (_) {
      return;
    }
  }

  void _emit(ChatSocketEventType type, Map<String, dynamic> payload) {
    if (!_events.isClosed) {
      _events.add(ChatSocketEvent(type: type, payload: payload));
    }
  }

  int? _normalizeWsType(Map<String, dynamic> json) {
    final value = json['type'] ?? json['msgType'] ?? json['messageType'];
    if (value == null) {
      return null;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value.toString());
  }

  bool _isLikelyChatGptStreamChunk(Map<String, dynamic> json, int? type) {
    if (type != null) {
      return false;
    }
    return _looksLikeAssistantStreamPayload(json);
  }

  /// 无明确 type 但语义上像 AI 流式增量（delta / chunk / 短文本 content）。
  bool _looksLikeAssistantStreamPayload(Map<String, dynamic> json) {
    if (json['role'] == 'assistant' || json['role'] == 'ai') {
      return false;
    }
    if (_hasOpenAiStyleDelta(json) || _hasOpenAiStyleDelta(json['content'])) {
      return true;
    }
    if (json['delta'] != null || json['chunk'] != null) {
      return true;
    }
    final content = json['content'];
    if (content is String && content.isNotEmpty) {
      return true;
    }
    return false;
  }

  bool _hasOpenAiStyleDelta(dynamic value) {
    final map = _toMap(value);
    if (map == null) {
      return false;
    }
    if (map['delta'] != null || map['chunk'] != null) {
      return true;
    }
    final choices = map['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = _toMap(choices.first);
      return first?['delta'] != null || first?['message'] != null;
    }
    return false;
  }

  bool _isAssistantFullPayload(Map<String, dynamic> json, int? type) {
    if (type != null) {
      return false;
    }
    return (json['role'] == 'assistant' || json['role'] == 'ai') &&
        json['content'] != null &&
        (json['sessionId'] != null || json['chatSessionId'] != null);
  }

  bool _isChatPushType(int? actualType, int expectedType) =>
      actualType != null && actualType == expectedType;

  /// 群聊帧语义判定：带 classId 且具备消息字段。
  bool _looksLikeChatPayload(Map<String, dynamic> json, int? type) {
    final classId =
        readSnowflakeId(json['classId']) ?? readSnowflakeId(json['cId']);
    if (classId == null) return false;

    if (_isChatPushType(type, 2001) ||
        _isChatPushType(type, 2002) ||
        _isChatPushType(type, 2003)) {
      return true;
    }

    final hasChatIdentity =
        readSnowflakeId(json['fromUserId']) != null ||
        readSnowflakeId(json['msgId']) != null ||
        readSnowflakeId(json['id']) != null ||
        readSnowflakeId(json['messageId']) != null;
    final hasChatMsgType =
        type != null && ((type >= 0 && type <= 3) || type == 100);
    if (hasChatIdentity || hasChatMsgType) {
      if ((json['sessionId'] != null || json['chatSessionId'] != null) &&
          !hasChatIdentity &&
          (json['role'] == 'assistant' || json['role'] == 'ai')) {
        return false;
      }
      return true;
    }

    return _looksLikeChatNewMessage(json, type);
  }

  /// 兜底：若服务端只下发 classId + 内容字段而无明确 type，按新消息处理。
  bool _looksLikeChatNewMessage(Map<String, dynamic> json, int? type) {
    final hasClass = json['classId'] != null || json['cId'] != null;
    if (!hasClass) return false;
    final hasContent =
        json['content'] != null ||
        json['msgId'] != null ||
        json['id'] != null ||
        json['contentType'] != null;
    return hasContent;
  }

  bool _looksLikeChatMessageDeleted(Map<String, dynamic> json, int? type) {
    if (type != null && type < 2000) {
      return false;
    }
    final eventField = (json['event'] ?? json['action'] ?? '')
        .toString()
        .toLowerCase();
    return eventField.contains('delete') || eventField.contains('recall');
  }

  bool _looksLikeChatAnnouncementChanged(Map<String, dynamic> json, int? type) {
    if (type != null && type < 2000) {
      return false;
    }
    final eventField = (json['event'] ?? json['action'] ?? '')
        .toString()
        .toLowerCase();
    return eventField.contains('announcement') ||
        json['announcement'] != null && json['classId'] != null;
  }

  void _handleClosed() {
    if (_disposed || _intentionallyClosed) {
      return;
    }
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _closeChannel();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _intentionallyClosed || _reconnectTimer != null) {
      return;
    }
    _reconnectTimer = Timer(nextReconnectDelay(), () {
      _reconnectTimer = null;
      // 重连前再次校验 token，避免登出后还在静默重连。
      if (_storage.token.isEmpty) {
        return;
      }
      connect();
    });
  }

  /// 取下一次重连的等待时间并推进退避档位。
  @visibleForTesting
  Duration nextReconnectDelay() {
    final index = math.min(
      _reconnectAttempt,
      reconnectBackoffSeconds.length - 1,
    );
    _reconnectAttempt++;
    final base = reconnectBackoffSeconds[index] * 1000;
    final factor = 1 - reconnectJitter * _random.nextDouble();
    return Duration(milliseconds: (base * factor).round());
  }

  void _closeChannel() {
    _authenticated = false;
    unawaited(_subscription?.cancel());
    _subscription = null;
    try {
      _channel?.sink.close();
    } catch (_) {
      // Ignore socket close errors.
    }
    _channel = null;
  }

  Map<String, dynamic>? _toMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return value.map((key, data) => MapEntry('$key', data));
    }
    return null;
  }
}
