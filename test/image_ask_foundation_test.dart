import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/ai_chat_socket_service.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/image_ask_image_prepare.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/ai_chat_socket_dispatcher.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/voice_record_session.dart';

Future<dynamic> _callPlatform(
  String path, {
  Map<String, dynamic> body = const {},
  DemoAccount account = DemoAccounts.student,
}) async {
  final match = DemoBackend.platform.match('POST', path);
  expect(match, isNotNull, reason: '缺少演示路由 POST $path');
  return match!.handler(
    DemoRequest(
      method: 'POST',
      path: path,
      query: const {},
      body: body,
      headers: {'app-token': account.token},
      pathParams: match.params,
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await DemoStore.init();
    registerDemoFixtures();
  });

  setUp(() async {
    await DemoStore.reset();
  });

  test('问图图片超过 1568 时等比缩放并编码为 JPEG，未超过时保持原尺寸', () {
    final largeRgba = Uint8List(2000 * 1000 * 4);
    for (var index = 0; index < largeRgba.length; index += 4) {
      largeRgba[index] = 120;
      largeRgba[index + 1] = 90;
      largeRgba[index + 2] = 60;
      largeRgba[index + 3] = 255;
    }

    final resizedBytes = prepareImageAskJpeg(
      ImageAskRawImage(width: 2000, height: 1000, rgba: largeRgba),
    );
    expect(resizedBytes.take(2), [0xFF, 0xD8]);
    final resized = img.decodeJpg(resizedBytes);
    expect(resized, isNotNull);
    expect(resized!.width, 1568);
    expect(resized.height, 784);

    final smallRgba = Uint8List(640 * 480 * 4)..fillRange(0, 640 * 480 * 4, 200);
    final keptBytes = prepareImageAskJpeg(
      ImageAskRawImage(width: 640, height: 480, rgba: smallRgba),
    );
    final kept = img.decodeJpg(keptBytes);
    expect(kept, isNotNull);
    expect(kept!.width, 640);
    expect(kept.height, 480);
  });

  test('会话监听命中后不再交给主处理器，移除监听后恢复', () {
    final dispatcher = AiChatSocketDispatcher();
    var mainCount = 0;
    var sessionCount = 0;
    dispatcher.setHandler((_) => mainCount++);
    void listener(AiChatSocketEvent _) => sessionCount++;
    dispatcher.addSessionListener('ask-1', listener);

    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.stream,
        payload: {'type': 10004, 'sessionId': 'ask-1', 'content': '一'},
      ),
    );
    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.full,
        payload: {
          'type': 10005,
          'data': {'sessionId': 'ask-1', 'content': '完整'},
        },
      ),
    );
    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.full,
        payload: {'type': 10005, 'sessionId': 'main-1', 'content': '二'},
      ),
    );

    expect(sessionCount, 2);
    expect(mainCount, 1);

    dispatcher.removeSessionListener('ask-1', listener);
    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.stream,
        payload: {'type': 10004, 'sessionId': 'ask-1', 'content': '三'},
      ),
    );
    expect(sessionCount, 2);
    expect(mainCount, 2);
  });

  test('VoiceRecordSession 默认上限保持 120 秒，支持自定义 60 秒上限', () {
    final defaultSession = VoiceRecordSession();
    final askVoiceSession = VoiceRecordSession(maxSeconds: 60);
    addTearDown(defaultSession.dispose);
    addTearDown(askVoiceSession.dispose);

    expect(VoiceRecordSession.maxSeconds, 120);
    expect(defaultSession.limitSeconds, 120);
    expect(defaultSession.remainingSeconds, 120);
    expect(askVoiceSession.limitSeconds, 60);
    expect(askVoiceSession.remainingSeconds, 60);
  });

  test('演示夹具：带图首问计 5 算力、同一会话追问计 2 算力，按科目与问题返回合规讲评', () async {
    final walletBefore =
        await _callPlatform('/app/wallet/overview') as Map<String, dynamic>;
    final startBalance = walletBefore['balance'] as int;

    final created =
        await _callPlatform(
              '/app/user/chat-gpt/sessionCreate',
              body: {'title': '大卫石膏像', 'robot': 'DeepSeek'},
            )
            as Map<String, dynamic>;
    final sessionId = '${created['id']}';

    final firstSend =
        await _callPlatform(
              '/app/user/chat-gpt/send',
              body: {
                'sessionId': sessionId,
                'content': '这张画有哪些地方可以加强？请按优先顺序说。',
                'isDeep': false,
                'isNet': false,
                'model': 'DeepSeek',
                'attachments': [
                  {
                    'name': 'ask-image.jpg',
                    'fileName': 'ask-image.jpg',
                    'url': 'http://127.0.0.1/f/ask-image.jpg',
                  },
                ],
                'imageContext': {
                  'source': 'viewer',
                  'subject': '素描',
                  'title': '大卫石膏像',
                },
              },
            )
            as Map<String, dynamic>;

    expect(firstSend['cost'], 5);
    expect(firstSend['balance'], startBalance - 5);

    // 同一会话追问不带附件和 imageContext，仍按看图追问计 2 算力并延续科目讲评。
    final followUp =
        await _callPlatform(
              '/app/user/chat-gpt/send',
              body: {
                'sessionId': sessionId,
                'content': '如果要临摹这张画应该分哪几步？',
                'isDeep': false,
                'isNet': false,
                'model': 'DeepSeek',
              },
            )
            as Map<String, dynamic>;

    expect(followUp['cost'], 2);
    expect(followUp['balance'], startBalance - 7);

    final messages =
        await _callPlatform(
              '/app/user/chat-gpt/msgList',
              body: {'sessionId': sessionId, 'size': 20},
            )
            as List<dynamic>;
    final assistantReplies = messages
        .whereType<Map>()
        .where((item) => item['role'] == 'assistant')
        .map((item) => '${item['content']}')
        .toList();
    expect(assistantReplies.length, 2);
    expect(assistantReplies[0], contains('从素描角度看'));
    expect(assistantReplies[0], contains('加强整体关系'));
    expect(assistantReplies[1], contains('从素描角度看'));
    expect(assistantReplies[1], contains('临摹时先用小稿'));

    // 覆盖其余科目与关键词分支，校验不出现估分、档位、录取承诺、模型或厂商名。
    final forbidden = RegExp(
      r'DeepSeek|Doubao|OpenAI|GPT|豆包|千问|文心|Claude|Gemini|'
      r'\d+\s*分|[A-E]\s*档|保过|包过|稳过|必过|提分|涨分|录取',
      caseSensitive: false,
    );
    final askSessionIds = <String>[];
    for (final subject in ['素描', '色彩', '速写', '']) {
      for (final prompt in ['技法解读', '加强点', '构图与空间', '明暗或色彩', '怎么临摹', '整体看看']) {
        final sid = await _createTeacherSession();
        askSessionIds.add(sid);
        await _callPlatform(
          '/app/user/chat-gpt/send',
          account: DemoAccounts.teacher,
          body: {
            'sessionId': sid,
            'content': prompt,
            'isDeep': false,
            'isNet': false,
            'attachments': [
              {'name': 'ask.jpg', 'url': 'http://127.0.0.1/f/ask.jpg'},
            ],
            'imageContext': {
              'source': 'page',
              if (subject.isNotEmpty) 'subject': subject,
            },
          },
        );
      }
    }
    for (final sid in askSessionIds) {
      final list =
          await _callPlatform(
                '/app/user/chat-gpt/msgList',
                account: DemoAccounts.teacher,
                body: {'sessionId': sid, 'size': 20},
              )
              as List<dynamic>;
      final replies = list.whereType<Map>().where(
        (m) => m['role'] == 'assistant',
      );
      expect(replies, isNotEmpty);
      for (final msg in replies) {
        expect('${msg['content']}', isNot(matches(forbidden)));
      }
    }
  });

  test('演示夹具：transcribe 返回转写文本，空路径报 400', () async {
    final result =
        await _callPlatform(
              '/app/user/chat-gpt/transcribe',
              body: {'path': '/f/voice-1.m4a'},
            )
            as Map<String, dynamic>;
    expect(result['text'], '这张画的明暗关系怎么加强？');

    await expectLater(
      () => _callPlatform('/app/user/chat-gpt/transcribe', body: {'path': ''}),
      throwsA(
        isA<DemoApiException>()
            .having((e) => e.code, 'code', 400)
            .having((e) => e.message, 'message', '请先录一段语音'),
      ),
    );
  });
}

Future<String> _createTeacherSession() async {
  // 老师账号每次循环前重置钱包避免余额不足，只验证生成回答内容。
  DemoStore.map('wallet:v1:${DemoAccounts.teacher.userId}', () => {})['balance'] =
      200;
  final created =
      await _callPlatform(
            '/app/user/chat-gpt/sessionCreate',
            account: DemoAccounts.teacher,
            body: {'title': '讲评校验'},
          )
          as Map<String, dynamic>;
  return '${created['id']}';
}
