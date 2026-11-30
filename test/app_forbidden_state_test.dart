import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/api_failure.dart';
import 'package:the_road_of_art_flutter/core/network/api_response.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';

void main() {
  test('403 回包包成 ApiFailure 后判为无权限，文案保持接口提示', () {
    final failure = ApiFailure.from(
      const ApiResponse(code: 403, msg: '没有招生数据查看权限'),
    );
    expect(isForbiddenError(failure), isTrue);
    expect('$failure', '没有招生数据查看权限');
    expect(isForbiddenError(const ApiFailure('网络异常')), isFalse);
    expect(isForbiddenError('没有权限'), isFalse);
  });

  testWidgets('无权限状态说明原因、请联系管理员，不给重试', (tester) async {
    var backs = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AppForbiddenState(onBack: () => backs++)),
      ),
    );
    expect(find.text('暂无访问权限'), findsOneWidget);
    expect(find.textContaining('联系学校管理员'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
    await tester.tap(find.text('返回'));
    expect(backs, 1);
  });
}
