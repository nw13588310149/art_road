import 'package:flutter/gestures.dart';

/// 看图页里「拖画面上的标记」的手势。
///
/// 手指按下时先问 [onStart]：按在标记上（返回 true）就立刻赢下这次手势，画面的缩放、平移、
/// 翻页、单击和长按都不再响应，手指的位置交给 [onUpdate]，抬起时调 [onEnd]；没按在标记上
/// 就不参与，其余手势照常。拖着的时候再放上来的手指也一并接住，画面不会跟着动。
class ImageViewerMarkDragRecognizer extends OneSequenceGestureRecognizer {
  ImageViewerMarkDragRecognizer({super.debugOwner});

  /// 参数是屏幕上的位置。
  bool Function(Offset position)? onStart;
  void Function(Offset position)? onUpdate;
  void Function()? onEnd;

  int? _pointer;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_pointer != null) {
      // 已经在拖灭点：后来的手指也接住，画面不会跟着缩放、平移。
      startTrackingPointer(event.pointer, event.transform);
      resolvePointer(event.pointer, GestureDisposition.accepted);
      return;
    }
    if (!(onStart?.call(event.position) ?? false)) {
      // 没按在灭点上：立刻退出竞技场，缩放、平移、翻页才能照常。
      resolve(GestureDisposition.rejected);
      return;
    }
    _pointer = event.pointer;
    startTrackingPointer(event.pointer, event.transform);
    resolve(GestureDisposition.accepted);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent) {
      if (event.pointer == _pointer) {
        onUpdate?.call(event.position);
      }
    } else if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
      _finish(event.pointer);
    }
  }

  @override
  void rejectGesture(int pointer) {
    stopTrackingPointer(pointer);
    _finish(pointer);
  }

  void _finish(int pointer) {
    if (pointer == _pointer) {
      _pointer = null;
      onEnd?.call();
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'image viewer mark drag';
}
