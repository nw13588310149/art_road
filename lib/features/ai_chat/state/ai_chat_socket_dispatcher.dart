import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ai_chat_socket_service.dart';

typedef AiChatSocketHandler = void Function(AiChatSocketEvent event);

/// 应用级问答长连接事件分发器。
///
/// 订阅全局 [ChatSocketService] 的长连接广播，按 `sessionId` 优先路由给独立会话监听
/// （如问图面板），其余帧转发给主页面当前活跃的 [AiChatController]。
class AiChatSocketDispatcher {
  AiChatSocketHandler? _handler;
  final Map<String, AiChatSocketHandler> _sessionListeners = {};

  void setHandler(AiChatSocketHandler? handler) {
    _handler = handler;
  }

  void clearHandler(AiChatSocketHandler handler) {
    if (identical(_handler, handler)) {
      _handler = null;
    }
  }

  void addSessionListener(String sessionId, AiChatSocketHandler handler) {
    _sessionListeners[sessionId] = handler;
  }

  void removeSessionListener(String sessionId, AiChatSocketHandler handler) {
    if (identical(_sessionListeners[sessionId], handler)) {
      _sessionListeners.remove(sessionId);
    }
  }

  void dispatch(AiChatSocketEvent event) {
    if (event.type != AiChatSocketEventType.stream &&
        event.type != AiChatSocketEventType.full) {
      return;
    }
    final sessionId = aiChatSocketSessionId(event.payload);
    final listener = sessionId == null ? null : _sessionListeners[sessionId];
    if (listener != null) {
      listener(event);
      return;
    }
    _handler?.call(event);
  }
}

String? aiChatSocketSessionId(Map<String, dynamic> payload) {
  final data = payload['data'];
  final nested = data is Map ? data : const <String, dynamic>{};
  final value =
      payload['sessionId'] ??
      payload['chatSessionId'] ??
      nested['sessionId'] ??
      nested['chatSessionId'];
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

int? aiChatSocketNumericType(Map<String, dynamic> payload) {
  final value = payload['type'] ?? payload['msgType'] ?? payload['messageType'];
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '');
}

int? aiChatSocketInt(Map<String, dynamic> payload, String key) {
  final data = payload['data'];
  final nested = data is Map ? data : null;
  final value = payload[key] ?? nested?[key];
  if (value == null || value is bool) {
    return null;
  }
  return value is num ? value.toInt() : int.tryParse(value.toString().trim());
}

/// 从 `type=10004` 流式增量帧提取正文增量。
String aiChatSocketDeltaText(Map<String, dynamic> payload) {
  final content = payload['content'];
  if (content is String) {
    return content;
  }
  if (content is Map) {
    final piece =
        content['delta'] ??
        content['text'] ??
        content['message'] ??
        content['content'] ??
        content['chunk'];
    if (piece != null) {
      return '$piece';
    }
  }
  final data = _decodeIfJsonMap(payload['data']);
  if (data is String) {
    return data;
  }
  if (data is Map) {
    final piece =
        data['delta'] ??
        data['chunk'] ??
        data['text'] ??
        data['content'] ??
        data['message'];
    if (piece is String) {
      return piece;
    }
  }
  final fallback = payload['delta'] ?? payload['chunk'] ?? payload['text'];
  return fallback is String ? fallback : '';
}

/// 从 `type=10005` 收尾帧提取完整回复正文。
String aiChatSocketFullText(Map<String, dynamic> payload) {
  final content = payload['content'];
  if (content is String) {
    if (payload['replyId'] != null) {
      return content;
    }
    final trimmed = content.trim();
    if (trimmed.startsWith('{')) {
      final decoded = _decodeIfJsonMap(trimmed);
      if (decoded is Map) {
        final inner =
            decoded['content'] ??
            decoded['answer'] ??
            decoded['text'] ??
            decoded['message'];
        if (inner is String && inner.trim().isNotEmpty) {
          return inner.trim();
        }
      }
    }
    return content;
  }
  if (content is Map) {
    final inner =
        content['content'] ??
        content['answer'] ??
        content['text'] ??
        content['message'];
    if (inner != null) {
      return '$inner';
    }
  }
  final data = _decodeIfJsonMap(payload['data']);
  if (data is String) {
    return data;
  }
  if (data is Map) {
    final inner =
        data['content'] ??
        data['answer'] ??
        data['message'] ??
        data['full'] ??
        data['text'];
    if (inner != null) {
      return '$inner';
    }
  }
  final fallback = payload['answer'] ?? payload['full'] ?? payload['text'];
  return fallback is String ? fallback : '';
}

dynamic _decodeIfJsonMap(dynamic raw) {
  if (raw is! String) {
    return raw;
  }
  final trimmed = raw.trim();
  if (!trimmed.startsWith('{')) {
    return raw;
  }
  try {
    return jsonDecode(trimmed);
  } catch (_) {
    return raw;
  }
}

final aiChatSocketDispatcherProvider = Provider<AiChatSocketDispatcher>((ref) {
  final socket = ref.watch(aiChatSocketServiceProvider);
  final dispatcher = AiChatSocketDispatcher();
  final subscription = socket.events.listen(dispatcher.dispatch);
  ref.onDispose(subscription.cancel);
  return dispatcher;
});
