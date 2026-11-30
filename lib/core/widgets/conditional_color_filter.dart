import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 和 [ColorFiltered] 一样给子树套颜色滤镜，但 [colorFilter] 为 null 时直接画子树，
/// 不推 color filter 层，也不强制合成。
///
/// 滤镜开关切换时子树的 Element 和 State 不变，所以可以常驻在页面外层。
class ConditionalColorFilter extends SingleChildRenderObjectWidget {
  const ConditionalColorFilter({
    super.key,
    required this.colorFilter,
    super.child,
  });

  final ColorFilter? colorFilter;

  @override
  RenderConditionalColorFilter createRenderObject(BuildContext context) =>
      RenderConditionalColorFilter(colorFilter);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderConditionalColorFilter renderObject,
  ) {
    renderObject.colorFilter = colorFilter;
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(DiagnosticsProperty<ColorFilter?>('colorFilter', colorFilter));
  }
}

class RenderConditionalColorFilter extends RenderProxyBox {
  RenderConditionalColorFilter(this._colorFilter);

  ColorFilter? _colorFilter;
  ColorFilter? get colorFilter => _colorFilter;
  set colorFilter(ColorFilter? value) {
    if (value == _colorFilter) return;
    final toggled = (value == null) != (_colorFilter == null);
    _colorFilter = value;
    if (toggled) markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null && _colorFilter != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    final filter = _colorFilter;
    if (filter == null) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushColorFilter(
      offset,
      filter,
      super.paint,
      oldLayer: layer is ColorFilterLayer ? layer! as ColorFilterLayer : null,
    );
  }
}
