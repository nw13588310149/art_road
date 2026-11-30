import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:the_road_of_art_flutter/core/widgets/image_viewer_page.dart';

/// 看原图：iPad 横屏 1180×820、dpr 2，打开一张 6000×4500 的扫描件。
const _viewport = ui.Size(1180, 820);
const _dpr = 2.0;

Future<ui.Image> _decode(WidgetTester tester, ImageProvider provider) async {
  return (await tester.runAsync(() {
    final completer = Completer<ui.Image>();
    provider
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener((info, _) {
            if (!completer.isCompleted) {
              completer.complete(info.image);
            }
          }, onError: completer.completeError),
        );
    return completer.future;
  }))!;
}

String _mb(ui.Image image) =>
    (image.width * image.height * 4 / 1024 / 1024).toStringAsFixed(1);

void main() {
  test('解码长边按屏幕长边 × dpr × 1.5，最多 4096', () {
    expect(imageViewerDecodeExtent(_viewport, _dpr), 3540);
    expect(imageViewerDecodeExtent(const ui.Size(1366, 1024), 2), 4096);
    expect(imageViewerDecodeExtent(const ui.Size(800, 600), 1), 1200);
  });

  testWidgets('超大原图只解码到限定长边，宽高比不变；小图不放大', (tester) async {
    final source = img.Image(width: 6000, height: 4500);
    img.fill(source, color: img.ColorRgb8(200, 190, 170));
    final big = Uint8List.fromList(img.encodeJpg(source, quality: 50));
    final extent = imageViewerDecodeExtent(_viewport, _dpr);

    final full = await _decode(tester, MemoryImage(big));
    final viewer = await _decode(
      tester,
      imageViewerProvider(
        'data:image/jpeg;base64,${_base64(big)}',
        maxExtent: extent,
      ),
    );
    // ignore: avoid_print
    print(
      '[perf] 6000×4500 看原图：整张解码 ${full.width}×${full.height} '
      '${_mb(full)} MB；限长边后 ${viewer.width}×${viewer.height} ${_mb(viewer)} MB',
    );
    expect(viewer.width, extent);
    expect(viewer.height, (extent * 3 / 4).floor());

    final small = img.Image(width: 1200, height: 900);
    final smallBytes = Uint8List.fromList(img.encodeJpg(small, quality: 50));
    final kept = await _decode(
      tester,
      imageViewerProvider(
        'data:image/jpeg;base64,${_base64(smallBytes)}',
        maxExtent: extent,
      ),
    );
    expect(kept.width, 1200);
    expect(kept.height, 900);
  });
}

String _base64(Uint8List bytes) => base64Encode(bytes);
