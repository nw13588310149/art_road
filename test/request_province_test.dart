import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/features/shell/state/request_province.dart';

void main() {
  test('用户设置了省份就用它', () {
    expect(resolveRequestProvince(' 北京 ', demo: false), '北京');
    expect(resolveRequestProvince('北京', demo: true), '北京');
  });

  test('未设置省份时只有演示账号落到「甘肃」', () {
    expect(resolveRequestProvince('', demo: true), demoDefaultProvince);
    expect(resolveRequestProvince('', demo: false), isEmpty);
    expect(provinceBody(''), isEmpty);
    expect(provinceBody('甘肃'), {'province': '甘肃'});
  });
}
