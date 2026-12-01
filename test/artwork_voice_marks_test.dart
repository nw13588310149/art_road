import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/audio/recording/recording_capture.dart';
import 'package:the_road_of_art_flutter/core/audio/recording/recording_playback.dart';
import 'package:the_road_of_art_flutter/core/demo/data/demo_artwork_seed.dart';
import 'package:the_road_of_art_flutter/core/demo/data/demo_artwork_store.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/artworks/data/artwork_models.dart';
import 'package:the_road_of_art_flutter/features/artworks/state/artwork_review_controller.dart';
import 'package:the_road_of_art_flutter/features/artworks/state/artwork_voice_player.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/artwork_mark_editor.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/artwork_review_workspace.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/student_artwork_detail_view.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/artwork_annotation.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/artwork_mark_layer.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/artwork_mark_voice_tag.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/voice_record_overlay.dart';
import 'package:the_road_of_art_flutter/features/artworks/ui/widgets/voice_record_session.dart';

const _uploaded = 'http://127.0.0.1/f/held_voice.m4a';

/// 不碰麦克风的录音：记下开始、停止、取消了几次。
class _FakeCapture implements RecordingCapture {
  _FakeCapture() {
    created.add(this);
  }

  static final created = <_FakeCapture>[];
  static bool allowed = true;

  /// 不为空时 [hasPermission] 等它完成才返回（模拟权限弹窗还开着）。
  static Completer<void>? gate;

  final _levels = StreamController<double>.broadcast();
  int started = 0;
  int stopped = 0;
  int cancelled = 0;

  @override
  Stream<double> get amplitudes => _levels.stream;
  @override
  Future<bool> hasPermission() async {
    await gate?.future;
    return allowed;
  }

  @override
  Future<void> start({required String path}) async => started++;
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<String?> stop() async {
    stopped++;
    return 'held_voice.m4a';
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

/// 不出声的播放器：记下播了哪一段、是不是在播。
class _FakePlayback implements RecordingPlayback {
  _FakePlayback() {
    created.add(this);
  }

  static final created = <_FakePlayback>[];

  final _status = StreamController<RecordingPlaybackStatus>.broadcast();
  String? source;
  bool playing = false;

  @override
  Stream<int> get positionMs => const Stream<int>.empty();
  @override
  Stream<int> get durationMs => const Stream<int>.empty();
  @override
  Stream<RecordingPlaybackStatus> get status => _status.stream;
  @override
  bool get isPlaying => playing;
  @override
  bool get isCompleted => false;
  @override
  int? get currentDurationMs => 9000;
  @override
  Future<int?> setSource(String source, {required bool isUrl}) async {
    this.source = source;
    return 9000;
  }

  @override
  Future<int?> setSources(
    List<String> sources, {
    required bool isUrl,
    List<int>? segmentDurationsMs,
    int? totalDurationMs,
  }) async => null;

  void _emit(bool value) {
    playing = value;
    if (!_status.isClosed) {
      _status.add(RecordingPlaybackStatus(playing: value, completed: false));
    }
  }

  @override
  Future<void> play() async => _emit(true);
  @override
  Future<void> pause() async => _emit(false);
  @override
  Future<void> stop() async => _emit(false);
  @override
  Future<void> seek(int positionMs) async {}
  @override
  Future<void> dispose() async {
    playing = false;
    await _status.close();
  }
}

final _pixel = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  required DemoAccount account,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': account.token,
  });
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1000, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        artworkVoiceUploaderProvider.overrideWithValue(
          (bytes, filename) async => _uploaded,
        ),
        artworkPlaybackFactoryProvider.overrideWithValue(_FakePlayback.new),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          builder: (_) => Scaffold(backgroundColor: AppColors.page, body: page),
        ),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 5));
}

Future<List<ArtworkReview>> _reviewsAsStudent(String artworkId) async {
  final router = DemoBackend.marking;
  final path = '/app/artworks/$artworkId';
  final endpoint = router.match('GET', path)!;
  final data = await endpoint.handler(
    DemoRequest(
      method: 'GET',
      path: path,
      query: const {},
      body: const {},
      headers: {'token': DemoAccounts.student.token},
      pathParams: endpoint.params,
    ),
  );
  return ArtworkDetail.fromJson(data).reviews;
}

