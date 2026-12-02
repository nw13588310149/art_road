import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/app/router/app_navigator.dart';
import 'package:the_road_of_art_flutter/app/router/route_paths.dart';
import 'package:the_road_of_art_flutter/core/audio/recording/recording_capture.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/widgets/image_ask_layer.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/ai_chat_repository.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/ai_chat_socket_service.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/image_ask_models.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/ai_chat_socket_dispatcher.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/ai_voice_input_state.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/image_ask_controller.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/ui/ai_chat_page.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/ui/image_ask_panel.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/ui/widgets/ai_voice_input_button.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/voice_record_overlay.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/voice_record_session.dart';
import 'package:the_road_of_art_flutter/features/wallet/data/wallet_repository.dart';
import 'package:the_road_of_art_flutter/features/wallet/state/wallet_controller.dart';

class _FakeAskAiChatRepository implements AiChatRepository {
  int uploadCount = 0;
  int createSessionCount = 0;
  final List<Map<String, dynamic>> sentCalls = <Map<String, dynamic>>[];
  final List<String> getMessagesCalls = <String>[];
  final List<String> transcribePaths = <String>[];
  List<Map<String, dynamic>> sessionsData = <Map<String, dynamic>>[
    {'id': 'ask-session-1', 'title': '石膏头像写生'},
  ];

  ApiResponse uploadResponse = const ApiResponse(
    code: 0,
    msg: 'ok',
    data: <String, dynamic>{
      'path': '/f/ask-uploaded.jpg',
      'url': 'http://127.0.0.1/f/ask-uploaded.jpg',
    },
  );
  ApiResponse createResponse = const ApiResponse(
    code: 0,
    msg: 'ok',
    data: <String, dynamic>{'id': 'ask-session-1'},
  );
  ApiResponse Function(int callIndex)? onSend;
  ApiResponse messagesResponse = const ApiResponse(
    code: 0,
    msg: 'ok',
    data: <Map<String, dynamic>>[
      {'id': 'm1', 'role': 'user', 'content': '问题'},
      {'id': 'm2', 'role': 'assistant', 'content': '这是 60 秒超时后的兜底回答。'},
    ],
  );
  Future<String> Function(String path)? onTranscribe;

  @override
  Future<ApiResponse> uploadAttachment({
    required Uint8List bytes,
    required String filename,
  }) async {
    uploadCount++;
    return uploadResponse;
  }

  @override
  Future<ApiResponse> createSession({
    required String title,
    String robot = 'deepseek',
  }) async {
    createSessionCount++;
    return createResponse;
  }

  @override
  Future<ApiResponse> sendMessage({
    required String sessionId,
    required String content,
    required bool isDeep,
    required bool isNet,
    String? model,
    required String systemPrompt,
    List<Map<String, dynamic>> attachments = const [],
    Map<String, dynamic>? imageContext,
  }) async {
    final index = sentCalls.length;
    sentCalls.add(<String, dynamic>{
      'sessionId': sessionId,
      'content': content,
      'isDeep': isDeep,
      'isNet': isNet,
      'model': model,
      'attachments': attachments,
      'imageContext': imageContext,
    });
    if (onSend != null) {
      return onSend!(index);
    }
    return ApiResponse(
      code: 0,
      msg: 'ok',
      data: <String, dynamic>{
        'sessionId': sessionId,
        'replyId': 'reply-$index',
        'cost': index == 0 ? 5 : 2,
        'balance': index == 0 ? 95 : 93,
      },
    );
  }

  @override
  Future<ApiResponse> getMessages(String sessionId, {int size = 100}) async {
    getMessagesCalls.add(sessionId);
    return messagesResponse;
  }

  @override
  Future<String> transcribe(String path) {
    transcribePaths.add(path);
    if (onTranscribe != null) {
      return onTranscribe!(path);
    }
    return Future<String>.value('这张画的明暗关系怎么加强？');
  }

