// 网页版图片：不回跨域头的文件域名改成页面同源路径，交给 tool/serve_web.py 转发。
import 'package:flutter_test/flutter_test.dart';
import 'package:the_road_of_art_flutter/core/network/media_url.dart';

void main() {
  final page = Uri.parse('http://127.0.0.1:8787/#/artworks');

  test('art-api /files goes to the page origin', () {
    expect(
      MediaUrl.webSameOriginUrl(
        'https://art-api.yyzl0931.com/files/2026/12/a%20b.png?x-oss=1',
        page,
      ),
      'http://127.0.0.1:8787/files/2026/12/a%20b.png?x-oss=1',
    );
  });

  test('exam-cdn goes under /exam-cdn on the page origin', () {
    expect(
      MediaUrl.webSameOriginUrl(
        'https://exam-cdn.yyzl0931.com/paper/21/1001.jpg',
        page,
      ),
      'http://127.0.0.1:8787/exam-cdn/paper/21/1001.jpg',
    );
    expect(
      MediaUrl.webSameOriginUrl(
        'https://exam-cdn.yyzl0931.com/p.jpg',
        Uri.parse('https://preview.example.com/'),
      ),
      'https://preview.example.com/exam-cdn/p.jpg',
    );
  });

  test('other addresses are left alone', () {
    for (final url in const [
      'https://art-api.yyzl0931.com/app/user/myInfo',
      'http://art-api.yyzl0931.com/files/a.png',
      'https://art-api.yyzl0931.com:8443/files/a.png',
      'https://img.yyzl0931.com/files/a.png',
      'https://exam-cdn.yyzl0931.com.evil.com/a.png',
      'https://exam-cdn.yyzl0931.com/',
      'blob:http://127.0.0.1:8787/123',
      'data:image/png;base64,AAAA',
    ]) {
      expect(MediaUrl.webSameOriginUrl(url, page), url, reason: url);
    }
  });

  test('native builds resolve absolute URLs unchanged', () {
    const url = 'https://exam-cdn.yyzl0931.com/paper/21/1001.jpg';
    expect(MediaUrl.resolve(url), url);
  });
}
