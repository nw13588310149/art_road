import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_clock.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/interaction_ai_chat.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_wallet.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/network/chat_socket_service.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/core/widgets/app_text_field.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/data/ai_chat_repository.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/ai_chat_controller.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/state/ai_chat_socket_dispatcher.dart';
import 'package:the_road_of_art_flutter/features/ai_chat/ui/ai_chat_page.dart';
import 'package:the_road_of_art_flutter/features/shell/state/shell_state.dart';
import 'package:the_road_of_art_flutter/features/shell/ui/widgets/shell_top_bar.dart';
import 'package:the_road_of_art_flutter/features/wallet/data/wallet_models.dart';
import 'package:the_road_of_art_flutter/features/wallet/data/wallet_repository.dart';
import 'package:the_road_of_art_flutter/features/wallet/state/wallet_controller.dart';
import 'package:the_road_of_art_flutter/features/wallet/ui/wallet_dialog.dart';
import 'package:the_road_of_art_flutter/features/wallet/ui/wallet_format.dart';
import 'package:the_road_of_art_flutter/features/wallet/ui/wallet_top_pill.dart';
import 'package:the_road_of_art_flutter/features/wallet/ui/widgets/wallet_balance_card.dart';
import 'package:the_road_of_art_flutter/features/wallet/ui/widgets/wallet_redeem_section.dart';

class _FakeWalletRepository extends WalletRepository {
  _FakeWalletRepository() : super.unavailable();

  @override
  bool get isAvailable => true;

  Completer<ApiResponse>? overviewBlocker;
  ApiResponse overviewResponse = const ApiResponse(
    code: 0,
    msg: 'ok',
    data: <String, dynamic>{
      'balance': 128,
      'prices': <Map<String, dynamic>>[
        {
          'key': 'ai_text',
          'title': '小美提问 · 标准',
          'desc': '文字提问',
          'cost': 1,
        },
        {
          'key': 'ai_pro',
          'title': '小美提问 · 专业',
          'desc': '带深度思考',
          'cost': 3,
        },
      ],
      'notes': <String>['语音转文字不扣算力'],
      'recent': <Map<String, dynamic>>[
        {
          'id': '1',
          'delta': 100,
          'balance': 128,
          'kind': 'gift',
          'title': '新用户赠送',
          'createTime': '2026-11-20 10:00:00',
        },
      ],
    },
  );

  final Map<int, ApiResponse> ledgerPages = <int, ApiResponse>{};
  Completer<ApiResponse>? redeemBlocker;
  ApiResponse Function(String code)? onRedeem;

  @override
  Future<ApiResponse> getOverview() {
    if (overviewBlocker != null) {
      return overviewBlocker!.future;
    }
    return Future<ApiResponse>.value(overviewResponse);
  }

  @override
  Future<ApiResponse> getLedger({int current = 1, int size = 20}) {
    final page = ledgerPages[current];
    if (page != null) {
      return Future<ApiResponse>.value(page);
    }
    final data = overviewResponse.data;
    final recent = data is Map && data['recent'] is List
        ? data['recent'] as List
        : const <Object>[];
    return Future<ApiResponse>.value(
      ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'records': recent,
          'total': recent.length,
          'current': current,
          'size': size,
          'pages': recent.isEmpty ? 0 : 1,
        },
      ),
    );
  }

  @override
  Future<ApiResponse> redeem(String code) {
    if (redeemBlocker != null) {
      return redeemBlocker!.future;
    }
    if (onRedeem != null) {
      return Future<ApiResponse>.value(onRedeem!(code));
    }
    return Future<ApiResponse>.value(
      ApiResponse.failure('兑换码无效或已被使用', code: 400),
    );
  }
}

class _FakeAiChatRepository implements AiChatRepository {
  ApiResponse sendResponse = const ApiResponse(
    code: 402,
    msg: '算力不足，请先充值',
    data: null,
  );
  final deletedSessions = <String>[];

  @override
  Future<ApiResponse> noSuchMethod(Invocation invocation) async {
    if (invocation.memberName == #deleteSession) {
      deletedSessions.add(invocation.positionalArguments.first as String);
      return const ApiResponse(code: 0, msg: 'ok', data: null);
    }
    if (invocation.memberName == #getSessionList) {
      return const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <Map<String, dynamic>>[
          {'id': 's-1', 'title': '测试对话'},
        ],
      );
    }
    if (invocation.memberName == #createSession) {
      return const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{'id': 's-1'},
      );
    }
    if (invocation.memberName == #getMessages) {
      return const ApiResponse(code: 0, msg: 'ok', data: <Object>[]);
    }
    if (invocation.memberName == #sendMessage) {
      return sendResponse;
    }
    return const ApiResponse(code: 0, msg: 'ok', data: <Object>[]);
  }
}

ShellState _shellState({String nickname = '林小雨'}) => ShellState(
  navItems: buildDefaultNavItems(schoolCoursewareEnabled: true),
  footerNavItem: buildFeedbackFooterNavItem(),
  user: ShellUser(nickname: nickname, identity: '学生', province: '甘肃'),
);