  @override
  Future<ApiResponse> getSessionList({int current = 1, int size = 50}) async {
    return ApiResponse(code: 0, msg: 'ok', data: sessionsData);
  }

  @override
  Future<ApiResponse> noSuchMethod(Invocation invocation) async {
    return const ApiResponse(code: 0, msg: 'ok', data: <Object>[]);
  }
}

class _FakeWalletRepository extends WalletRepository {
  _FakeWalletRepository() : super.unavailable();

  @override
  bool get isAvailable => true;

  @override
  Future<ApiResponse> getOverview() async {
    return const ApiResponse(
      code: 0,
      msg: 'ok',
      data: <String, dynamic>{
        'balance': 100,
        'prices': <Map<String, dynamic>>[],
        'notes': <String>['语音转文字不扣算力'],
        'recent': <Map<String, dynamic>>[],
      },
    );
  }

  @override
  Future<ApiResponse> getLedger({int current = 1, int size = 20}) async {
    return const ApiResponse(
      code: 0,
      msg: 'ok',
      data: <String, dynamic>{
        'records': <Object>[],
        'total': 0,
        'current': 1,
        'size': 20,
        'pages': 0,
      },
    );
  }
}

class _FakeCapture implements RecordingCapture {
  _FakeCapture() {
    instances.add(this);
  }

  static final List<_FakeCapture> instances = <_FakeCapture>[];

  final _levels = StreamController<double>.broadcast();
  int started = 0;
  int stopped = 0;
  int cancelled = 0;

  @override
  Stream<double> get amplitudes => _levels.stream;

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<void> start({required String path}) async => started++;

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<String?> stop() async {
    stopped++;
    return 'voice_ask.m4a';
  }

  @override
  Future<void> cancel() async => cancelled++;

  @override
  Future<bool> isRecording() async => started > stopped + cancelled;

  @override
  Future<bool> isPaused() async => false;

  @override
  Future<void> dispose() async => _levels.close();
}

final Uint8List _fakeJpeg = Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xD9]);

