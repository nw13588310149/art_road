import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/features/video_tutorial/data/video_publisher_data.dart';

void main() {
  test('接口给了发布者就直接用', () {
    final info = videoPublisherFor('v1', name: ' 李静 ', avatarUrl: 'a.png');
    expect(info.nickname, '李静');
    expect(info.avatarUrl, 'a.png');
  });

  test('缺发布者时只有演示账号兜底一位老师，且同一视频稳定', () {
    final demo = videoPublisherFor('v1', demoFallback: true);
    expect(demo.nickname, isNotEmpty);
    expect(videoPublisherFor('v1', demoFallback: true).nickname, demo.nickname);

    final real = videoPublisherFor('v1');
    expect(real.nickname, isEmpty);
    expect(real.isEmpty, isTrue);
  });
}