/// 一个只有「打开钱包」按钮的页面，点它打开「我的算力」。
Future<void> _pumpWalletHost(
  WidgetTester tester,
  WalletRepository repo, {
  Size size = const Size(1180, 820),
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [walletRepositoryProvider.overrideWithValue(repo), ...overrides],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => AppButton(
              label: '打开钱包',
              onTap: () => showWalletDialog(context),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('wallet models defensive parsing', () {
    test('parses valid overview, ledger page and redeem payload', () {
      final redeem = WalletRedeemResult.fromJson(<String, dynamic>{
        'granted': 100,
        'balance': 228,
        'prices': [
          {
            'key': 'ai_text',
            'title': '小美提问 · 标准',
            'desc': '文字提问',
            'cost': 1,
          },
        ],
        'notes': ['语音转文字不扣算力'],
        'recent': [
          {
            'id': '12',
            'delta': -3,
            'balance': 228,
            'kind': 'spend',
            'title': '小美提问 · 专业',
            'createTime': '2026-11-30 19:20:11',
          },
        ],
      });
      expect(redeem.granted, 100);
      expect(redeem.overview.balance, 228);
      expect(redeem.overview.prices.single.cost, 1);
      expect(redeem.overview.notes, ['语音转文字不扣算力']);
      expect(redeem.overview.recent.single.formattedDelta, '-3');

      final page = WalletLedgerPage.fromJson(<String, dynamic>{
        'records': [
          {
            'id': '1',
            'delta': '100',
            'balance': 100.0,
            'kind': 'gift',
            'title': '新用户赠送',
            'createTime': '2026-11-01 09:00:00',
          },
        ],
        'total': '15',
        'current': '2',
        'size': '10',
        'pages': 2,
      });
      expect(page.total, 15);
      expect(page.current, 2);
      expect(page.size, 10);
      expect(page.records.single.formattedDelta, '+100');
    });

    test('survives missing fields and wrong types without throwing', () {
      final brokenOverview = WalletOverview.fromJson(<String, dynamic>{
        'balance': true,
        'prices': ['not-a-map', {'key': null, 'cost': 'bad'}],
        'notes': [null, '', 123],
        'recent': 'not-a-list',
      });
      expect(brokenOverview.balance, 0);
      expect(brokenOverview.prices, hasLength(1));
      expect(brokenOverview.prices.single.cost, 0);
      expect(brokenOverview.notes, ['123']);
      expect(brokenOverview.recent, isEmpty);

      expect(WalletOverview.fromJson(null).balance, 0);
      expect(WalletLedgerPage.fromJson('oops').records, isEmpty);
      expect(
        WalletLedgerPage.fromJson([
          {'id': 9, 'delta': 5},
        ]).records.single.id,
        '9',
      );
    });
  });

  group('WalletController', () {
    test('loads overview, redeems, paginates ledger and applies balance', () async {
      final repo = _FakeWalletRepository();
      repo.overviewResponse = ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'balance': 50,
          'prices': const <Object>[],
          'notes': const <String>[],
          'recent': [
            for (var i = 1; i <= 2; i++)
              {
                'id': 'e-$i',
                'delta': -1,
                'balance': 52 - i,
                'kind': 'spend',
                'title': '小美提问 · 标准',
                'createTime': '2026-11-30 10:0$i:00',
              },
          ],
        },
      );
      repo.ledgerPages[1] = ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'records': [
            for (var i = 1; i <= 2; i++)
              {
                'id': 'e-$i',
                'delta': -1,
                'balance': 52 - i,
                'kind': 'spend',
                'title': '小美提问 · 标准',
                'createTime': '2026-11-30 10:0$i:00',
              },
          ],
          'total': 3,
          'current': 1,
          'size': 2,
        },
      );
      repo.ledgerPages[2] = const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'records': [
            {
              'id': 'e-3',
              'delta': 100,
              'balance': 100,
              'kind': 'gift',
              'title': '新用户赠送',
              'createTime': '2026-11-20 09:00:00',
            },
          ],
          'total': 3,
          'current': 2,
          'size': 2,
        },
      );

      final controller = WalletController(repo, pageSize: 2);
      addTearDown(controller.dispose);

      await controller.loadOverview();
      expect(controller.state.balance, 50);
      expect(controller.state.entries.map((e) => e.id), ['e-1', 'e-2']);
      expect(controller.state.hasMoreLedger, isTrue);

      final pageErr = await controller.loadMoreLedger();
      expect(pageErr, isNull);
      expect(controller.state.entries.map((e) => e.id), ['e-1', 'e-2', 'e-3']);
      expect(controller.state.hasMoreLedger, isFalse);

      // 兑换失败保留原状态并返回错误提示。
      final failRedeem = await controller.redeem('BAD-CODE');
      expect(failRedeem.granted, isNull);
      expect(failRedeem.error, '兑换码无效或已被使用');
      expect(controller.state.balance, 50);

      // 兑换成功立即更新余额并在顶部追加新流水。
      repo.onRedeem = (code) => const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'granted': 100,
          'balance': 150,
          'prices': <Object>[],
          'notes': <String>[],
          'recent': [
            {
              'id': 'e-0',
              'delta': 100,
              'balance': 150,
              'kind': 'redeem',
              'title': '兑换码充值',
              'createTime': '2026-11-30 12:00:00',
            },
            {
              'id': 'e-1',
              'delta': -1,
              'balance': 51,
              'kind': 'spend',
              'title': '小美提问 · 标准',
              'createTime': '2026-11-30 10:01:00',
            },
          ],
        },
      );
      final okRedeem = await controller.redeem('DEMO-2026-MEIY-UJ88');
      expect(okRedeem.granted, 100);
      expect(okRedeem.error, isNull);
      expect(controller.state.balance, 150);
      expect(
        controller.state.entries.map((e) => e.id),
        ['e-0', 'e-1', 'e-2', 'e-3'],
      );

      // applyBalance 立即同步余额。
      controller.applyBalance(147);
      expect(controller.state.balance, 147);
      expect(controller.state.overview?.balance, 147);
    });

    test('reloads automatically when session account changes', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'token': DemoAccounts.student.token,
      });
      final prefs = await SharedPreferences.getInstance();
      await DemoStore.init();
      await DemoStore.reset();
      final storage = AppStorage(prefs);

      final router = DemoRouter('wallet-session-test');
      registerWalletFixtures(router);

      var currentBalance = 128;
      final fakeRepo = _FakeWalletRepository()
        ..overviewResponse = const ApiResponse(
          code: 0,
          msg: 'ok',
          data: <String, dynamic>{
            'balance': 128,
            'prices': <Object>[],
            'notes': <String>[],
            'recent': <Object>[],
          },
        );

      final container = ProviderContainer(
        overrides: [
          appStorageProvider.overrideWithValue(storage),
          walletRepositoryProvider.overrideWith((ref) {
            ref.watch(walletSessionTokenProvider);
            return _FakeWalletRepository()
              ..overviewResponse = ApiResponse(
                code: 0,
                msg: 'ok',
                data: <String, dynamic>{
                  'balance': currentBalance,
                  'prices': const <Object>[],
                  'notes': const <String>[],
                  'recent': const <Object>[],
                },
              );
          }),
        ],
      );
      addTearDown(container.dispose);
      expect(fakeRepo.isAvailable, isTrue);

      container.read(walletControllerProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(walletControllerProvider).balance, 128);

      currentBalance = 100;
      await storage.saveToken(DemoAccounts.teacher.token);
      container.read(walletControllerProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(walletControllerProvider).balance, 100);
    });
  });

  group('demo wallet and AI chat fixtures', () {
    late DemoRouter platform;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await DemoStore.init();
      await DemoStore.reset();
      platform = DemoRouter('wallet-fixture-platform');
      registerWalletFixtures(platform);
      registerAiChatFixtures(platform);
    });

    Future<Object?> call(
      String path,
      DemoAccount account, {
      Map<String, dynamic> body = const <String, dynamic>{},
    }) async {
      final match = platform.match('POST', path);
      expect(match, isNotNull, reason: path);
      return match!.handler(
        DemoRequest(
          method: 'POST',
          path: path,
          query: const <String, dynamic>{},
          body: body,
          headers: <String, dynamic>{'app-token': account.token},
          pathParams: match.params,
        ),
      );
    }

    test('every demo account balance equals ledger sum and uses DemoClock', () async {
      for (final account in DemoAccounts.all) {
        final overview =
            await call('/app/wallet/overview', account) as Map<String, dynamic>;
        final ledgerPage =
            await call(
                  '/app/wallet/ledger',
                  account,
                  body: {'current': 1, 'size': 100},
                )
                as Map<String, dynamic>;
        final records = (ledgerPage['records'] as List)
            .cast<Map<String, dynamic>>();
        expect(records, isNotEmpty, reason: account.name);
        final sum = records.fold<int>(0, (acc, r) => acc + (r['delta'] as int));
        expect(overview['balance'], sum, reason: account.name);
        expect(records.first['balance'], overview['balance']);
        expect(
          records.any((r) => r['kind'] == 'gift' && r['delta'] == 100),
          isTrue,
        );
        for (final row in records) {
          final parsed = DateTime.parse(
            '${row['createTime']}'.replaceFirst(' ', 'T'),
          );
          expect(parsed.isAfter(DemoClock.now()), isFalse);
        }
      }

      // 林小雨含新用户赠送、兑换码充值与历史对话消耗，初始余额 128。
      final studentOverview =
          await call('/app/wallet/overview', DemoAccounts.student)
              as Map<String, dynamic>;
      expect(studentOverview['balance'], 128);
      final recent = (studentOverview['recent'] as List)
          .cast<Map<String, dynamic>>();
      expect(recent.any((r) => r['kind'] == 'redeem'), isTrue);
      expect(recent.where((r) => r['kind'] == 'spend'), hasLength(3));
    });

    test('redeems demo code once per account and resets cleanly', () async {
      const account = DemoAccounts.student;
      final redeemed =
          await call(
                '/app/wallet/redeem',
                account,
                body: {'code': 'demo 2026-meiy-uj88'},
              )
              as Map<String, dynamic>;
      expect(redeemed['granted'], 100);
      expect(redeemed['balance'], 228);

      await expectLater(
        () => call(
          '/app/wallet/redeem',
          account,
          body: {'code': demoWalletRedeemCode},
        ),
        throwsA(
          isA<DemoApiException>()
              .having((e) => e.code, 'code', 400)
              .having((e) => e.message, 'msg', '兑换码无效或已被使用'),
        ),
      );

      await expectLater(
        () => call('/app/wallet/redeem', account, body: {'code': 'NOT-VALID'}),
        throwsA(
          isA<DemoApiException>()
              .having((e) => e.code, 'code', 400)
              .having((e) => e.message, 'msg', '兑换码无效或已被使用'),
        ),
      );

      // 其他账号仍可兑换自己的那一次。
      final teacherRedeemed =
          await call(
                '/app/wallet/redeem',
                DemoAccounts.teacher,
                body: {'code': demoWalletRedeemCode},
              )
              as Map<String, dynamic>;
      expect(teacherRedeemed['balance'], 200);

      // 重置演示数据后回到初始值且兑换码恢复可用。
      await DemoStore.reset();
      final afterReset =
          await call('/app/wallet/overview', account) as Map<String, dynamic>;
      expect(afterReset['balance'], 128);
      final redeemAgain =
          await call(
                '/app/wallet/redeem',
                account,
                body: {'code': demoWalletRedeemCode},
              )
              as Map<String, dynamic>;
      expect(redeemAgain['balance'], 228);
    });

    test('AI send charges all 4 tiers, pushes 10005 balance and rejects with 402', () async {
      const account = DemoAccounts.teacher; // 初始 100 算力
      final created =
          await call(
                '/app/user/chat-gpt/sessionCreate',
                account,
                body: {'title': '计费测试', 'robot': 'DeepSeek'},
              )
              as Map<String, dynamic>;
      final sessionId = '${created['id']}';

      final prefs = await SharedPreferences.getInstance();
      final storage = AppStorage(prefs);
      await storage.saveToken(account.token);
      final socket = ChatSocketService(storage: storage)..connect();
      addTearDown(socket.dispose);
      final finalFrames = <Map<String, dynamic>>[];
      final sub = socket.events.listen((event) {
        if (event.type == ChatSocketEventType.full &&
            event.payload['type'] == 10005) {
          finalFrames.add(event.payload);
        }
      });
      addTearDown(sub.cancel);

      // 1. 标准文字提问：扣 1（100 -> 99）
      final r1 =
          await call(
                '/app/user/chat-gpt/send',
                account,
                body: {'sessionId': sessionId, 'content': '素描起形怎么练？'},
              )
              as Map<String, dynamic>;
      expect(r1['cost'], 1);
      expect(r1['balance'], 99);

      // 2. 深度思考 / 专业档提问：扣 3（99 -> 96）
      final r2 =
          await call(
                '/app/user/chat-gpt/send',
                account,
                body: {
                  'sessionId': sessionId,
                  'content': '明暗交界线怎么找？',
                  'isDeep': true,
                },
              )
              as Map<String, dynamic>;
      expect(r2['cost'], 3);
      expect(r2['balance'], 96);

      // 3. 看图提问（带图片附件）：扣 5（96 -> 91）
      final r3 =
          await call(
                '/app/user/chat-gpt/send',
                account,
                body: {
                  'sessionId': sessionId,
                  'content': '请看看这张静物',
                  'attachments': [
                    {
                      'name': 'sketch.jpg',
                      'url': 'asset:assets/demo/art/sketch-still-1.jpg',
                    },
                  ],
                },
              )
              as Map<String, dynamic>;
      expect(r3['cost'], 5);
      expect(r3['balance'], 91);

      // 4. 看图追问（同一会话之前带过图，本次无图）：扣 2（91 -> 89）
      final r4 =
          await call(
                '/app/user/chat-gpt/send',
                account,
                body: {'sessionId': sessionId, 'content': '暗部还要压重吗？'},
              )
              as Map<String, dynamic>;
      expect(r4['cost'], 2);
      expect(r4['balance'], 89);

      // 等待流式帧收尾，验证 10005 帧带 cost 与 balance。
      if (finalFrames.isEmpty) {
        await socket.events
            .firstWhere(
              (event) =>
                  event.type == ChatSocketEventType.full &&
                  event.payload['type'] == 10005,
            )
            .timeout(const Duration(seconds: 15));
      }
      expect(finalFrames, isNotEmpty);
      expect(finalFrames.last['cost'], isNotNull);
      expect(finalFrames.last['balance'], isNotNull);

      // 扣光剩余算力，验证余额不足时抛 402 且不写新消息。
      demoWalletSpend(account, cost: 88, title: '消耗测试'); // 剩 1 算力
      final msgBefore =
          (await call(
                    '/app/user/chat-gpt/msgList',
                    account,
                    body: {'sessionId': sessionId},
                  )
                  as List)
              .length;
      await expectLater(
        () => call(
          '/app/user/chat-gpt/send',
          account,
          body: {'sessionId': sessionId, 'content': '看图追问需要 2 算力'},
        ),
        throwsA(
          isA<DemoApiException>()
              .having((e) => e.code, 'code', 402)
              .having((e) => e.message, 'msg', '算力不足，请先充值'),
        ),
      );
      final msgAfter =
          (await call(
                    '/app/user/chat-gpt/msgList',
                    account,
                    body: {'sessionId': sessionId},
                  )
                  as List)
              .length;
      expect(msgAfter, msgBefore);
    });
  });

  group('ShellTopBar wallet pill and layout', () {
    testWidgets('fits 1180 and 1024 widths with long account name and keeps search >= 160', (
      tester,
    ) async {
      final repo = _FakeWalletRepository();
      for (final (viewport, topBarWidth) in const [
        (Size(1180, 820), 970.0),
        (Size(1024, 768), 814.0),
      ]) {
        tester.view.physicalSize = viewport;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [walletRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: topBarWidth,
                    child: ShellTopBar(
                      state: _shellState(
                        nickname: '乌拉那拉·阿不都热依木·非常长的测试姓名',
                      ),
                      onNavigate: (_) {},
                      onLogout: () async {},
                      onMarkAllRead: () async {},
                      onLoadProvinces: () async =>
                          (provinces: const <String>[], error: null),
                      onUpdateProvince: (_) async => null,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$viewport');
        expect(find.byType(WalletTopBarPill), findsOneWidget);
        expect(find.text('充值'), findsOneWidget);
        expect(find.bySemanticsLabel('算力 128，点击充值'), findsOneWidget);

        final searchRect = tester.getRect(find.byType(AppTextField).first);
        expect(searchRect.width, greaterThanOrEqualTo(160), reason: '$viewport');
      }
      tester.view.reset();
    });

    testWidgets('shows -- while loading or failed, and only digits when top bar < 560', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1180, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final repo = _FakeWalletRepository()
        ..overviewResponse = ApiResponse.failure('网络异常');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [walletRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 520,
                  child: ShellTopBar(
                    state: _shellState(),
                    onNavigate: (_) {},
                    onLogout: () async {},
                    onMarkAllRead: () async {},
                    onLoadProvinces: () async =>
                        (provinces: const <String>[], error: null),
                    onUpdateProvince: (_) async => null,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('--'), findsOneWidget);
      expect(find.text('充值'), findsNothing);
      expect(find.bySemanticsLabel('算力 --，点击充值'), findsOneWidget);
    });
  });

  group('WalletDialog states and interactions', () {
    testWidgets('renders loading skeleton, error retry, empty ledger and normal redeem flow', (
      tester,
    ) async {
      final repo = _FakeWalletRepository();
      final blocker = Completer<ApiResponse>();
      repo.overviewBlocker = blocker;

      await _pumpWalletHost(tester, repo);
      await tester.tap(find.text('打开钱包'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('我的算力'), findsOneWidget);
      expect(find.byType(AppSkeleton), findsWidgets);
      // 还没取到余额时卡片上是占位，不是 0。
      expect(find.text('--'), findsOneWidget);

      // 首次加载失败 -> 错误态与重试。
      blocker.complete(ApiResponse.failure('连接超时'));
      await tester.pumpAndSettle();
      expect(find.text('算力信息加载失败'), findsOneWidget);
      expect(find.text('连接超时'), findsOneWidget);

      // 重试后返回空流水状态。
      repo.overviewBlocker = null;
      repo.overviewResponse = const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'balance': 0,
          'prices': [
            {
              'key': 'ai_text',
              'title': '小美提问 · 标准',
              'desc': '文字提问',
              'cost': 1,
            },
          ],
          'notes': ['语音转文字不扣算力'],
          'recent': <Object>[],
        },
      );
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();

      expect(find.text('当前算力'), findsOneWidget);
      expect(find.text('还没有记录'), findsOneWidget);
      expect(find.text('消耗说明'), findsOneWidget);
      expect(find.text('1 算力 / 次'), findsOneWidget);
      // 算力是 0：问一次要 1 算力的也不够，写明原因，不写还能问几次。
      expect(find.text('算力不够'), findsOneWidget);
      expect(find.textContaining('可问'), findsNothing);

      // 输入为空时兑换按钮不可点；输入小写自动转大写并可兑换。
      final redeemButton = tester.widget<AppButton>(
        find.widgetWithText(AppButton, '兑换'),
      );
      expect(redeemButton.enabled, isFalse);

      repo.onRedeem = (code) {
        expect(code, 'DEMO-2026-MEIY-UJ88');
        return const ApiResponse(
          code: 0,
          msg: 'ok',
          data: <String, dynamic>{
            'granted': 100,
            'balance': 100,
            'prices': [
              {
                'key': 'ai_text',
                'title': '小美提问 · 标准',
                'desc': '文字提问',
                'cost': 1,
              },
            ],
            'notes': ['语音转文字不扣算力'],
            'recent': [
              {
                'id': 'r-1',
                'delta': 100,
                'balance': 100,
                'kind': 'redeem',
                'title': '兑换码充值',
                'createTime': '2026-11-30 15:00:00',
              },
            ],
          },
        );
      };

      await tester.enterText(find.byType(AppTextField), 'demo-2026-meiy-uj88');
      await tester.pump();
      expect(find.text('DEMO-2026-MEIY-UJ88'), findsOneWidget);

      await tester.tap(find.widgetWithText(AppButton, '兑换'));
      await tester.pump();
      // 结果写在输入框下面，余额旁边标出刚到账的数，输入框清空等下一个兑换码。
      expect(find.text('兑换成功，到账 100 算力'), findsOneWidget);
      expect(find.text('+100 刚到账'), findsOneWidget);
      expect(find.text('兑换码充值'), findsOneWidget);
      expect(find.text('+100'), findsOneWidget);
      expect(
        tester.widget<AppTextField>(find.byType(AppTextField)).controller!.text,
        isEmpty,
      );
      expect(
        tester.widget<WalletBalanceCard>(find.byType(WalletBalanceCard)).balance,
        100,
      );
      // 到账以后数字卡跟着变：现在够问，并写出还能问几次。
      expect(find.text('算力不够'), findsNothing);
      expect(find.text('可问 100 次'), findsOneWidget);

      // 开始填下一个兑换码时，上一次的结果收起，换回兑换码的来源说明。
      await tester.enterText(find.byType(AppTextField), 'a');
      await tester.pump();
      expect(find.text('兑换成功，到账 100 算力'), findsNothing);
      expect(find.text('兑换码由画室或美育集客服发放'), findsOneWidget);
      expect(find.text('+100 刚到账'), findsOneWidget);

      // 校验弹窗文案无违规词。
      final forbidden = RegExp(r'[元￥]|免费|最好|最佳|最大|唯一|第一|保证');
      for (final widget in tester.widgetList<Text>(find.byType(Text))) {
        final content = widget.data ?? widget.textSpan?.toPlainText() ?? '';
        expect(forbidden.hasMatch(content), isFalse, reason: content);
      }
    });

    testWidgets('算力不够问的提问写明「算力不够」，够问的不写', (tester) async {
      final repo = _FakeWalletRepository()
        ..overviewResponse = const ApiResponse(
          code: 0,
          msg: 'ok',
          data: <String, dynamic>{
            'balance': 2,
            'prices': [
              {'key': 'ai_text', 'title': '小美提问 · 标准', 'desc': '文字提问', 'cost': 1},
              {'key': 'ai_pro', 'title': '小美提问 · 专业', 'desc': '带深度思考', 'cost': 3},
              {'key': 'ai_vision', 'title': '看图提问', 'desc': '发图片让小美讲评', 'cost': 5},
              {'key': 'ai_vision_followup', 'title': '看图追问', 'desc': '同一张图接着问', 'cost': 2},
            ],
            'notes': <String>[],
            'recent': <Object>[],
          },
        );
      await _pumpWalletHost(tester, repo);
      await tester.tap(find.text('打开钱包'));
      await tester.pumpAndSettle();

      // 余额 2：标准（1）和看图追问（2）够，专业（3）和看图提问（5）不够。
      expect(find.text('算力不够'), findsNWidgets(2));
      expect(find.text('可问 2 次'), findsOneWidget);
      expect(find.text('可问 1 次'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('记录分页：点「查看更多」接着取下一页，全部显示后写明条数', (tester) async {
      Map<String, dynamic> row(int i) => <String, dynamic>{
        'id': 'e-$i',
        'delta': -1,
        'balance': 100 - i,
        'kind': 'spend',
        'title': '小美提问 · 标准',
        'createTime': '2026-11-30 10:${i.toString().padLeft(2, '0')}:00',
      };
      ApiResponse page(int current, List<int> ids) => ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'records': [for (final i in ids) row(i)],
          'total': 3,
          'current': current,
          'size': 2,
        },
      );
      final repo = _FakeWalletRepository()
        ..overviewResponse = ApiResponse(
          code: 0,
          msg: 'ok',
          data: <String, dynamic>{
            'balance': 97,
            'prices': const <Object>[],
            'notes': const <String>[],
            'recent': [row(1), row(2)],
          },
        )
        ..ledgerPages[1] = page(1, [1, 2])
        ..ledgerPages[2] = page(2, [3]);
      await _pumpWalletHost(
        tester,
        repo,
        overrides: [
          walletControllerProvider.overrideWith(
            (ref) => WalletController(repo, autoLoad: true, pageSize: 2),
          ),
        ],
      );
      // 和应用里一样：顶栏先把概览取回来，之后才打开钱包。
      ProviderScope.containerOf(
        tester.element(find.text('打开钱包')),
      ).read(walletControllerProvider);
      await tester.pump();
      await tester.tap(find.text('打开钱包'));
      await tester.pumpAndSettle();

      expect(find.text('共 3 条'), findsOneWidget);
      expect(find.text('小美提问 · 标准'), findsNWidgets(2));
      // 行里的时间写成「哪天 几点」，不再是一长串时间戳。
      expect(find.text('2026-11-30 10:01:00'), findsNothing);

      await tester.tap(find.text('查看更多'));
      await tester.pumpAndSettle();
      expect(find.text('小美提问 · 标准'), findsNWidgets(3));
      expect(find.text('查看更多'), findsNothing);
      expect(find.text('已显示全部 3 条'), findsOneWidget);
    });

    testWidgets('「粘贴」把剪贴板里的兑换码填进输入框并转成大写；剪贴板是空的给出提示', (tester) async {
      String? clipboard = ' demo-2026-meiy-uj88\n';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData'
            ? (clipboard == null ? null : <String, dynamic>{'text': clipboard})
            : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _pumpWalletHost(tester, _FakeWalletRepository());
      await tester.tap(find.text('打开钱包'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('粘贴'));
      await tester.pumpAndSettle();
      expect(find.text('DEMO-2026-MEIY-UJ88'), findsOneWidget);
      // 填了以后「粘贴」换成清空。
      expect(find.text('粘贴'), findsNothing);
      await tester.tap(find.bySemanticsLabel('清空兑换码'));
      await tester.pump();
      expect(find.text('DEMO-2026-MEIY-UJ88'), findsNothing);

      clipboard = null;
      await tester.tap(find.text('粘贴'));
      await tester.pump();
      expect(find.text('剪贴板里没有可粘贴的兑换码'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('屏幕很窄或键盘弹出时版式不溢出', (tester) async {
      final repo = _FakeWalletRepository();
      // 窄屏：单栏，卡片在上。
      await _pumpWalletHost(tester, repo, size: const Size(600, 700));
      await tester.tap(find.text('打开钱包'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('当前算力'), findsOneWidget);
      expect(find.text('最近记录'), findsOneWidget);
      Navigator.of(tester.element(find.text('我的算力'))).pop();
      await tester.pumpAndSettle();

      // 1024×768 下键盘占去 420：右边只留兑换码，记录先收起。
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.viewInsets = const FakeViewPadding(bottom: 420);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.tap(find.text('打开钱包'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('兑换算力'), findsOneWidget);
      expect(find.text('最近记录'), findsNothing);
    });
  });

  group('wallet time text', () {
    final now = DateTime(2026, 12, 1, 20, 30);

    test('今天、昨天、今年和往年的写法', () {
      expect(walletTimeText('2026-12-01 17:58:08', now), '今天 17:58');
      expect(walletTimeText('2026-11-30 09:05:00', now), '昨天 09:05');
      expect(walletTimeText('2026-11-24 18:00:53', now), '11 月 24 日 18:00');
      expect(walletTimeText('2025-12-31 23:59:59', now), '2025 年 12 月 31 日 23:59');
      // 月初的「昨天」跨月。
      expect(
        walletTimeText('2026-11-30 08:00:00', DateTime(2026, 12, 1, 0, 10)),
        '昨天 08:00',
      );
    });

    test('读不出来的时间照原样显示', () {
      expect(walletTimeText(' 刚刚 ', now), '刚刚');
      expect(walletTimeText('', now), '');
      expect(parseWalletTime('not a time'), isNull);
    });
  });

  group('AI chat wallet integration', () {
    test('updates wallet balance from send response and 10005 frame, ignores missing fields', () async {
      final walletRepo = _FakeWalletRepository();
      final aiRepo = _FakeAiChatRepository()
        ..sendResponse = const ApiResponse(
          code: 0,
          msg: 'ok',
          data: <String, dynamic>{
            'sessionId': 's-1',
            'msgId': 'm-1',
            'replyId': 'r-1',
            'cost': 3,
            'balance': 125,
          },
        );
      final dispatcher = AiChatSocketDispatcher();

      final container = ProviderContainer(
        overrides: [
          walletRepositoryProvider.overrideWithValue(walletRepo),
          aiChatRepositoryProvider.overrideWithValue(aiRepo),
          aiChatSocketDispatcherProvider.overrideWithValue(dispatcher),
        ],
      );
      addTearDown(container.dispose);

      container.read(walletControllerProvider);
      final aiController = container.read(aiChatControllerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(walletControllerProvider).balance, 128);

      // send 返回 balance=125，钱包同步变为 125。
      final err = await aiController.sendMessage('测试专业提问');
      expect(err, isNull);
      expect(container.read(walletControllerProvider).balance, 125);

      // 10005 帧失败退回 balance=128，钱包同步恢复为 128。
      dispatcher.dispatch(
        const ChatSocketEvent(
          type: ChatSocketEventType.full,
          payload: <String, dynamic>{
            'type': 10005,
            'sessionId': 's-1',
            'replyId': 'r-1',
            'content': '回复没有生成成功，请稍后再试',
            'cost': 0,
            'balance': 128,
          },
        ),
      );
      expect(container.read(walletControllerProvider).balance, 128);

      // 老版本后端缺失 cost/balance 字段时不报错、不改余额。
      aiRepo.sendResponse = const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{'sessionId': 's-1'},
      );
      expect(await aiController.sendMessage('兼容老后端'), isNull);
      dispatcher.dispatch(
        const ChatSocketEvent(
          type: ChatSocketEventType.full,
          payload: <String, dynamic>{
            'type': 10005,
            'sessionId': 's-1',
            'replyId': 'r-2',
            'content': '正常回答',
          },
        ),
      );
      expect(container.read(walletControllerProvider).balance, 128);
    });

    testWidgets('402 insufficient balance drops the question, opens the wallet with the reason, and offers to continue after redeeming', (
      tester,
    ) async {
      registerDemoFixtures();
      tester.view.physicalSize = const Size(1180, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'token': DemoAccounts.student.token,
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = AppStorage(prefs);
      final walletRepo = _FakeWalletRepository()
        ..overviewResponse = const ApiResponse(
          code: 0,
          msg: 'ok',
          data: <String, dynamic>{
            'balance': 0,
            'prices': <Object>[],
            'notes': <String>[],
            'recent': <Object>[],
          },
        );
      final aiRepo = _FakeAiChatRepository();
      final dispatcher = AiChatSocketDispatcher();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appStorageProvider.overrideWithValue(storage),
            walletRepositoryProvider.overrideWithValue(walletRepo),
            aiChatRepositoryProvider.overrideWithValue(aiRepo),
            aiChatSocketDispatcherProvider.overrideWithValue(dispatcher),
          ],
          child: const MaterialApp(
            home: Scaffold(body: AiChatPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 点击页面上的快捷提问或输入问题并发送。
      await tester.enterText(find.byType(AppTextField).first, '素描构图怎么摆？');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('发送'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));

      // 直接打开「我的算力」并在顶部说明原因，不再先过一个确认框；不登出。
      expect(find.text('我的算力'), findsOneWidget);
      expect(
        find.text('算力不足，请先充值。问题还留在输入框里，兑换后可以接着问。'),
        findsOneWidget,
      );
      expect(find.text('去钱包'), findsNothing);
      expect(find.text('继续提问'), findsNothing);

      // 不留下半条消息：这一问撤掉，为它新建的空会话也删掉，问题回到输入框。
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AiChatPage)),
      );
      final chatState = container.read(aiChatControllerProvider);
      expect(chatState.messages, isEmpty);
      expect(chatState.activeSessionId, isNull);
      expect(chatState.isNewConversation, isTrue);
      expect(chatState.sending, isFalse);
      expect(aiRepo.deletedSessions, ['s-1']);
      final input = tester.widget<AppTextField>(find.byType(AppTextField).first);
      expect(input.controller!.text, '素描构图怎么摆？');

      // 在同一个弹窗里兑换：到账后顶部换成结果和「继续提问」，输入框下面不重复。
      walletRepo.onRedeem = (code) => const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{
          'granted': 100,
          'balance': 100,
          'prices': <Object>[],
          'notes': <String>[],
          'recent': <Object>[],
        },
      );
      await tester.enterText(
        find.descendant(
          of: find.byType(WalletCodeField),
          matching: find.byType(EditableText),
        ),
        'demo-2026-meiy-uj88',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(AppButton, '兑换'));
      await tester.pumpAndSettle();
      expect(find.text('兑换成功，到账 100 算力，问题还在输入框里。'), findsOneWidget);
      expect(find.text('兑换成功，到账 100 算力'), findsNothing);
      expect(find.textContaining('算力不足'), findsNothing);
      expect(container.read(walletControllerProvider).balance, 100);

      // 「继续提问」关掉弹窗，问题还在输入框里等着发送。
      await tester.tap(find.text('继续提问'));
      await tester.pumpAndSettle();
      expect(find.text('我的算力'), findsNothing);
      expect(
        tester
            .widget<AppTextField>(find.byType(AppTextField).first)
            .controller!
            .text,
        '素描构图怎么摆？',
      );
    });

    test('402 on an existing session keeps earlier messages and drops only the new question', () async {
      final aiRepo = _FakeAiChatRepository();
      final container = ProviderContainer(
        overrides: [
          walletRepositoryProvider.overrideWithValue(_FakeWalletRepository()),
          aiChatRepositoryProvider.overrideWithValue(aiRepo),
          aiChatSocketDispatcherProvider.overrideWithValue(
            AiChatSocketDispatcher(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(aiChatControllerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      final session = container.read(aiChatControllerProvider).sessions.single;
      await controller.selectSession(session.id);

      final error = await controller.sendMessage('色彩发灰怎么调？');
      expect(error, '算力不足，请先充值');
      expect(controller.consumeInsufficientBalanceError(), isTrue);
      final state = container.read(aiChatControllerProvider);
      expect(state.activeSessionId, 's-1');
      expect(state.messages, isEmpty);
      expect(state.sessions.map((s) => s.id), ['s-1']);
      expect(aiRepo.deletedSessions, isEmpty);
    });
  });
}
