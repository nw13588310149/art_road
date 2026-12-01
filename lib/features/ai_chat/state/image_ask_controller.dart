import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/widgets/image_ask_layer.dart';
import '../../../core/widgets/image_viewer_page.dart';
import '../../wallet/state/wallet_controller.dart';
import '../data/ai_chat_repository.dart';
import '../data/ai_chat_socket_service.dart';
import '../data/image_ask_image_prepare.dart';
import '../data/image_ask_models.dart';
import 'ai_chat_socket_dispatcher.dart';

typedef ImageAskPreparer = Future<Uint8List?> Function(ImageAskRequest request);

final imageAskControllerProvider = StateNotifierProvider.autoDispose
    .family<ImageAskController, ImageAskState, ImageAskRequest>((ref, request) {
      return ImageAskController(
        request: request,
        repository: ref.watch(aiChatRepositoryProvider),
        dispatcher: ref.watch(aiChatSocketDispatcherProvider),
        onBalanceChanged: (balance) {
          ref.read(walletControllerProvider.notifier).applyBalance(balance);
        },
      );
    });

class ImageAskController extends StateNotifier<ImageAskState> {
  ImageAskController({
    required ImageAskRequest request,
    required AiChatRepository repository,
    required AiChatSocketDispatcher dispatcher,
    required ValueChanged<int> onBalanceChanged,
    ImageAskPreparer? imagePreparer,
    Duration fallbackTimeout = const Duration(seconds: 60),
  }) : _request = request,
       _repository = repository,
       _dispatcher = dispatcher,
       _onBalanceChanged = onBalanceChanged,
       _imagePreparer = imagePreparer,
       _fallbackTimeout = fallbackTimeout,
       super(const ImageAskState()) {
    _preparedImage = _runPrepareImage();
  }

  final ImageAskRequest _request;
  final AiChatRepository _repository;
  final AiChatSocketDispatcher _dispatcher;
  final ValueChanged<int> _onBalanceChanged;
  final ImageAskPreparer? _imagePreparer;
  final Duration _fallbackTimeout;
  Future<Uint8List?>? _preparedImage;
  Uint8List? _cachedJpeg;
  Timer? _fallbackTimer;
  String? _listeningSessionId;
  String? _assistantId;
  int _sequence = 0;
  bool _imageSentSuccessfully = false;

  /// 流式增量最多攒这么久再写进状态，避免每个字重建一次面板；收尾帧立即落地。
  static const streamFlushInterval = Duration(milliseconds: 50);
  final StringBuffer _pendingDelta = StringBuffer();
  Timer? _flushTimer;

  @override
  void dispose() {
    _dropDelta();
    _fallbackTimer?.cancel();
    final sessionId = _listeningSessionId;
    if (sessionId != null) {
      _dispatcher.removeSessionListener(sessionId, _handleSocketEvent);
    }
    super.dispose();
  }

  Future<String?> ask(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || state.sending) {
      return null;
    }
    final firstQuestion = !_imageSentSuccessfully;
    _dropDelta();
    final userId = 'ask-user-${_sequence++}';
    final assistantId = 'ask-answer-${_sequence++}';
    _assistantId = assistantId;
    state = state.copyWith(
      sending: true,
      clearInsufficientBalance: true,
      messages: [
        ...state.messages,
        ImageAskMessage(id: userId, role: ImageAskMessageRole.user, text: text),
        ImageAskMessage(
          id: assistantId,
          role: ImageAskMessageRole.assistant,
          text: '',
          streaming: true,
          retryText: text,
        ),
      ],
    );

