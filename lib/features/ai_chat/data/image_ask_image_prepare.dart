import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// 问图上传前的纯数据输入，便于放进 `compute` 并独立测试。
class ImageAskRawImage {
  const ImageAskRawImage({
    required this.width,
    required this.height,
    required this.rgba,
  });

  final int width;
  final int height;
  final Uint8List rgba;
}

/// 把 RGBA 图片等比限制到长边 1568，并编码为质量 85 的 JPEG。
Uint8List prepareImageAskJpeg(ImageAskRawImage input) {
  var image = img.Image.fromBytes(
    width: input.width,
    height: input.height,
    bytes: input.rgba.buffer,
    numChannels: 4,
  );
  const maxExtent = 1568;
  if (math.max(image.width, image.height) > maxExtent) {
    image = img.copyResize(
      image,
      width: image.width >= image.height ? maxExtent : null,
      height: image.height > image.width ? maxExtent : null,
      interpolation: img.Interpolation.average,
    );
  }
  return Uint8List.fromList(img.encodeJpg(image, quality: 85));
}
