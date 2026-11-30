import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../network/media_url.dart';
import 'app_colors.dart';
import 'app_image_decode.dart';
import 'image_ask_marker.dart';

/// 图片：统一处理网络地址、后端相对路径、打包资源（`assets/...`）与演示数据引用
/// （`asset:assets/...`），加载中显示浅灰占位，失败显示占位图标，加载完成直接显示。
class AppImage extends StatelessWidget {
  const AppImage({
    required this.src,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.borderRadius,
    this.placeholder,
    this.error,
    super.key,
  });

  final String src;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final BorderRadius? borderRadius;

  /// 加载中与地址为空时显示；默认浅灰底。
  final Widget? placeholder;

  /// 加载失败时显示；默认浅灰底 + 裂图图标。
  final Widget? error;

  /// `asset:` 引用与 `assets/` 路径返回资源名，其余返回 null。
  static String? assetKeyOf(String src) {
    final value = src.trim();
    if (value.startsWith('asset:')) {
      return value.substring('asset:'.length);
    }
    if (value.startsWith('assets/')) {
      return value;
    }
    return null;
  }

  /// 和 [AppImage] 读同一个地址的图片来源（读尺寸、预加载用）；地址为空时返回 null。
  static ImageProvider? providerOf(String src) {
    final value = src.trim();
    if (value.isEmpty) {
      return null;
    }
    final assetKey = assetKeyOf(value);
    return assetKey != null
        ? AssetImage(assetKey)
        : CachedNetworkImageProvider(MediaUrl.resolve(value));
  }

  @override
  Widget build(BuildContext context) {
    final value = src.trim();
    Widget child;
    if (value.isEmpty) {
      child = placeholder ?? _fallback(Icons.image_outlined);
    } else {
      final provider = providerOf(value)!;
      final w = width;
      final h = height;
      if (w != null && h != null && w.isFinite && h.isFinite) {
        child = _image(context, provider, Size(w, h));
      } else {
        child = DecodeSizeBuilder(
          builder: (context, constraints) => _image(
            context,
            provider,
            Size(w ?? constraints.maxWidth, h ?? constraints.maxHeight),
          ),
        );
      }
    }
    if (borderRadius != null) {
      child = ClipRRect(borderRadius: borderRadius!, child: child);
    }
    if (value.isNotEmpty) {
      // 长按问图要用原图地址（屏幕上的可能是缩小过的缩略图）。
      child = ImageAskSource(src: value, child: child);
    }
    return SizedBox(width: width, height: height, child: child);
  }

  /// 只解码到显示框 × dpr 那么大（不放大）。
  Widget _image(BuildContext context, ImageProvider<Object> provider, Size box) {
    return Image(
      image: BoxDecodeImage.wrap(
        provider,
        box: box,
        devicePixelRatio: MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
        fit: fit,
      ),
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      frameBuilder: (context, image, frame, synchronous) =>
          frame == null && !synchronous ? _loading() : image,
      errorBuilder: (context, _, _) =>
          error ?? _fallback(Icons.broken_image_outlined),
    );
  }

  Widget _loading() => placeholder ?? _fallback(null);

  Widget _fallback(IconData? icon) {
    return Container(
      width: width,
      height: height,
      color: AppColors.surfaceSubtle,
      alignment: Alignment.center,
      child: icon == null
          ? null
          : Icon(icon, size: 24, color: AppColors.textPlaceholder),
    );
  }
}
