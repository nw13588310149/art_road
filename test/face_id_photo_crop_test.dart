// 证件照裁切：后台版本等当前帧画完再进 compute，输出与同步裁切逐字节一致。
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:the_road_of_art_flutter/features/smart_campus/ui/face_capture/face_id_photo_crop.dart';
import 'package:the_road_of_art_flutter/features/smart_campus/ui/face_capture/face_id_photo_spec.dart';

Uint8List _portrait() {
  final image = img.Image(width: 600, height: 800);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      image.setPixelRgb(x, y, x * 255 ~/ 600, y * 255 ~/ 800, 128);
    }
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

void main() {
  testWidgets('background crop waits for the frame and matches the sync crop', (
    tester,
  ) async {
    final source = _portrait();
    const viewport = Size(800, 600);
    final frame = FaceIdPhotoSpec.frameRectInPreview(viewport);
    final transform = faceIdPhotoCoverTransform(
      imageSize: const Size(600, 800),
      viewportSize: viewport,
    );

    final expected = cropFaceIdPhotoFromViewport(
      sourceBytes: source,
      frameInViewport: frame,
      imageToViewport: transform,
    );
    expect(expected, isNotNull);

    Uint8List? result;
    var done = false;
    unawaited(
      cropFaceIdPhotoFromViewportInBackground(
        sourceBytes: source,
        frameInViewport: frame,
        imageToViewport: transform,
      ).then((bytes) {
        result = bytes;
        done = true;
      }),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(done, isFalse, reason: '要等当前帧结束才开始裁切');

    // 帧结束后裁切在后台 isolate 里跑：轮询真实时间，再 pump 把回包交给测试 zone。
    await tester.pump();
    for (var i = 0; i < 500 && !done; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(done, isTrue);
    expect(result, expected);
    final decoded = img.decodeJpg(result!)!;
    expect(decoded.width, FaceIdPhotoSpec.outputWidth);
    expect(decoded.height, FaceIdPhotoSpec.outputHeight);
  });
}
