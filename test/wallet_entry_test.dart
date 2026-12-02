import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/platform_core_wallet.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/personal_center/data/personal_center_repository.dart';
import 'package:the_road_of_art_flutter/features/personal_center/ui/personal_center_page.dart';
import 'package:the_road_of_art_flutter/features/wallet/data/wallet_repository.dart';
import 'package:the_road_of_art_flutter/features/wallet/ui/widgets/wallet_redeem_section.dart';

class _PersonalRepo implements PersonalCenterRepository {
  @override
  Future<ApiResponse> getMyInfo() async => const ApiResponse(
    code: 0,
    msg: 'ok',
    data: <String, dynamic>{
      'user': <String, dynamic>{
        'id': '1880000000000000001',
        'nickname': '林小雨',
        'mobile': '13809310001',
        'role': 'student',
        'realNameVerified': true,
        'wallet': '0.00',
        'points': 36,
      },
    },
  );

  @override
  Future<ApiResponse> vipList() async =>
      const ApiResponse(code: 0, msg: 'ok', data: <Object>[]);

  @override
  Future<ApiResponse> uploadFile({
    required Uint8List bytes,
    required String filename,
  }) => throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WalletRepo extends WalletRepository {
  _WalletRepo() : super.unavailable();

  ApiResponse redeemResponse = ApiResponse.failure(
    '操作太频繁，请稍后再试',
    code: 429,
  );
  final redeemed = <String>[];

  @override
  bool get isAvailable => true;

  @override
  Future<ApiResponse> getOverview() async => const ApiResponse(
    code: 0,
    msg: 'ok',
    data: <String, dynamic>{
      'balance': 128,
      'prices': <Object>[],
      'notes': <String>[],
      'recent': <Object>[],
    },
  );

  @override
  Future<ApiResponse> getLedger({int current = 1, int size = 20}) async =>
      const ApiResponse(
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

  @override
  Future<ApiResponse> redeem(String code) async {
    redeemed.add(code);
    return redeemResponse;
  }
}

Future<_WalletRepo> _pumpPersonalCenter(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{
    'token': DemoAccounts.student.token,
  });
  final prefs = await SharedPreferences.getInstance();
  final wallet = _WalletRepo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        personalCenterRepositoryProvider.overrideWithValue(_PersonalRepo()),
        walletRepositoryProvider.overrideWithValue(wallet),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 950, height: 760, child: PersonalCenterPage()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return wallet;
}

void main() {
  testWidgets('个人中心「我的钱包」显示算力余额，点开是算力钱包', (tester) async {
    await _pumpPersonalCenter(tester);

    expect(find.text('我的钱包'), findsOneWidget);
    expect(find.text('128'), findsOneWidget);
    expect(find.text('0.00'), findsNothing);
    expect(find.bySemanticsLabel('我的钱包，算力 128，打开算力钱包'), findsOneWidget);

    await tester.tap(find.text('我的钱包'));
    await tester.pumpAndSettle();
    expect(find.text('我的算力'), findsOneWidget);
    expect(find.text('当前算力'), findsOneWidget);
  });

  testWidgets('兑换码的 429 / 400 文案原样显示在输入框下', (tester) async {
    final wallet = await _pumpPersonalCenter(tester);
    await tester.tap(find.text('我的钱包'));
    await tester.pumpAndSettle();

    final field = find.descendant(
      of: find.byType(WalletCodeField),
      matching: find.byType(EditableText),
    );
    await tester.enterText(field, 'abcd-2345 efgh');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, '兑换'));
    await tester.pumpAndSettle();
    expect(find.text('操作太频繁，请稍后再试'), findsOneWidget);
    expect(wallet.redeemed.single, 'ABCD-2345 EFGH');

    wallet.redeemResponse = ApiResponse.failure('兑换码无效或已被使用', code: 400);
    await tester.enterText(field, 'abcd2345');
    await tester.pump();
    await tester.tap(find.widgetWithText(AppButton, '兑换'));
    await tester.pumpAndSettle();
    expect(find.text('兑换码无效或已被使用'), findsOneWidget);
    expect(find.text('操作太频繁，请稍后再试'), findsNothing);
  });

  group('演示兑换码', () {
    late DemoRouter platform;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await DemoStore.init();
      await DemoStore.reset();
      platform = DemoRouter('wallet-entry-test');
      registerWalletFixtures(platform);
    });

    Object? redeem(String code, {DemoAccount account = DemoAccounts.student}) {
      final match = platform.match('POST', '/app/wallet/redeem')!;
      return match.handler(
        DemoRequest(
          method: 'POST',
          path: '/app/wallet/redeem',
          query: const <String, dynamic>{},
          body: <String, dynamic>{'code': code},
          headers: <String, dynamic>{'app-token': account.token},
          pathParams: match.params,
        ),
      );
    }

    Matcher fails(int code, String msg) => throwsA(
      isA<DemoApiException>()
          .having((e) => e.code, 'code', code)
          .having((e) => e.message, 'msg', msg),
    );

    test('空码回 400「请输入兑换码」，10 分钟内第 6 次回 429，重置后恢复', () async {
      expect(() => redeem('  - '), fails(400, '请输入兑换码'));
      for (var i = 0; i < 3; i++) {
        expect(() => redeem('WRONG-CODE'), fails(400, '兑换码无效或已被使用'));
      }
      final ok = redeem('demo-2026 meiy-uj88') as Map<String, dynamic>;
      expect(ok['granted'], demoWalletRedeemPoints);
      expect(() => redeem(demoWalletRedeemCode), fails(429, '操作太频繁，请稍后再试'));

      // 另一个账号不受影响。
      final teacher =
          redeem(demoWalletRedeemCode, account: DemoAccounts.teacher)
              as Map<String, dynamic>;
      expect(teacher['granted'], demoWalletRedeemPoints);

      await DemoStore.reset();
      final again = redeem(demoWalletRedeemCode) as Map<String, dynamic>;
      expect(again['granted'], demoWalletRedeemPoints);
    });
  });
}
