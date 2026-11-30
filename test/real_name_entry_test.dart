import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/providers/app_providers.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'package:the_road_of_art_flutter/features/personal_center/data/personal_center_repository.dart';
import 'package:the_road_of_art_flutter/features/personal_center/ui/personal_center_page.dart';

const _validId = '11010519491231002X';

class _FakeRepo implements PersonalCenterRepository {
  _FakeRepo({this.role = 'student'});

  final String role;
  bool verified = false;
  final submitted = <Map<String, String>>[];
  ApiResponse Function(String name, String idCard)? onRealName;

  @override
  Future<ApiResponse> getMyInfo() async => ApiResponse(
    code: 0,
    msg: 'ok',
    data: <String, dynamic>{
      'user': <String, dynamic>{
        'id': '1880000000000000001',
        'nickname': '林小雨',
        'mobile': '13809310001',
        'role': role,
        'realNameVerified': verified,
      },
    },
  );

  @override
  Future<ApiResponse> vipList() async =>
      const ApiResponse(code: 0, msg: 'ok', data: <Object>[]);

  @override
  Future<ApiResponse> realName({
    required String name,
    required String idCard,
  }) async {
    submitted.add({'name': name, 'idCard': idCard});
    final custom = onRealName?.call(name, idCard);
    if (custom != null) return custom;
    verified = true;
    return const ApiResponse(
      code: 0,
      msg: 'ok',
      data: <String, dynamic>{
        'realNameVerified': true,
        'joined': true,
        'schoolId': '1',
        'schoolName': '示范画室',
        'tip': '实名已完成，已加入示范画室',
      },
    );
  }

  @override
  Future<ApiResponse> uploadFile({
    required Uint8List bytes,
    required String filename,
  }) => throw UnimplementedError();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(WidgetTester tester, _FakeRepo repo) async {
  tester.view.physicalSize = const Size(1180, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(AppStorage(prefs)),
        personalCenterRepositoryProvider.overrideWithValue(repo),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 950, height: 760, child: PersonalCenterPage()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// 表单里只有这两个输入框：姓名在前，身份证号在后。
Finder _field(String label) =>
    find.byType(EditableText).at(label == '真实姓名' ? 0 : 1);

String _text(WidgetTester tester, String label) =>
    tester.widget<EditableText>(_field(label)).controller.text;

void main() {
  testWidgets('未实名的学生看到入口；本地格式不对不发请求，认证成功后提示并显示已认证', (tester) async {
    final repo = _FakeRepo();
    await _pump(tester, repo);

    expect(find.text('实名认证'), findsOneWidget);
    expect(find.text('未认证'), findsOneWidget);

    await tester.tap(find.text('实名认证'));
    await tester.pumpAndSettle();
    expect(find.text('提交认证'), findsOneWidget);

    await tester.enterText(_field('真实姓名'), '林');
    await tester.enterText(_field('身份证号'), '110105194912310021');
    await tester.tap(find.widgetWithText(AppButton, '提交认证'));
    await tester.pump();
    expect(find.text('请输入 2 到 20 个字的姓名'), findsOneWidget);
    expect(find.text('请输入有效的 18 位身份证号'), findsOneWidget);
    expect(repo.submitted, isEmpty);

    await tester.enterText(_field('真实姓名'), ' 林小雨 ');
    await tester.enterText(_field('身份证号'), '11010519491231002x');
    await tester.tap(find.widgetWithText(AppButton, '提交认证'));
    await tester.pumpAndSettle();

    expect(repo.submitted.single, {'name': '林小雨', 'idCard': _validId});
    expect(find.text('提交认证'), findsNothing);
    expect(find.text('实名已完成，已加入示范画室'), findsOneWidget);
    expect(find.text('已认证'), findsOneWidget);
    expect(find.text('未认证'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('接口 429 / 503 原样提示，表单留着，身份证号已清空', (tester) async {
    final repo = _FakeRepo();
    var reply = ApiResponse.failure('操作太频繁，请稍后再试', code: 429);
    repo.onRealName = (name, idCard) => reply;
    await _pump(tester, repo);

    await tester.tap(find.text('实名认证'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('真实姓名'), '林小雨');
    await tester.enterText(_field('身份证号'), _validId);
    await tester.tap(find.widgetWithText(AppButton, '提交认证'));
    await tester.pumpAndSettle();

    expect(find.text('操作太频繁，请稍后再试'), findsOneWidget);
    expect(find.text('提交认证'), findsOneWidget);
    expect(_text(tester, '身份证号'), isEmpty);
    expect(_text(tester, '真实姓名'), '林小雨');
    await tester.pump(const Duration(seconds: 3));

    reply = ApiResponse.failure('阅卷系统暂时连不上，请稍后再试', code: 503);
    await tester.enterText(_field('身份证号'), _validId);
    await tester.tap(find.widgetWithText(AppButton, '提交认证'));
    await tester.pumpAndSettle();
    expect(find.text('阅卷系统暂时连不上，请稍后再试'), findsOneWidget);
    expect(_text(tester, '身份证号'), isEmpty);
    expect(find.text('未认证'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('已实名显示已认证且不可再点；老师没有实名入口', (tester) async {
    final verified = _FakeRepo()..verified = true;
    await _pump(tester, verified);
    expect(find.text('已认证'), findsOneWidget);
    await tester.tap(find.text('实名认证'));
    await tester.pumpAndSettle();
    expect(find.text('提交认证'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, _FakeRepo(role: 'teacher'));
    expect(find.text('实名认证'), findsNothing);
    expect(find.text('我的笔记'), findsOneWidget);
  });
}