    try {
      List<Map<String, dynamic>> attachments = const [];
      // 服务端不落库，每一轮（含追问）都要重新带上。
      final imageContext = _buildImageContext();
      var sessionId = state.sessionId;
      if (firstQuestion) {
        final bytes = await _ensurePreparedImage();
        if (!mounted) {
          return null;
        }
        if (bytes == null) {
          return _failCurrent('这张图暂时读不出来', retryText: text);
        }
        final upload = await _repository.uploadAttachment(
          bytes: bytes,
          filename: 'ask-image.jpg',
        );
        if (!mounted) {
          return null;
        }
        if (!upload.isSuccess) {
          return _failCurrent(upload.displayMsg, retryText: text);
        }
        final url = _attachmentUrl(upload.data);
        if (url.isEmpty) {
          return _failCurrent('图片上传结果异常', retryText: text);
        }
        attachments = [
          <String, dynamic>{
            'name': 'ask-image.jpg',
            'fileName': 'ask-image.jpg',
            'url': url,
            'fileUrl': url,
          },
        ];
        if (sessionId == null) {
          final create = await _repository.createSession(
            title: _sessionTitle(text),
            robot: 'DeepSeek',
          );
          if (!mounted) {
            return null;
          }
          if (!create.isSuccess) {
            return _failCurrent(create.displayMsg, retryText: text);
          }
          sessionId = _sessionId(create.data);
          if (sessionId == null) {
            return _failCurrent('创建会话失败，请稍后重试', retryText: text);
          }
          state = state.copyWith(sessionId: sessionId);
          _listenToSession(sessionId);
        }
      }

      final response = await _repository.sendMessage(
        sessionId: sessionId!,
        content: text,
        isDeep: false,
        isNet: false,
        model: 'DeepSeek',
        systemPrompt: '请围绕这张美术图片回答，并给出可操作的练习建议。',
        attachments: attachments,
        imageContext: imageContext,
      );
      if (!mounted) {
        return null;
      }
      if (response.code == 402) {
        final msg = response.displayMsg;
        return _rejectInsufficient(
          msg.isEmpty ? '算力不足，请先充值' : msg,
          userId: userId,
          assistantId: assistantId,
        );
      }
      if (!response.isSuccess) {
        return _failCurrent(response.displayMsg, retryText: text);
      }
      if (firstQuestion) {
        _imageSentSuccessfully = true;
      }
      final payload = _map(response.data);
      final balance = _int(payload?['balance']);
      final cost = _int(payload?['cost']);
      if (balance != null) {
        _onBalanceChanged(balance);
      }
      // 流式帧可能在 send 响应到达前就已经完成（例如极快返回 10005），只有仍在流式中才挂超时兜底。
      final stillStreaming = state.messages.any(
        (item) => item.id == assistantId && item.streaming,
      );
      _updateAssistant(
        (message) => message.copyWith(
          cost: message.cost ?? cost,
          balance: balance ?? message.balance,
        ),
      );
      if (stillStreaming) {
        _fallbackTimer?.cancel();
        _fallbackTimer = Timer(
          _fallbackTimeout,
          () => unawaited(_loadFallback(sessionId!, retryText: text)),
        );
      }
      return null;
    } catch (error) {
      if (!mounted) {
        return null;
      }
      final message = error is AiChatRepositoryException
          ? error.message
          : '发送失败，请检查网络连接';
      return _failCurrent(message, retryText: text);
    }
  }

  Future<String?> retry(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty || state.sending) {
      return Future.value(null);
    }
    final list = state.messages;
    if (list.length >= 2 &&
        list.last.role == ImageAskMessageRole.assistant &&
        list.last.failed &&
        list[list.length - 2].role == ImageAskMessageRole.user &&
        list[list.length - 2].text == trimmed) {
      state = state.copyWith(messages: list.sublist(0, list.length - 2));
    }
    return ask(trimmed);
  }

  void _listenToSession(String sessionId) {
    final old = _listeningSessionId;
    if (old != null && old != sessionId) {
      _dispatcher.removeSessionListener(old, _handleSocketEvent);
    }
    _listeningSessionId = sessionId;
    _dispatcher.addSessionListener(sessionId, _handleSocketEvent);
  }

  void _handleSocketEvent(AiChatSocketEvent event) {
    if (!mounted) {
      return;
    }
    final type = aiChatSocketNumericType(event.payload);
    if (type != 10004 && type != 10005) {
      return;
    }
    if (type == 10004) {
      final delta = aiChatSocketDeltaText(event.payload);
      if (delta.isNotEmpty) {
        _pendingDelta.write(delta);
        _flushTimer ??= Timer(streamFlushInterval, _flushDelta);
      }
      return;
    }
    _flushDelta();
    _fallbackTimer?.cancel();
    final content = aiChatSocketFullText(event.payload);
    final balance = aiChatSocketInt(event.payload, 'balance');
    final cost = aiChatSocketInt(event.payload, 'cost');
    if (balance != null) {
      _onBalanceChanged(balance);
    }
    _updateAssistant((message) {
      final finalText = content.isEmpty ? message.text : content;
      final failed = cost == 0 && _isServerFailureNotice(finalText);
      return message.copyWith(
        text: finalText,
        streaming: false,
        failed: failed,
        refunded: failed,
        cost: cost,
        balance: balance,
      );
    });
    state = state.copyWith(sending: false);
  }

  /// 把攒下的增量一次接到回答后面。
  void _flushDelta() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_pendingDelta.isEmpty) {
      return;
    }
    final delta = _pendingDelta.toString();
    _pendingDelta.clear();
    if (mounted) {
      _updateAssistant(
        (message) => message.copyWith(text: message.text + delta),
      );
    }
  }

  void _dropDelta() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _pendingDelta.clear();
  }

  Future<void> _loadFallback(
    String sessionId, {
    required String retryText,
  }) async {
    try {
      final response = await _repository.getMessages(sessionId);
      if (!mounted) {
        return;
      }
      if (!response.isSuccess) {
        _failCurrent(response.displayMsg, retryText: retryText);
        return;
      }
      final list = _list(response.data);
      Map<String, dynamic>? lastAssistantAfterLastUser;
      for (final item in list) {
        final map = _map(item);
        if (map == null) {
          continue;
        }
        final role = '${map['role'] ?? ''}'.trim().toLowerCase();
        if (role == 'user') {
          lastAssistantAfterLastUser = null;
        } else if (role == 'assistant' || role == 'ai') {
          lastAssistantAfterLastUser = map;
        }
      }
      final text =
          '${lastAssistantAfterLastUser?['content'] ?? lastAssistantAfterLastUser?['text'] ?? lastAssistantAfterLastUser?['answer'] ?? ''}'
              .trim();
      if (text.isEmpty) {
        _failCurrent('回复超时，请重试', retryText: retryText);
        return;
      }
      final failed = _isServerFailureNotice(text);
      _dropDelta();
      _updateAssistant(
        (message) => message.copyWith(
          text: text,
          streaming: false,
          failed: failed,
          refunded: failed && message.cost == 0,
        ),
      );
      state = state.copyWith(sending: false);
    } catch (_) {
      if (mounted) {
        _failCurrent('回复超时，请重试', retryText: retryText);
      }
    }
  }

  bool _isServerFailureNotice(String text) {
    final trimmed = text.trim();
    return trimmed == '回复没有生成成功，请重新发送' ||
        trimmed == '小美同学暂未开通，敬请期待。' ||
        trimmed.contains('没有生成成功') ||
        trimmed.contains('生成失败');
  }

  String _failCurrent(String message, {required String retryText}) {
    _dropDelta();
    _fallbackTimer?.cancel();
    _updateAssistant(
      (item) => ImageAskMessage(
        id: item.id,
        role: item.role,
        text: message.isEmpty ? '发送失败，请稍后重试' : message,
        failed: true,
        retryText: retryText,
      ),
    );
    state = state.copyWith(sending: false);
    return message;
  }

  /// 业务码 402：服务端这一轮什么都没创建，撤掉这一问和回答占位，只留提示。
  String _rejectInsufficient(
    String message, {
    required String userId,
    required String assistantId,
  }) {
    _dropDelta();
    _fallbackTimer?.cancel();
    _assistantId = null;
    state = state.copyWith(
      messages: [
        for (final item in state.messages)
          if (item.id != userId && item.id != assistantId) item,
      ],
      sending: false,
      insufficientBalance: message,
    );
    return message;
  }

  void _updateAssistant(
    ImageAskMessage Function(ImageAskMessage message) update,
  ) {
    final id = _assistantId;
    if (id == null) {
      return;
    }
    state = state.copyWith(
      messages: [
        for (final message in state.messages)
          if (message.id == id) update(message) else message,
      ],
    );
  }

  Future<Uint8List?> _ensurePreparedImage() async {
    if (_cachedJpeg != null) {
      return _cachedJpeg;
    }
    final pending = _preparedImage ??= _runPrepareImage();
    final bytes = await pending;
    if (bytes == null) {
      // 允许后续点「重试」时再次读取原图。
      _preparedImage = null;
    } else {
      _cachedJpeg = bytes;
    }
    return bytes;
  }

  Future<Uint8List?> _runPrepareImage() {
    final custom = _imagePreparer;
    if (custom != null) {
      return custom(_request);
    }
    return _prepareImage();
  }

  Future<Uint8List?> _prepareImage() async {
    ui.Image? image;
    var ownsImage = false;
    final snapshot = _request.snapshot;
    if (snapshot != null &&
        (snapshot.width >= 1024 || snapshot.height >= 1024)) {
      image = snapshot;
    } else if (_request.src.trim().isNotEmpty) {
      image = await _loadImage(
        imageViewerProvider(
          _request.src,
          headers: _request.headers,
          maxExtent: 1568,
        ),
      );
      ownsImage = image != null;
    }
    image ??= snapshot;
    if (image == null) {
      return null;
    }
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) {
        return null;
      }
      return await compute(
        prepareImageAskJpeg,
        ImageAskRawImage(
          width: image.width,
          height: image.height,
          rgba: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ),
      );
    } catch (_) {
      return null;
    } finally {
      if (ownsImage) {
        image.dispose();
      }
    }
  }

  Future<ui.Image?> _loadImage(ImageProvider provider) async {
    final completer = Completer<ui.Image?>();
    final stream = provider.resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) {
          // ImageInfo 由 ImageCache 持有，只克隆底层 ui.Image，不能 dispose info。
          completer.complete(info.image.clone());
        }
      },
      onError: (Object _, StackTrace? _) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      },
    );
    stream.addListener(listener);
    try {
      return await completer.future.timeout(
        const Duration(seconds: 6),
        onTimeout: () => null,
      );
    } finally {
      stream.removeListener(listener);
    }
  }

  Map<String, dynamic> _buildImageContext() {
    final subject = _normalizeSubject(_request.subject);
    final title = _request.title.trim();
    return <String, dynamic>{
      'source': _request.origin.wire,
      'subject': ?subject,
      if (title.isNotEmpty)
        'title': title.length <= 40 ? title : title.substring(0, 40),
    };
  }

  String? _normalizeSubject(String value) {
    final trimmed = value.trim();
    final parsed =
        ArtSubject.tryParse(trimmed) ??
        ArtSubject.tryParse(trimmed.toLowerCase());
    return parsed?.label;
  }

  String _sessionTitle(String question) {
    final title = _request.title.trim();
    if (title.isNotEmpty) {
      return title;
    }
    return question.length <= 20 ? question : question.substring(0, 20);
  }

  String _attachmentUrl(dynamic data) {
    if (data is String) {
      return data.trim();
    }
    final map = _map(data);
    return '${map?['url'] ?? map?['fileUrl'] ?? map?['path'] ?? ''}'.trim();
  }

  String? _sessionId(dynamic data) {
    if (data is String || data is num) {
      return '$data';
    }
    final map = _map(data);
    final value = '${map?['id'] ?? map?['sessionId'] ?? ''}'.trim();
    return value.isEmpty ? null : value;
  }

  Map<String, dynamic>? _map(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return value.map((key, item) => MapEntry('$key', item));
    }
    return null;
  }

  List<dynamic> _list(dynamic value) {
    if (value is List) {
      return value;
    }
    final map = _map(value);
    return (map?['records'] ?? map?['list'] ?? map?['messages'])
            as List<dynamic>? ??
        const [];
  }

  int? _int(dynamic value) {
    if (value == null || value is bool) {
      return null;
    }
    return value is num ? value.toInt() : int.tryParse('$value');
  }
}