Future<ProviderContainer> _pumpHarness(
  WidgetTester tester, {
  required _FakeAskAiChatRepository repo,
  required AiChatSocketDispatcher dispatcher,
  void Function(RouteSettings settings)? onNavigate,
  Size screenSize = const Size(1180, 820),
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = screenSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final walletRepo = _FakeWalletRepository();
  final container = ProviderContainer(
    overrides: [
      appStorageProvider.overrideWithValue(AppStorage(prefs)),
      aiChatRepositoryProvider.overrideWithValue(repo),
      aiChatSocketDispatcherProvider.overrideWithValue(dispatcher),
      walletRepositoryProvider.overrideWithValue(walletRepo),
      imageAskControllerProvider.overrideWithProvider(
        StateNotifierProvider.autoDispose.family<
          ImageAskController,
          ImageAskState,
          ImageAskRequest
        >((ref, request) {
          return ImageAskController(
            request: request,
            repository: ref.watch(aiChatRepositoryProvider),
            dispatcher: ref.watch(aiChatSocketDispatcherProvider),
            onBalanceChanged: (balance) {
              ref.read(walletControllerProvider.notifier).applyBalance(balance);
            },
            imagePreparer: (_) async => _fakeJpeg,
          );
        }),
      ),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        theme: AppTheme.light,
        onGenerateRoute: (settings) {
          onNavigate?.call(settings);
          if (settings.name == RoutePaths.personalAi) {
            final args = settings.arguments as Map<String, dynamic>?;
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) =>
                  Scaffold(body: Text('已进入小美会话:${args?['sessionId']}')),
            );
          }
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Center(child: Text('底层画布区域'))),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  setUp(() {
    _FakeCapture.instances.clear();
    VoiceRecordSession.debugCreateCapture = _FakeCapture.new;
    VoiceRecordSession.debugLoadBytes = (_) async => Uint8List(128);
  });

  tearDown(() {
    VoiceRecordSession.debugCreateCapture = null;
    VoiceRecordSession.debugLoadBytes = null;
  });

  testWidgets('问图面板：快捷问题首问带附件与 imageContext，流式收尾显示标识和消耗，追问不带附件，可跳转小美继续', (
    tester,
  ) async {
    final repo = _FakeAskAiChatRepository();
    final dispatcher = AiChatSocketDispatcher();
    var mainHandlerHits = 0;
    dispatcher.setHandler((_) => mainHandlerHits++);
    RouteSettings? pushedRoute;

    final container = await _pumpHarness(
      tester,
      repo: repo,
      dispatcher: dispatcher,
      onNavigate: (settings) => pushedRoute = settings,
    );

    final ui.Image snapshot = (await tester.runAsync(
      () => createTestImage(width: 200, height: 200),
    ))!;
    final ui.Image duplicateSnapshot = (await tester.runAsync(
      () => createTestImage(width: 120, height: 120),
    ))!;
    final longTitle = '石膏头像写生练习标题超过四十个字石膏头像写生练习标题超过四十个字石膏头像写生练习标题超过四十个字';
    final request = ImageAskRequest(
      src: 'http://127.0.0.1/a/sketch.jpg',
      snapshot: snapshot,
      title: '  $longTitle  ',
      subject: 'sketch',
      origin: ImageAskOrigin.viewer,
    );

    unawaited(showImageAskPanel(rootNavigatorKey.currentContext!, request));
    await tester.pumpAndSettle();

    // 面板包在 ImageAskOptOut 里，且重复打开会直接忽略并释放新 request。
    expect(
      find.descendant(
        of: find.byType(ImageAskPanel),
        matching: find.byType(ImageAskOptOut),
      ),
      findsOneWidget,
    );
    await showImageAskPanel(
      rootNavigatorKey.currentContext!,
      ImageAskRequest(snapshot: duplicateSnapshot),
    );
    expect(duplicateSnapshot.debugDisposed, isTrue);
    expect(snapshot.debugDisposed, isFalse);

    // 五个快捷问题齐全。
    for (final label in ['技法解读', '加强点', '构图与空间', '明暗或色彩', '怎么临摹']) {
      expect(find.text(label), findsOneWidget);
    }

    // 点「加强点」发起第一次提问。
    await tester.tap(find.text('加强点'));
    await tester.pump();

    expect(repo.uploadCount, 1);
    expect(repo.createSessionCount, 1);
    expect(repo.sentCalls.length, 1);
    final firstCall = repo.sentCalls.first;
    expect(firstCall['content'], '这张画有哪些地方可以加强？请按优先顺序说，并给出具体的练习办法。');
    expect((firstCall['attachments'] as List).length, 1);
    final ctx = firstCall['imageContext'] as Map<String, dynamic>;
    expect(ctx['source'], 'viewer');
    expect(ctx['subject'], '素描');
    expect((ctx['title'] as String).length, 40);
    // send 返回 balance=95 立即同步到钱包。
    expect(container.read(walletControllerProvider).balance, 95);

    // 生成中：输入文字但发送按钮仍禁用。
    await tester.enterText(find.byType(TextField), '暗部交界线怎么画？');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('发送'));
    await tester.pump();
    expect(repo.sentCalls.length, 1);

    // 推送 10004 增量与 10005 收尾，命中会话监听且不落到主页面 handler。
    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.stream,
        payload: {
          'type': 10004,
          'sessionId': 'ask-session-1',
          'content': '先统一暗部，',
        },
      ),
    );
    await tester.pump(ImageAskController.streamFlushInterval);
    expect(find.textContaining('先统一暗部，'), findsOneWidget);
    expect(find.text(aiGeneratedNotice), findsNothing);

    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.full,
        payload: {
          'type': 10005,
          'sessionId': 'ask-session-1',
          'content': '先统一暗部，再加强五官体块转折。',
          'cost': 5,
          'balance': 95,
        },
      ),
    );
    await tester.pump();
    expect(mainHandlerHits, 0);
    expect(find.text('先统一暗部，再加强五官体块转折。'), findsOneWidget);
    expect(find.text(aiGeneratedNotice), findsOneWidget);
    expect(find.text('本次消耗 5 算力 · 剩余 95'), findsOneWidget);
    expect(find.text('在小美同学中继续'), findsOneWidget);

    // 收尾后发送追问：不再上传图片、不带附件，imageContext 每轮都重新带上。
    await tester.tap(find.bySemanticsLabel('发送'));
    await tester.pump();
    expect(repo.uploadCount, 1);
    expect(repo.createSessionCount, 1);
    expect(repo.sentCalls.length, 2);
    final secondCall = repo.sentCalls[1];
    expect(secondCall['content'], '暗部交界线怎么画？');
    expect(secondCall['attachments'], isEmpty);
    expect(secondCall['imageContext'], ctx);

    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.full,
        payload: {
          'type': 10005,
          'sessionId': 'ask-session-1',
          'content': '顺着骨骼转折轻重交替排线。',
          'cost': 2,
          'balance': 93,
        },
      ),
    );
    await tester.pump();
    expect(find.text('本次消耗 2 算力 · 剩余 93'), findsOneWidget);
    expect(container.read(walletControllerProvider).balance, 93);

    // 点击「在小美同学中继续」：关闭面板（释放 snapshot），携带 sessionId 打开 /personal-Ai。
    await tester.tap(find.text('在小美同学中继续'));
    await tester.pumpAndSettle();
    expect(snapshot.debugDisposed, isTrue);
    expect(pushedRoute?.name, RoutePaths.personalAi);
    expect(pushedRoute?.arguments, {'sessionId': 'ask-session-1'});
    expect(find.text('已进入小美会话:ask-session-1'), findsOneWidget);
  });

  testWidgets('问图面板：60 秒未收到 10005 时用 getMessages 兜底收尾；失败退回显示退回提示', (
    tester,
  ) async {
    final repo = _FakeAskAiChatRepository();
    final dispatcher = AiChatSocketDispatcher();
    await _pumpHarness(tester, repo: repo, dispatcher: dispatcher);

    unawaited(
      showImageAskPanel(
        rootNavigatorKey.currentContext!,
        ImageAskRequest(src: 'http://127.0.0.1/a/sketch.jpg', title: '静物素描'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('技法解读'));
    await tester.pump();
    expect(repo.getMessagesCalls, isEmpty);

    // 快进 60 秒触发 getMessages 兜底。
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(repo.getMessagesCalls, ['ask-session-1']);
    expect(find.text('这是 60 秒超时后的兜底回答。'), findsOneWidget);
    expect(find.text(aiGeneratedNotice), findsOneWidget);

    // 第二问模拟 10005 返回 cost=0 且生成失败，显示「没有生成成功，算力已退回」。
    await tester.enterText(find.byType(TextField), '再讲讲笔触');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('发送'));
    await tester.pump();

    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.full,
        payload: {
          'type': 10005,
          'sessionId': 'ask-session-1',
          'content': '回复没有生成成功，请重新发送',
          'cost': 0,
          'balance': 95,
        },
      ),
    );
    await tester.pump();
    expect(find.text('没有生成成功，算力已退回'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
  });

  testWidgets('问图面板：业务码 402 撤掉这一问、问题退回输入框，「去钱包」打开「我的算力」；充值后再问重新带图', (
    tester,
  ) async {
    var rejectSend = true;
    final repo = _FakeAskAiChatRepository()
      ..onSend = (index) => rejectSend
          ? const ApiResponse(code: 402, msg: '算力不足，请先充值', data: null)
          : ApiResponse(
              code: 0,
              msg: 'ok',
              data: <String, dynamic>{
                'sessionId': 'ask-session-1',
                'replyId': 'reply-$index',
                'cost': 5,
                'balance': 95,
              },
            );
    final dispatcher = AiChatSocketDispatcher();
    await _pumpHarness(
      tester,
      repo: repo,
      dispatcher: dispatcher,
      screenSize: const Size(1024, 768),
    );

    unawaited(
      showImageAskPanel(
        rootNavigatorKey.currentContext!,
        ImageAskRequest(src: 'http://127.0.0.1/a/sketch.jpg'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('构图与空间'));
    await tester.pump();

    const question = '请分析这张画的构图和空间关系，并指出可以调整的地方。';
    expect(find.text('算力不足，请先充值，问题还在输入框'), findsOneWidget);
    expect(find.text('去钱包'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
    // 没有留下半条消息：快捷问题重新出现，问题回到输入框。
    expect(find.text('技法解读'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        question);
    expect(repo.sentCalls.single['imageContext'], isNotNull);

    await tester.tap(find.text('去钱包'));
    await tester.pumpAndSettle();
    expect(find.text('我的算力'), findsOneWidget);
    Navigator.of(tester.element(find.text('我的算力'))).pop();
    await tester.pumpAndSettle();

    // 再问一次：图片还没交给过模型，所以重新带附件；提示消失。
    rejectSend = false;
    await tester.tap(find.bySemanticsLabel('发送'));
    await tester.pump();
    expect(repo.sentCalls, hasLength(2));
    expect((repo.sentCalls[1]['attachments'] as List), hasLength(1));
    expect(repo.sentCalls[1]['content'], question);
    expect(find.text('去钱包'), findsNothing);
    dispatcher.dispatch(
      const AiChatSocketEvent(
        type: AiChatSocketEventType.full,
        payload: {
          'type': 10005,
          'sessionId': 'ask-session-1',
          'content': '主体偏中，可以把苹果组往左移一点。',
          'cost': 5,
          'balance': 95,
        },
      ),
    );
    await tester.pump();
    expect(find.text('本次消耗 5 算力 · 剩余 95'), findsOneWidget);
  });

  testWidgets('麦克风按钮：按住说话松开后上传并转写填入输入框（不自动发送），上滑取消，转写失败提示', (tester) async {
    final repo = _FakeAskAiChatRepository();
    final dispatcher = AiChatSocketDispatcher();
    await _pumpHarness(tester, repo: repo, dispatcher: dispatcher);

    unawaited(
      showImageAskPanel(
        rootNavigatorKey.currentContext!,
        ImageAskRequest(src: 'http://127.0.0.1/a/sketch.jpg'),
      ),
    );
    await tester.pumpAndSettle();

    // 先在输入框预填一段文字，验证转写结果接在已有文字后面且不自动发送。
    await tester.enterText(find.byType(TextField), '请帮我看：');
    await tester.pump();

    final micFinder = find.byType(AiVoiceInputButton);
    final micCenter = tester.getCenter(micFinder);

    // 1. 按住超过 1 秒松手 -> 上传 -> 转写 -> 填入输入框但不发送。
    final hold = await tester.startGesture(micCenter);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(VoiceRecordOverlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1200));
    await hold.up();
    await tester.pumpAndSettle();

    expect(_FakeCapture.instances.last.stopped, 1);
    expect(repo.uploadCount, 1);
    expect(repo.transcribePaths, ['/f/ask-uploaded.jpg']);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '请帮我看：这张画的明暗关系怎么加强？');
    expect(repo.sentCalls, isEmpty);

    // 2. 按住后上滑超过取消阈值松手 -> 取消，不上传也不转写。
    final cancelGesture = await tester.startGesture(micCenter);
    await tester.pump(const Duration(milliseconds: 600));
    await cancelGesture.moveBy(const Offset(0, -100));
    await tester.pump(const Duration(milliseconds: 600));
    await cancelGesture.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(_FakeCapture.instances.last.cancelled, 1);
    expect(repo.uploadCount, 1);
    expect(repo.transcribePaths.length, 1);
    expect(field.controller!.text, '请帮我看：这张画的明暗关系怎么加强？');

    // 3. 转写失败时通过 AppToast 显示服务端中文提示。
    repo.onTranscribe = (_) async =>
        throw const AiChatRepositoryException('语音不清楚，请靠近麦克风再试');
    final failGesture = await tester.startGesture(micCenter);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 1200));
    await failGesture.up();
    await tester.pumpAndSettle();
    expect(find.text('语音不清楚，请靠近麦克风再试'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('按住说话：识别服务临时 503 只提示；503「语音输入暂未开通」后本次登录隐藏入口', (tester) async {
    final repo = _FakeAskAiChatRepository();
    final dispatcher = AiChatSocketDispatcher();
    final container = await _pumpHarness(
      tester,
      repo: repo,
      dispatcher: dispatcher,
    );

    unawaited(
      showImageAskPanel(
        rootNavigatorKey.currentContext!,
        ImageAskRequest(src: 'http://127.0.0.1/a/sketch.jpg'),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> holdAndRelease() async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(AiVoiceInputButton)),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 1200));
      await gesture.up();
      await tester.pumpAndSettle();
    }

    repo.onTranscribe = (_) async => throw const AiChatRepositoryException(
      '语音识别暂时不可用，请先用文字输入',
      code: 503,
    );
    await holdAndRelease();
    expect(find.text('语音识别暂时不可用，请先用文字输入'), findsOneWidget);
    expect(find.bySemanticsLabel('按住说话'), findsOneWidget);
    expect(container.read(aiVoiceInputClosedProvider), isFalse);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    repo.onTranscribe = (_) async =>
        throw const AiChatRepositoryException('语音输入暂未开通', code: 503);
    await holdAndRelease();
    expect(find.text('语音输入暂未开通'), findsOneWidget);
    expect(container.read(aiVoiceInputClosedProvider), isTrue);
    expect(find.bySemanticsLabel('按住说话'), findsNothing);
    expect(find.bySemanticsLabel('发送'), findsOneWidget);
    expect(repo.transcribePaths, hasLength(2));
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('小美同学主页面：语音输入已关闭时输入栏不显示按住说话，其它按钮照旧', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          aiChatRepositoryProvider.overrideWithValue(_FakeAskAiChatRepository()),
          aiChatSocketDispatcherProvider.overrideWithValue(
            AiChatSocketDispatcher(),
          ),
          walletRepositoryProvider.overrideWithValue(_FakeWalletRepository()),
          aiVoiceInputClosedProvider.overrideWith((ref) => true),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: AiChatPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('按住说话'), findsNothing);
    expect(find.bySemanticsLabel('添加附件'), findsOneWidget);
    expect(find.bySemanticsLabel('发送'), findsOneWidget);
  });

  testWidgets('小美同学主页面：传入 sessionId 自动选中该会话并加载历史消息，输入区包含语音按钮', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = _FakeAskAiChatRepository()
      ..sessionsData = <Map<String, dynamic>>[
        {'id': 'other-1', 'title': '早期对话'},
        {'id': 'ask-session-99', 'title': '大卫石膏像'},
      ]
      ..messagesResponse = const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <Map<String, dynamic>>[
          {'id': 'u1', 'role': 'user', 'content': '这张画有哪些地方可以加强？'},
          {'id': 'a1', 'role': 'assistant', 'content': '从素描角度看，先检查形体结构。'},
        ],
      );
    final dispatcher = AiChatSocketDispatcher();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appStorageProvider.overrideWithValue(AppStorage(prefs)),
          aiChatRepositoryProvider.overrideWithValue(repo),
          aiChatSocketDispatcherProvider.overrideWithValue(dispatcher),
          walletRepositoryProvider.overrideWithValue(_FakeWalletRepository()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: AiChatPage(sessionId: 'ask-session-99')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repo.getMessagesCalls, contains('ask-session-99'));
    expect(find.text('从素描角度看，先检查形体结构。'), findsOneWidget);
    expect(find.byType(AiVoiceInputButton), findsOneWidget);
  });
}
