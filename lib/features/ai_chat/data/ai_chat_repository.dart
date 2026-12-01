import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_response.dart';
import '../../../core/providers/app_providers.dart';

final aiChatRepositoryProvider = Provider<AiChatRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return AiChatRepository(client: client);
});

class AiChatRepository {
  AiChatRepository({required this.client});

  final ApiClient client;

  Future<ApiResponse> getSessionList({int current = 1, int size = 50}) {
    return client.post(
      '/app/user/chat-gpt/sessionList',
      data: <String, dynamic>{'current': current, 'size': size},
    );
  }

  Future<ApiResponse> createSession({
    required String title,
    String robot = 'deepseek',
  }) {
    return client.post(
      '/app/user/chat-gpt/sessionCreate',
      data: <String, dynamic>{'robot': robot, 'title': title},
    );
  }

  Future<ApiResponse> deleteSession(String sessionId) {
    return client.post(
      '/app/user/chat-gpt/sessionDelete',
      data: <String, dynamic>{'id': sessionId},
    );
  }

  Future<ApiResponse> getMessages(String sessionId, {int size = 100}) {
    return client.post(
      '/app/user/chat-gpt/msgList',
      data: <String, dynamic>{
        'sessionId': sessionId,
        'offsetId': 0,
        'size': size,
        'isDesc': false,
      },
    );
  }

  Future<ApiResponse> sendMessage({
    required String sessionId,
    required String content,
    required bool isDeep,
    required bool isNet,
    String? model,
    required String systemPrompt,
    List<Map<String, dynamic>> attachments = const [],
    Map<String, dynamic>? imageContext,
  }) {
    final firstAttachment = attachments.isEmpty ? null : attachments.first;
    return client.post(
      '/app/user/chat-gpt/send',
      data: <String, dynamic>{
        'sessionId': sessionId,
        'content': content,
        'isDeep': isDeep,
        'isNet': isNet,
        'model': ?model,
        'systemPrompt': systemPrompt,
        'system': systemPrompt,
        if (attachments.isNotEmpty) ...<String, dynamic>{
          'attachments': attachments,
          'fileList': attachments,
          'fileUrl': firstAttachment?['url'] ?? firstAttachment?['fileUrl'],
          'fileName': firstAttachment?['name'] ?? firstAttachment?['fileName'],
        },
        'imageContext': ?imageContext,
      },
      timeout: const Duration(seconds: 120),
    );
  }

  Future<ApiResponse> uploadAttachment({
    required Uint8List bytes,
    required String filename,
  }) {
    return client.postFormData(
      '/app/common/v2/fileUpload',
      data: FormData.fromMap(<String, dynamic>{
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      }),
      timeout: const Duration(seconds: 120),
    );
  }

  /// 把已经上传的录音转成文字。
  Future<String> transcribe(String path) async {
    final response = await client.post(
      '/app/user/chat-gpt/transcribe',
      data: <String, dynamic>{'path': path},
    );
    if (!response.isSuccess) {
      throw AiChatRepositoryException(response.displayMsg, code: response.code);
    }
    final data = response.data;
    final text = data is Map ? '${data['text'] ?? ''}'.trim() : '';
    if (text.isEmpty) {
      throw const AiChatRepositoryException('没有识别到文字，请再说一次');
    }
    return text;
  }
}

class AiChatRepositoryException implements Exception {
  const AiChatRepositoryException(this.message, {this.code});

  final String message;

  /// 接口业务码；不是接口返回的错误时为 null。
  final int? code;

  /// 服务端没开语音输入（`AI_MODE=off`）；识别服务临时出错的 503 文案不同，不算。
  bool get voiceInputClosed => code == 503 && message == '语音输入暂未开通';

  @override
  String toString() => message;
}