Future<void> _seedVoiceMarks(String artworkId) async {
  final router = DemoBackend.marking;
  const path = '/school/teacher/artworks/review';
  final endpoint = router.match('POST', path)!;
  await endpoint.handler(
    DemoRequest(
      method: 'POST',
      path: path,
      query: const {'next': 'false'},
      body: {
        'artworkId': artworkId,
        'score': 85,
        'maxScore': 100,
        'content': null,
        'tagIds': <String>[],
        'marks': [
          {
            'id': 'mk-a',
            'imageIndex': 0,
            'x': 0.3,
            'y': 0.3,
            'text': '',
            'voiceUrl': _uploaded,
            'voiceSeconds': 75,
          },
          // 靠右边的一处：标签放到编号左边，不伸出画面。
          {
            'id': 'mk-b',
            'imageIndex': 0,
            'x': 0.98,
            'y': 0.5,
            'text': '',
            'voiceUrl': _uploaded,
            'voiceSeconds': 9,
          },
          {'id': 'mk-c', 'imageIndex': 0, 'x': 0.6, 'y': 0.7, 'text': '投影再虚一些'},
        ],
      },
      headers: {'token': DemoAccounts.teacher.token},
      pathParams: endpoint.params,
    ),
  );
}

Future<void> _openMarking(WidgetTester tester, String id) async {
  await _pump(
    tester,
    ArtworkReviewWorkspace(artworkId: id, onBack: () {}, onOpenArtwork: (_) {}),
    account: DemoAccounts.teacher,
  );
  await tester.tap(find.widgetWithText(AppPlainButton, '定点点评'));
  await _settle(tester);
}

