// 临时：把「我的算力」渲染不到的几种状态（加载、出错、空记录、窄屏、键盘弹出）导出成图。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/theme/app_theme.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/wallet/data/wallet_repository.dart';
import 'package:the_road_of_art_flutter/features/wallet/ui/wallet_dialog.dart';

class _Repo extends WalletRepository {
  _Repo(this.overview) : super.unavailable();

  final Future<ApiResponse> Function() overview;

  @override
  bool get isAvailable => true;
  @override
  Future<ApiResponse> getOverview() => overview();
  @override
  Future<ApiResponse> getLedger({int current = 1, int size = 20}) async =>
      const ApiResponse(
        code: 0,
        msg: 'ok',
        data: <String, dynamic>{'records': <Object>[], 'total': 0},
      );
}

const _prices = [
  {'key': 'ai_text', 'title': '小美提问 · 标准', 'desc': '文字提问', 'cost': 1},
  {'key': 'ai_pro', 'title': '小美提问 · 专业', 'desc': '带深度思考', 'cost': 3},
  {'key': 'ai_vision', 'title': '看图提问', 'desc': '发图片让小美讲评', 'cost': 5},
  {'key': 'ai_vision_followup', 'title': '看图追问', 'desc': '同一张图接着问', 'cost': 2},
];
const _notes = ['语音转文字不扣算力', '回复没有生成成功时，扣掉的算力会自动退回'];

ApiResponse _ok(int balance, List<Map<String, dynamic>> recent) => ApiResponse(
  code: 0,
  msg: 'ok',
  data: <String, dynamic>{
    'balance': balance,
    'prices': _prices,
    'notes': _notes,
    'recent': recent,
  },
);

Future<void> _loadFonts() async {
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final entry in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(entry['family'] as String);
    for (final font in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
      final asset = Uri.decodeFull(font['asset'] as String);
      try {
        loader.addFont(Future<ByteData>.value(await rootBundle.load(asset)));
      } catch (_) {}
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  final never = Completer<ApiResponse>();
  final states = <String, (Size, double, Future<ApiResponse> Function())>{
    'loading': (const Size(1180, 820), 0, () => never.future),
    'error': (
      const Size(1180, 820),
      0,
      () async => ApiResponse.failure('连接超时'),
    ),
    'empty': (const Size(1180, 820), 0, () async => _ok(0, const [])),
    'narrow': (
      const Size(600, 1400),
      0,
      () async => _ok(128, [
        for (var i = 0; i < 3; i++)
          {
            'id': 'e-$i',
            'delta': i == 2 ? 100 : -3,
            'balance': 128 + i * 3,
            'kind': i == 2 ? 'gift' : 'spend',
            'title': i == 2 ? '新用户赠送' : '小美提问 · 专业',
            'createTime': '2026-11-2$i 10:00:00',
          },
      ]),
    ),
    'keyboard': (const Size(1024, 768), 420, () async => _ok(128, const [])),
  };

  for (final MapEntry(key: name, value: (size, inset, overview))
      in states.entries) {
    testWidgets(name, (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.view.viewInsets = FakeViewPadding(bottom: inset);
      addTearDown(tester.view.reset);
      final boundary = GlobalKey();
      debugDisableShadows = false;
      try {
        await tester.runAsync(() async {
          await tester.pumpWidget(
            RepaintBoundary(
              key: boundary,
              child: ProviderScope(
                overrides: [
                  walletRepositoryProvider.overrideWithValue(_Repo(overview)),
                ],
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.light,
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: TextScaler.noScaling),
                    child: DefaultTextHeightBehavior(
                      textHeightBehavior: const TextHeightBehavior(
                        applyHeightToFirstAscent: false,
                        applyHeightToLastDescent: false,
                      ),
                      child: child!,
                    ),
                  ),
                  home: Scaffold(
                    backgroundColor: AppColors.page,
                    resizeToAvoidBottomInset: false,
                    body: Builder(
                      builder: (context) => Center(
                        child: AppButton(
                          label: '打开钱包',
                          onTap: () => showWalletDialog(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.text('打开钱包'));
          for (var i = 0; i < 12; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 40));
            await tester.pump(const Duration(milliseconds: 60));
          }
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/qa/preview/wallet/states/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          final error = tester.takeException();
          // ignore: avoid_print
          print('$name: ${error ?? 'ok'}');
          await tester.pumpWidget(const SizedBox.shrink());
        });
      } finally {
        debugDisableShadows = true;
      }
    });
  }
}
