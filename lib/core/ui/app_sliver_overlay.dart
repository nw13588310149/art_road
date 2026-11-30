import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// [AppSliverOverlay] 的两个位置。
enum AppSliverOverlaySlot { sliver, overlay }

/// 给一个 sliver 盖一层和它整段一样大的浮层，相当于 sliver 版的
/// `Stack(children: [box, Positioned.fill(child: overlay)])`。
///
/// 浮层的宽是可用宽度、高是 [sliver] 的整段滚动长度（惰性列表还没排到的部分按估算），
/// 跟着内容一起滚。浮层不接收点击，只用来显示加载遮罩这类东西。
/// 只支持纵向、自上而下的滚动。
class AppSliverOverlay
    extends SlottedMultiChildRenderObjectWidget<AppSliverOverlaySlot, RenderObject> {
  const AppSliverOverlay({required this.sliver, this.overlay, super.key});

  final Widget sliver;
  final Widget? overlay;

  @override
  Iterable<AppSliverOverlaySlot> get slots => AppSliverOverlaySlot.values;

  @override
  Widget? childForSlot(AppSliverOverlaySlot slot) => switch (slot) {
    AppSliverOverlaySlot.sliver => sliver,
    AppSliverOverlaySlot.overlay => overlay,
  };

  @override
  SlottedContainerRenderObjectMixin<AppSliverOverlaySlot, RenderObject>
  createRenderObject(BuildContext context) => _RenderSliverOverlay();
}

class _RenderSliverOverlay extends RenderSliver
    with SlottedContainerRenderObjectMixin<AppSliverOverlaySlot, RenderObject> {
  RenderSliver? get _sliver =>
      childForSlot(AppSliverOverlaySlot.sliver) as RenderSliver?;

  RenderBox? get _overlay => childForSlot(AppSliverOverlaySlot.overlay) as RenderBox?;

  @override
  void setupParentData(RenderObject child) {
    if (child is RenderSliver) {
      if (child.parentData is! SliverPhysicalParentData) {
        child.parentData = SliverPhysicalParentData();
      }
    } else if (child.parentData is! BoxParentData) {
      child.parentData = BoxParentData();
    }
  }

  @override
  void performLayout() {
    assert(constraints.axis == Axis.vertical);
    assert(constraints.growthDirection == GrowthDirection.forward);
    final sliver = _sliver;
    if (sliver == null) {
      geometry = SliverGeometry.zero;
      return;
    }
    sliver.layout(constraints, parentUsesSize: true);
    final childGeometry = geometry = sliver.geometry;
    _overlay?.layout(
      BoxConstraints.tightFor(
        width: constraints.crossAxisExtent,
        height: childGeometry!.scrollExtent,
      ),
    );
  }

  @override
  double childMainAxisPosition(RenderObject child) =>
      child == _overlay ? -constraints.scrollOffset : 0;

  @override
  double childCrossAxisPosition(RenderObject child) => 0;

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    if (child == _overlay) {
      transform.translateByDouble(0, -constraints.scrollOffset, 0, 1);
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!geometry!.visible) {
      return;
    }
    final sliver = _sliver;
    if (sliver != null) {
      context.paintChild(sliver, offset);
    }
    final overlay = _overlay;
    if (overlay != null) {
      context.paintChild(
        overlay,
        offset + Offset(0, -constraints.scrollOffset),
      );
    }
  }

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) {
    final sliver = _sliver;
    if (sliver == null || !sliver.geometry!.visible) {
      return false;
    }
    return sliver.hitTest(
      result,
      mainAxisPosition: mainAxisPosition,
      crossAxisPosition: crossAxisPosition,
    );
  }
}
