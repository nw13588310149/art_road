import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:the_road_of_art_flutter/core/ui/ui.dart';

/// 素材中心 / 作品网格里那种缩略图：24 张演示画作（原图 1152×864 等），
/// 每格 200×150，dpr 2。统计解码后的位图字节数（宽 × 高 × 4）。
const _art = [
  'color-flower-1.jpg',
  'color-landscape-1.jpg',
  'color-still-1.jpg',
  'color-still-2.jpg',
  'color-still-3.jpg',
  'color-still-4.jpg',
  'color-still-5.jpg',
  'detail-color.jpg',
  'detail-sketch.jpg',
  'sketch-bust-1.jpg',
  'sketch-bust-2.jpg',
  'sketch-bust-3.jpg',
  'sketch-geometry-1.jpg',
  'sketch-portrait-1.jpg',
  'sketch-still-1.jpg',
  'sketch-still-2.jpg',
  'sketch-still-3.jpg',
  'speed-figure-1.jpg',
  'speed-figure-2.jpg',
  'speed-figure-3.jpg',
  'speed-figure-4.jpg',
  'speed-figure-5.jpg',
  'speed-group-1.jpg',
  'speed-scene-1.jpg',
];

const _tile = Size(200, 150);
const _dpr = 2.0;

List<ui.Image> _decoded(WidgetTester tester) => tester
    .widgetList<RawImage>(find.byType(RawImage))
    .map((raw) => raw.image)
    .whereType<ui.Image>()
    .toList();

Future<void> _waitDecoded(WidgetTester tester, int count) async {
  for (var i = 0; i < 100 && _decoded(tester).length < count; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

int _bytes(Iterable<ui.Image> images) =>
    images.fold(0, (sum, image) => sum + image.width * image.height * 4);

void main() {
  testWidgets('缩略图网格按格子尺寸 × dpr 解码，不整张原图解码', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1180, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(1180, 820), devicePixelRatio: _dpr),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SingleChildScrollView(
            child: Wrap(
              children: [
                for (final name in _art)
                  SizedBox(
                    width: _tile.width,
                    height: _tile.height,
                    child: AppImage(src: 'asset:assets/demo/art/$name'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await _waitDecoded(tester, _art.length);
    final images = _decoded(tester);
    expect(images, hasLength(_art.length));
    final bytes = _bytes(images);
    // ignore: avoid_print
    print(
      '[perf] 24 张缩略图解码 ${(bytes / 1024 / 1024).toStringAsFixed(1)} MB',
    );
    for (final image in images) {
      // cover：两边都不小于格子的物理像素，画面不糊。
      final scale = (image.width / (_tile.width * _dpr)) <
              (image.height / (_tile.height * _dpr))
          ? image.width / (_tile.width * _dpr)
          : image.height / (_tile.height * _dpr);
      expect(scale, greaterThanOrEqualTo(1));
      expect(image.width * image.height, lessThan(1152 * 864 / 2));
    }
    expect(bytes, lessThan(20 * 1024 * 1024));
  });

  testWidgets('超大原图在小框里解码到框的物理像素，宽高比不变', (tester) async {
    final source = img.Image(width: 4000, height: 3000);
    img.fill(source, color: img.ColorRgb8(180, 160, 140));
    final bytes = Uint8List.fromList(img.encodeJpg(source, quality: 60));
    final provider = BoxDecodeImage.wrap(
      MemoryImage(bytes),
      box: const Size(240, 240),
      devicePixelRatio: _dpr,
    );
    final decoded = (await tester.runAsync(() {
      final completer = Completer<ui.Image>();
      provider.resolve(ImageConfiguration.empty).addListener(
        ImageStreamListener((info, _) {
          if (!completer.isCompleted) {
            completer.complete(info.image);
          }
        }, onError: completer.completeError),
      );
      return completer.future;
    }))!;
    // ignore: avoid_print
    print(
      '[perf] 4000×3000 在 240×240 框（dpr 2）里解码为 '
      '${decoded.width}×${decoded.height}',
    );
    expect(decoded.height, 480);
    expect(decoded.width, 640);
  });

  test('目标尺寸按 fit 计算，不放大', () {
    ui.TargetImageSize size(int w, int h, BoxFit fit) =>
        BoxDecodeImage.targetSize(1000, 500, width: w, height: h, fit: fit);
    expect(size(200, 200, BoxFit.cover).width, 400);
    expect(size(200, 200, BoxFit.cover).height, 200);
    expect(size(200, 200, BoxFit.contain).width, 200);
    expect(size(200, 200, BoxFit.contain).height, 100);
    expect(size(2000, 2000, BoxFit.cover).width, isNull);
    expect(
      BoxDecodeImage.targetSize(1000, 500, height: 100).width,
      200,
    );
    expect(BoxDecodeImage.physicalExtent(double.infinity, 2), isNull);
    expect(BoxDecodeImage.physicalExtent(100, 2), 224);
  });
}