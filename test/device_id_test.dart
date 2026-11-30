import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_road_of_art_flutter/core/storage/app_storage.dart';

void main() {
  test('设备号首次随机生成并持久化，退出登录后不变', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = await AppStorage.create();
    final id = storage.deviceId;
    expect(id, matches(RegExp(r'^[1-9]\d{19}$')));
    expect(storage.deviceId, id);

    await storage.saveToken('t');
    await storage.clearToken();
    expect(storage.deviceId, id);

    final reopened = await AppStorage.create();
    expect(reopened.deviceId, id);
  });

  test('不同设备首次生成的设备号不同', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final first = (await AppStorage.create()).deviceId;
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final second = (await AppStorage.create()).deviceId;
    expect(first, isNot(second));
  });
}
