import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/ai_chat_repository.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/ai_chat_socket_service.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/ai_chat_controller.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/ai_chat_socket_dispatcher.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/ui/ai_chat_page.dart';

class _Repository implements AiChatRepository {
  @override
  Future<ApiResponse> noSuchMethod(Invocation i) async {
    if (i.memberName == #getSessionList) {
      return const ApiResponse(
        code: 0,
        msg: 'ok',
        data: [
          {'id': '9', 'title': 'test'},
        ],
      );
    }
    if (i.memberName == #createSession) {
      return const ApiResponse(code: 0, msg: 'ok', data: {'id': '9'});
    }
    return const ApiResponse(code: 0, msg: 'ok', data: []);
  }
}

/// 一段 200 字的回答，服务端每 10ms 推一个字（type 10004），最后一帧 10005。
const _answer =
    '先看整体明暗：暗部统一压下去，亮部留出层次。'
    '中间调不要画花，用大的面把形体转折交代清楚。'
    '边缘有虚有实，离光源近的实，远的虚。'
    '最后回到整体，眯眼看黑白灰三大关系是否成立。';

void main() {
  testWidgets('流式增量按 50ms 合并写入状态，收尾帧立即落地', (tester) async {
    final dispatcher = AiChatSocketDispatcher();
    final controller = AiChatController(
      repository: _Repository(),
      dispatcher: dispatcher,
    );
    addTearDown(controller.dispose);
    await tester.pump();
    await controller.sendMessage('怎么画暗部');
    await tester.pump();

    var updates = 0;
    final remove = controller.addListener(
      (_) => updates++,
      fireImmediately: false,
    );
    addTearDown(remove);
    final chars = _answer.runes.map(String.fromCharCode).toList();
    for (final char in chars) {
      dispatcher.dispatch(
        AiChatSocketEvent(
          type: AiChatSocketEventType.stream,
          payload: {
            'type': 10004,
            'sessionId': '9',
            'replyId': '91',
            'content': char,
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 10));
    }
    final streamed = updates;
    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.full,
        payload: {
          'type': 10005,
          'sessionId': '9',
          'replyId': '91',
          'content': _answer,
        },
      ),
    );
    final last = controller.state.messages.last;
    // ignore: avoid_print
    print('[perf] ${chars.length} 个流式增量帧：状态更新 $streamed 次');
    expect(last.text, _answer);
    expect(last.streaming, isFalse);
    expect(controller.state.waitingAssistant, isFalse);
    expect(streamed, lessThan(chars.length ~/ 3));
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('流式时只重新解析最后一条回答', (tester) async {
    const count = 20;
    var text = '';
    late StateSetter setText;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              setText = setState;
              return SingleChildScrollView(
                child: Column(
                  children: [
                    for (var i = 0; i < count; i++)
                      AiChatAnswerText('## 第 $i 条\n- **要点** 一\n- 要点二'),
                    AiChatAnswerText(text, streaming: true),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    AiChatAnswerText.debugParseCount = 0;
    const rounds = 30;
    for (var i = 0; i < rounds; i++) {
      setText(() => text += '字');
      await tester.pump();
    }
    final parsed = AiChatAnswerText.debugParseCount;
    // ignore: avoid_print
    print('[perf] 列表 ${count + 1} 条回答，流式重建 $rounds 次：解析 $parsed 次');
    expect(parsed, rounds);
  });
}
