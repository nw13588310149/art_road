import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_accounts.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_backend.dart';
import 'package:the_road_of_art_flutter/core/demo/demo_store.dart';
import 'package:the_road_of_art_flutter/core/demo/fixtures/demo_fixtures.dart';
import 'package:the_road_of_art_flutter/core/validation/real_name_rules.dart';

const _realName = '/app/user/realName';
// 公开的身份证号格式样例（校验位正确），只用于测试。
const _validId = '11010519491231002X';

Future<dynamic> _call(
  String path,
  DemoAccount account, [
  Map<String, dynamic> body = const <String, dynamic>{},
]) async {
  final match = DemoBackend.platform.match('POST', path);
  expect(match, isNotNull, reason: '$path should be registered');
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

Future<bool> _verified(DemoAccount account) async {
  final info = await _call('/app/user/myInfo', account) as Map;
  return (info['user'] as Map)['realNameVerified'] as bool;
}

Matcher _apiError(int code, String message) => throwsA(
  isA<DemoApiException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', message),
);

void main() {
  group('本地校验', () {
    test('姓名 2 到 20 个字、不含数字', () {
      expect(realNameNameError(' 林小雨 '), isNull);
      expect(realNameNameError('林'), realNameNameMessage);
      expect(realNameNameError('林小雨2'), realNameNameMessage);
      expect(realNameNameError('字' * 21), realNameNameMessage);
    });

    test('身份证 18 位、出生日期真实、校验位正确，空格和小写 x 可以', () {
      expect(realNameIdCardError(_validId), isNull);
      expect(realNameIdCardError('110105 19491231 002x'), isNull);
      expect(realNameIdCardError('110105194912310021'), realNameIdCardMessage);
      expect(realNameIdCardError('11010519491331002X'), realNameIdCardMessage);
      expect(realNameIdCardError('1101051949123100'), realNameIdCardMessage);
      expect(normalizeIdCard('110105 19491231 002x'), _validId);
    });
  });

  group('演示接口', () {
    setUpAll(registerDemoFixtures);

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await DemoStore.init();
      await DemoStore.reset();
    });

    const student = DemoAccounts.student;

    test('学生开始未实名，填对后 myInfo 变为已实名并返回提示；重置后恢复', () async {
      expect(await _verified(student), isFalse);
      for (final staff in DemoAccounts.all.where((a) => a.role.isStaff)) {
        expect(await _verified(staff), isFalse, reason: staff.name);
      }

      final result =
          await _call(_realName, student, {
                'name': ' 林小雨 ',
                'idCard': '110105 19491231 002x',
              })
              as Map;
      expect(result['realNameVerified'], isTrue);
      expect(result['joined'], isTrue);
      expect(result['schoolName'], '示范画室');
      expect(result['tip'], '实名已完成，已加入示范画室');
      expect(await _verified(student), isTrue);

      await DemoStore.reset();
      expect(await _verified(student), isFalse);
    });

    test('教职 403；格式错误 400 不计次；姓名不符 400；10 分钟内第 6 次 429', () async {
      await expectLater(
        () => _call(_realName, DemoAccounts.teacher, {
          'name': '李静',
          'idCard': _validId,
        }),
        _apiError(403, '只有学生账号需要实名'),
      );
      for (var i = 0; i < 6; i++) {
        await expectLater(
          () => _call(_realName, student, {'name': '林', 'idCard': _validId}),
          _apiError(400, realNameNameMessage),
        );
        await expectLater(
          () => _call(_realName, student, {
            'name': '林小雨',
            'idCard': '110105194912310021',
          }),
          _apiError(400, realNameIdCardMessage),
        );
      }
      for (var i = 0; i < 5; i++) {
        await expectLater(
          () => _call(_realName, student, {'name': '林小语', 'idCard': _validId}),
          _apiError(400, '姓名与身份证号不匹配'),
        );
      }
      await expectLater(
        () => _call(_realName, student, {'name': '林小雨', 'idCard': _validId}),
        _apiError(429, '操作太频繁，请稍后再试'),
      );
      expect(await _verified(student), isFalse);

      // 演示数据里不留身份证号。
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        expect('${prefs.get(key)}'.contains('19491231'), isFalse, reason: key);
      }
    });
  });
}