void main() {
  setUpAll(registerDemoFixtures);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DemoStore.init();
    await DemoStore.reset();
    DemoArtworkStore.clearCache();
    _FakeCapture.created.clear();
    _FakePlayback.created.clear();
    _FakeCapture.allowed = true;
    _FakeCapture.gate = null;
    VoiceRecordSession.debugCreateCapture = _FakeCapture.new;
    VoiceRecordSession.debugLoadBytes = (_) async => Uint8List(16);
    ArtworkAnnotatedImage.debugImageProvider = (_) => MemoryImage(_pixel);
  });
  tearDown(() {
    VoiceRecordSession.debugCreateCapture = null;
    VoiceRecordSession.debugLoadBytes = null;
  });

  group('按住说话', () {
    testWidgets('够一秒松手就上传，回调路径和秒数', (tester) async {
      final session = VoiceRecordSession();
      addTearDown(session.dispose);
      final ends = <(VoiceRecordEnd, String, int)>[];
      expect(
        session.begin(
          owner: 'a',
          upload: (bytes, name) async => _uploaded,
          onEnd: (end, path, seconds) => ends.add((end, path, seconds)),
        ),
        true,
      );
      expect(session.phase, VoiceRecordPhase.starting);
      // 已经有一段在录时不接第二段。
      expect(
        session.begin(
          owner: 'b',
          upload: (bytes, name) async => _uploaded,
          onEnd: (_, _, _) {},
        ),
        false,
      );
      await tester.pump();
      expect(session.phase, VoiceRecordPhase.recording);
      expect(session.isFor('a'), true);
      expect(session.isFor('b'), false);
      await tester.pump(const Duration(seconds: 3));
      expect(session.seconds, 3);
      session.release();
      await tester.pump();
      await tester.pump();
      expect(ends, [(VoiceRecordEnd.saved, _uploaded, 3)]);
      expect(session.busy, false);
      expect(_FakeCapture.created.single.stopped, 1);
    });

    testWidgets('上滑过了取消线再松手不保存，滑回来照常保存', (tester) async {
      final session = VoiceRecordSession();
      addTearDown(session.dispose);
      final ends = <VoiceRecordEnd>[];
      void begin() => session.begin(
        owner: 'a',
        upload: (bytes, name) async => _uploaded,
        onEnd: (end, _, _) => ends.add(end),
      );
      begin();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      session.move(-VoiceRecordSession.cancelDistance - 1);
      expect(session.willCancel, true);
      session.release();
      await tester.pump();
      expect(ends, [VoiceRecordEnd.cancelled]);
      expect(_FakeCapture.created.single.cancelled, 1);

      begin();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      session.move(-VoiceRecordSession.cancelDistance - 1);
      session.move(-10);
      expect(session.willCancel, false);
      session.release();
      await tester.pump();
      await tester.pump();
      expect(ends.last, VoiceRecordEnd.saved);
    });

    testWidgets('不到一秒算太短；录音还没起来就松手也不会一直录下去', (tester) async {
      final session = VoiceRecordSession();
      addTearDown(session.dispose);
      final ends = <VoiceRecordEnd>[];
      void begin() => session.begin(
        owner: 'a',
        upload: (bytes, name) async => _uploaded,
        onEnd: (end, _, _) => ends.add(end),
      );
      begin();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      session.release();
      await tester.pump();
      expect(ends, [VoiceRecordEnd.tooShort]);

      // 权限弹窗还开着时手指已经抬起。
      final gate = _FakeCapture.gate = Completer<void>();
      begin();
      await tester.pump();
      expect(session.phase, VoiceRecordPhase.starting);
      session.release();
      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(ends.last, VoiceRecordEnd.tooShort);
      expect(session.busy, false);
      await tester.pump(const Duration(seconds: 5));
      expect(session.seconds, 0);

      _FakeCapture.gate = null;
      _FakeCapture.allowed = false;
      begin();
      await tester.pump();
      await tester.pump();
      expect(ends.last, VoiceRecordEnd.denied);
    });

    testWidgets('说到上限自动结束并上传', (tester) async {
      final session = VoiceRecordSession();
      addTearDown(session.dispose);
      final ends = <(VoiceRecordEnd, int)>[];
      session.begin(
        owner: 'a',
        upload: (bytes, name) async => _uploaded,
        onEnd: (end, _, seconds) => ends.add((end, seconds)),
      );
      await tester.pump();
      await tester.pump(
        const Duration(seconds: VoiceRecordSession.maxSeconds - 5),
      );
      expect(session.remainingSeconds, 5);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      await tester.pump();
      expect(ends, [(VoiceRecordEnd.saved, VoiceRecordSession.maxSeconds)]);
    });
  });

  group('长按画面直接说', () {
    testWidgets('长按加一处并亮起录音画面，松手后这一处带语音标签，随点评保存', (tester) async {
      const id = DemoArtworkSeed.storyPendingId2;
      await _openMarking(tester, id);
      expect(find.text('长按画面'), findsOneWidget);

      final at = tester.getCenter(find.byType(ArtworkMarkLayer));
      final finger = await tester.startGesture(at);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(find.byType(VoiceRecordOverlay), findsOneWidget);
      expect(find.text('第 1 处 · 正在录音'), findsOneWidget);
      expect(find.text('松开结束 · 上滑取消'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('0:02'), findsOneWidget);
      // 录音时这一处已经在右栏选中，但不弹键盘。
      expect(find.text('第 1 处'), findsOneWidget);

      await finger.up();
      await _settle(tester);
      expect(find.byType(VoiceRecordOverlay), findsNothing);
      expect(find.byType(ArtworkMarkVoiceTag), findsOneWidget);
      expect(find.text('2″'), findsOneWidget);
      expect(find.text('（只有语音）'), findsOneWidget);

      await tester.tap(find.widgetWithText(AppPlainButton, '完成'));
      await _settle(tester);
      await tester.tap(find.widgetWithText(AppPlainButton, '保存'));
      await _settle(tester);
      final mark = (await _reviewsAsStudent(id)).single.marks.single;
      expect(mark.text, '');
      expect(mark.voiceUrl, _uploaded);
      expect(mark.voiceSeconds, 2);
      expect(mark.x, closeTo(0.5, 0.02));
      await _unmount(tester);
    });

    testWidgets('上滑到取消键再松手：这一处收回，不留空标记', (tester) async {
      const id = DemoArtworkSeed.storyPendingId2;
      await _openMarking(tester, id);
      final at = tester.getCenter(find.byType(ArtworkMarkLayer));
      final finger = await tester.startGesture(at);
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump(const Duration(seconds: 2));
      await finger.moveBy(const Offset(0, -100));
      await tester.pump();
      expect(find.text('松开手指，这段语音不保存'), findsOneWidget);
      await finger.up();
      await _settle(tester);
      expect(find.byType(VoiceRecordOverlay), findsNothing);
      expect(find.byType(ArtworkMarkDot), findsNothing);
      expect(find.text('第 1 处'), findsNothing);
      expect(_FakeCapture.created.single.cancelled, 1);
      await _unmount(tester);
    });

    testWidgets('点一下还是加一处写字，不会开始录音', (tester) async {
      const id = DemoArtworkSeed.storyPendingId2;
      await _openMarking(tester, id);
      await tester.tapAt(tester.getCenter(find.byType(ArtworkMarkLayer)));
      await _settle(tester);
      expect(find.text('第 1 处'), findsOneWidget);
      expect(find.byType(VoiceRecordOverlay), findsNothing);
      expect(_FakeCapture.created, isEmpty);
      // 点话筒只给提示。
      await tester.tap(find.bySemanticsLabel('按住说话，录制语音评语'));
      await tester.pump();
      expect(find.text('按住话筒说话，松开结束'), findsWidgets);
      expect(_FakeCapture.created, isEmpty);
      await _unmount(tester);
    });
  });

  group('点图上的语音标签直接播放', () {
    testWidgets('学生端：带标签和时长，靠右的标签不伸出画面；点标签就播，再点暂停', (tester) async {
      const id = DemoArtworkSeed.storyPendingId2;
      await _seedVoiceMarks(id);
      await _pump(
        tester,
        StudentArtworkDetailView(artworkId: id, onBack: () {}),
        account: DemoAccounts.student,
      );
      expect(find.byType(ArtworkMarkVoiceTag), findsNWidgets(2));
      expect(find.text('1′15″'), findsOneWidget);
      expect(find.text('9″'), findsOneWidget);
      final layer = tester.getRect(find.byType(ArtworkMarkLayer));
      final flipped = tester.getRect(
        find
            .ancestor(of: find.text('9″'), matching: find.byType(Container))
            .first,
      );
      expect(flipped.right, lessThanOrEqualTo(layer.right));

      await tester.tap(find.text('1′15″'));
      await _settle(tester);
      expect(_FakePlayback.created, hasLength(1));
      expect(_FakePlayback.created.single.source, _uploaded);
      expect(_FakePlayback.created.single.playing, true);
      expect(find.bySemanticsLabel('暂停第 1 处的语音'), findsOneWidget);

      await tester.tap(find.byType(ArtworkMarkVoiceTag).first);
      await _settle(tester);
      expect(_FakePlayback.created.single.playing, false);
      await _unmount(tester);
    });

    testWidgets('老师端：点标签只播放、不进定点点评；点编号照常进入', (tester) async {
      const id = DemoArtworkSeed.storyPendingId2;
      await _seedVoiceMarks(id);
      await _pump(
        tester,
        ArtworkReviewWorkspace(
          artworkId: id,
          onBack: () {},
          onOpenArtwork: (_) {},
        ),
        account: DemoAccounts.teacher,
      );
      expect(find.byType(ArtworkMarkVoiceTag), findsNWidgets(2));
      await tester.tap(find.bySemanticsLabel('播放第 2 处的语音，9 秒'));
      await _settle(tester);
      expect(_FakePlayback.created.single.playing, true);
      expect(find.byType(ArtworkMarkEditorPanel), findsNothing);

      await tester.tap(find.byType(ArtworkMarkDot).first);
      await _settle(tester);
      expect(find.byType(ArtworkMarkEditorPanel), findsOneWidget);
      await _unmount(tester);
    });
  });
}
