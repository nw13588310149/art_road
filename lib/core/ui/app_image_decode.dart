import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 按显示框解码的图片来源：原图比框大时，解码成刚好铺满框（按 [fit]）的物理像素，
/// 不放大、保持宽高比。框的宽高是物理像素，任一为 null 表示那一边不限制。
///
/// 和 [ResizeImage] 的区别：`cover` 要按图片自身宽高比决定以哪一边为准，
/// 只有解码时才知道原图尺寸，所以在 `getTargetSize` 里算。
@immutable
class BoxDecodeImage extends ImageProvider<BoxDecodeImageKey> {
  const BoxDecodeImage(
    this.imageProvider, {
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  }) : assert(width != null || height != null);

  /// 解码尺寸向上取到这个物理像素的整数倍，框大小有细微变化时仍命中同一份缓存。
  static const int sizeStep = 32;

  final ImageProvider<Object> imageProvider;
  final int? width;
  final int? height;
  final BoxFit fit;

  /// 按逻辑尺寸 [box]（可含无穷大）和 [devicePixelRatio] 包一层；
  /// 两边都不限制或 `BoxFit.none` 时原样返回 [provider]。
  static ImageProvider<Object> wrap(
    ImageProvider<Object> provider, {
    required Size box,
    required double devicePixelRatio,
    BoxFit fit = BoxFit.cover,
  }) {
    if (fit == BoxFit.none) {
      return provider;
    }
    final width = physicalExtent(box.width, devicePixelRatio);
    final height = physicalExtent(box.height, devicePixelRatio);
    if (width == null && height == null) {
      return provider;
    }
    return BoxDecodeImage(provider, width: width, height: height, fit: fit);
  }

  /// 逻辑长度换成取整后的物理像素；无穷大、非正数返回 null。
  static int? physicalExtent(double logical, double devicePixelRatio) {
    if (!logical.isFinite || logical <= 0) {
      return null;
    }
    final physical = (logical * devicePixelRatio).ceil();
    return ((physical + sizeStep - 1) ~/ sizeStep) * sizeStep;
  }

  /// 原图 [intrinsicWidth]×[intrinsicHeight] 在框里按 [fit] 显示时需要的解码尺寸。
  static ui.TargetImageSize targetSize(
    int intrinsicWidth,
    int intrinsicHeight, {
    int? width,
    int? height,
    BoxFit fit = BoxFit.cover,
  }) {
    final scaleW = width == null ? null : width / intrinsicWidth;
    final scaleH = height == null ? null : height / intrinsicHeight;
    double? scale;
    if (scaleW != null && scaleH != null) {
      scale = switch (fit) {
        BoxFit.contain || BoxFit.scaleDown => math.min(scaleW, scaleH),
        BoxFit.fitWidth => scaleW,
        BoxFit.fitHeight => scaleH,
        BoxFit.none => null,
        BoxFit.cover || BoxFit.fill => math.max(scaleW, scaleH),
      };
    } else {
      scale = fit == BoxFit.none ? null : (scaleW ?? scaleH);
    }
    if (scale == null || scale >= 1) {
      return const ui.TargetImageSize();
    }
    return ui.TargetImageSize(
      width: math.max(1, (intrinsicWidth * scale).ceil()),
      height: math.max(1, (intrinsicHeight * scale).ceil()),
    );
  }

  @override
  Future<BoxDecodeImageKey> obtainKey(ImageConfiguration configuration) {
    Completer<BoxDecodeImageKey>? completer;
    SynchronousFuture<BoxDecodeImageKey>? result;
    imageProvider.obtainKey(configuration).then((Object key) {
      final value = BoxDecodeImageKey._(key, width, height, fit);
      if (completer == null) {
        result = SynchronousFuture<BoxDecodeImageKey>(value);
      } else {
        completer.complete(value);
      }
    });
    if (result != null) {
      return result!;
    }
    completer = Completer<BoxDecodeImageKey>();
    return completer.future;
  }

  @override
  ImageStreamCompleter loadImage(
    BoxDecodeImageKey key,
    ImageDecoderCallback decode,
  ) {
    Future<ui.Codec> decodeSized(
      ui.ImmutableBuffer buffer, {
      ui.TargetImageSizeCallback? getTargetSize,
    }) {
      assert(
        getTargetSize == null,
        'BoxDecodeImage cannot wrap a provider that applies getTargetSize.',
      );
      return decode(
        buffer,
        getTargetSize: (intrinsicWidth, intrinsicHeight) => targetSize(
          intrinsicWidth,
          intrinsicHeight,
          width: width,
          height: height,
          fit: fit,
        ),
      );
    }

    final completer = imageProvider.loadImage(key._providerKey, decodeSized);
    if (!kReleaseMode) {
      completer.debugLabel =
          '${completer.debugLabel} - BoxDecode($width×$height ${fit.name})';
    }
    completer.addEphemeralErrorListener((Object exception, StackTrace? stack) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
    });
    return completer;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is BoxDecodeImage &&
        other.imageProvider == imageProvider &&
        other.width == width &&
        other.height == height &&
        other.fit == fit;
  }

  @override
  int get hashCode => Object.hash(imageProvider, width, height, fit);

  @override
  String toString() =>
      '${objectRuntimeType(this, 'BoxDecodeImage')}($imageProvider, $width×$height, ${fit.name})';
}

/// [BoxDecodeImage] 在图片缓存里的键。
@immutable
class BoxDecodeImageKey {
  const BoxDecodeImageKey._(this._providerKey, this._width, this._height, this._fit);

  final Object _providerKey;
  final int? _width;
  final int? _height;
  final BoxFit _fit;

  @override
  bool operator ==(Object other) =>
      other is BoxDecodeImageKey &&
      other._providerKey == _providerKey &&
      other._width == _width &&
      other._height == _height &&
      other._fit == _fit;

  @override
  int get hashCode => Object.hash(_providerKey, _width, _height, _fit);
}

/// 布局时拿到父级约束再构建子树，和 [LayoutBuilder] 一样；
/// 区别是允许出现在 `IntrinsicHeight` 这类固有尺寸测量里（按 0 回答），
/// 图片本身就没有可靠的固有尺寸（加载前为 0）。
class DecodeSizeBuilder extends ConstrainedLayoutBuilder<BoxConstraints> {
  const DecodeSizeBuilder({required super.builder, super.key});

  @override
  RenderAbstractLayoutBuilderMixin<BoxConstraints, RenderBox>
  createRenderObject(BuildContext context) => _RenderDecodeSizeBuilder();
}

class _RenderDecodeSizeBuilder extends RenderBox
    with
        RenderObjectWithChildMixin<RenderBox>,
        RenderObjectWithLayoutCallbackMixin,
        RenderAbstractLayoutBuilderMixin<BoxConstraints, RenderBox> {
  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.hasBoundedWidth && constraints.hasBoundedHeight
      ? constraints.biggest
      : constraints.smallest;

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => null;

  @override
  void performLayout() {
    final constraints = this.constraints;
    runLayoutCallback();
    if (child != null) {
      child!.layout(constraints, parentUsesSize: true);
      size = constraints.constrain(child!.size);
    } else {
      size = constraints.smallest;
    }
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      child?.getDistanceToActualBaseline(baseline) ??
      super.computeDistanceToActualBaseline(baseline);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      child?.hitTest(result, position: position) ?? false;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child != null) {
      context.paintChild(child!, offset);
    }
  }
}
