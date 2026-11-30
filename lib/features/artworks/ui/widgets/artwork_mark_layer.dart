import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import 'artwork_mark_voice_tag.dart';

/// 图上一处定点点评的编号点。
@immutable
class ArtworkMarkPin {
  const ArtworkMarkPin({
    required this.key,
    required this.position,
    required this.number,
    required this.semanticLabel,
    this.hasVoice = false,
    this.voiceSeconds = 0,
    this.voiceSource = '',
    this.voicePlayKey,
  });

  final String key;

  /// 按图片宽高归一化的位置（0–1）。
  final Offset position;
  final int number;
  final String semanticLabel;

  /// 这一处有语音：编号旁边带一个语音标签，写着多少秒。
  final bool hasVoice;
  final int voiceSeconds;

  /// 语音的路径或地址；有时点语音标签就在图上播放，不用去右栏找。
  final String voiceSource;

  /// 这段语音在页面共用播放器里的键；播放时标签变成倒计时。
  /// 不传时用 `mark:<key>`，和 `artworkMarkPlayKey` 一致。
  final String? voicePlayKey;
}

/// 作品图上的定点点评编号，放在 `ArtworkAnnotatedImage.overlay` 里，和图片
/// 一起缩放平移。编号点的大小不随缩放变化（传入 [zoom]）。
///
/// - [onTapPin]：点编号；
/// - [onMovePin]：传入时编号可以拖动，松手时回调新位置；
/// - [onTapBlank]：传入时点图上空白处回调那个位置（老师加一处点评）；
/// - [onHoldBlank]：传入时长按图上空白处回调那个位置（老师加一处，直接说话），
///   之后手指的移动和抬起走 [onHoldMove] / [onHoldEnd]。
class ArtworkMarkLayer extends StatefulWidget {
  const ArtworkMarkLayer({
    required this.pins,
    this.selectedKey,
    this.onTapPin,
    this.onMovePin,
    this.onTapBlank,
    this.onHoldBlank,
    this.onHoldMove,
    this.onHoldEnd,
    this.zoom,
    this.selectedLink,
    this.tapGroup,
    super.key,
  });

  final List<ArtworkMarkPin> pins;
  final String? selectedKey;
  final ValueChanged<String>? onTapPin;
  final void Function(String key, Offset position)? onMovePin;
  final ValueChanged<Offset>? onTapBlank;

  /// 长按空白处：[position] 是按图片宽高归一化的位置，[global] 是手指在整屏
  /// 上的位置。
  final void Function(Offset position, Offset global)? onHoldBlank;

  /// 长按之后手指相对按下位置的纵向位移（整屏坐标），向上为负。
  final ValueChanged<double>? onHoldMove;
  final VoidCallback? onHoldEnd;

  /// 图片所在的缩放变换；编号点按它的倍数反向缩放。
  final ValueListenable<Matrix4>? zoom;

  /// 选中的编号点挂在这个 [LayerLink] 上，浮层跟着它定位。
  final LayerLink? selectedLink;

  /// 编号点算作这个 [TapRegion] 组的一部分：点它们不会关掉同组的浮层。
  final Object? tapGroup;

  /// 编号点的点击区域；看得见的圆点更小。
  static const double hitExtent = 44;

  /// 编号右边留不下语音标签时（离画的右边不到这么远），标签放到左边。
  static const double voiceTagReach = 92;

  @override
  State<ArtworkMarkLayer> createState() => _ArtworkMarkLayerState();
}

class _ArtworkMarkLayerState extends State<ArtworkMarkLayer> {
  final _stackKey = GlobalKey();
  String? _dragKey;
  Offset _dragPosition = Offset.zero;
  Offset _grab = Offset.zero;

  RenderBox? get _box =>
      _stackKey.currentContext?.findRenderObject() as RenderBox?;

  static Offset _normalize(Offset local, Size size) => Offset(
    (local.dx / size.width).clamp(0.0, 1.0),
    (local.dy / size.height).clamp(0.0, 1.0),
  );

  void _startDrag(ArtworkMarkPin pin, DragStartDetails details) {
    final box = _box;
    if (box == null || !box.hasSize) {
      return;
    }
    final size = box.size;
    final center = Offset(
      pin.position.dx * size.width,
      pin.position.dy * size.height,
    );
    setState(() {
      _dragKey = pin.key;
      _dragPosition = pin.position;
      _grab = box.globalToLocal(details.globalPosition) - center;
    });
  }

  void _updateDrag(DragUpdateDetails details) {
    final box = _box;
    if (_dragKey == null || box == null || !box.hasSize) {
      return;
    }
    final local = box.globalToLocal(details.globalPosition) - _grab;
    setState(() => _dragPosition = _normalize(local, box.size));
  }

  void _endDrag() {
    final key = _dragKey;
    if (key == null) {
      return;
    }
    final position = _dragPosition;
    setState(() => _dragKey = null);
    widget.onMovePin?.call(key, position);
  }

  @override
  Widget build(BuildContext context) {
    final layer = _buildLayer(context);
    // 这里的长按用来按住说话加定点点评，不让长按问图抢手势；问图走工具栏的「问小美」。
    return widget.onHoldBlank == null ? layer : ImageAskOptOut(child: layer);
  }

  Widget _buildLayer(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final onTapBlank = widget.onTapBlank;
        final onHoldBlank = widget.onHoldBlank;
        Widget layer = Stack(
          key: _stackKey,
          clipBehavior: Clip.none,
          children: [
            if (onTapBlank != null || onHoldBlank != null)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: onTapBlank == null
                      ? null
                      : (details) =>
                            onTapBlank(_normalize(details.localPosition, size)),
                  onLongPressStart: onHoldBlank == null
                      ? null
                      : (details) => onHoldBlank(
                          _normalize(details.localPosition, size),
                          details.globalPosition,
                        ),
                  onLongPressMoveUpdate: onHoldBlank == null
                      ? null
                      : (details) => widget.onHoldMove?.call(
                          details.offsetFromOrigin.dy,
                        ),
                  onLongPressEnd: onHoldBlank == null
                      ? null
                      : (_) => widget.onHoldEnd?.call(),
                  onLongPressCancel: onHoldBlank == null
                      ? null
                      : () => widget.onHoldEnd?.call(),
                ),
              ),
            for (final pin in widget.pins) _buildPin(pin, size),
          ],
        );
        final group = widget.tapGroup;
        if (group != null) {
          layer = TapRegion(groupId: group, child: layer);
        }
        return layer;
      },
    );
  }

  Widget _buildPin(ArtworkMarkPin pin, Size size) {
    const half = ArtworkMarkLayer.hitExtent / 2;
    final dragging = pin.key == _dragKey;
    final position = dragging ? _dragPosition : pin.position;
    final selected = pin.key == widget.selectedKey || dragging;
    final onTapPin = widget.onTapPin;
    final movable = widget.onMovePin != null;
    // 有语音的一处：编号旁边接一个语音标签。点编号照常（选中、打开这一处），
    // 点标签直接播放；整块都能拖。靠近画的右边时标签放到左边，编号始终在标记
    // 的位置上。
    final tagged = pin.hasVoice;
    final flip =
        tagged &&
        size.width - position.dx * size.width < ArtworkMarkLayer.voiceTagReach;
    final dot = ExcludeSemantics(
      child: ArtworkMarkDot(number: pin.number, selected: selected),
    );
    Widget child = Semantics(
      container: true,
      button: onTapPin != null,
      selected: selected,
      label: pin.semanticLabel,
      onTap: onTapPin == null ? null : () => onTapPin(pin.key),
      child: MouseRegion(
        cursor: movable
            ? SystemMouseCursors.move
            : (onTapPin == null ? MouseCursor.defer : SystemMouseCursors.click),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onTap: onTapPin == null ? null : () => onTapPin(pin.key),
          onPanStart: movable ? (d) => _startDrag(pin, d) : null,
          onPanUpdate: movable ? _updateDrag : null,
          onPanEnd: movable ? (_) => _endDrag() : null,
          onPanCancel: movable ? _endDrag : null,
          child: tagged
              ? Stack(
                  alignment: flip
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        left: flip ? 0 : half,
                        right: flip ? half : 0,
                      ),
                      child: ArtworkMarkVoiceTag(
                        playKey: pin.voicePlayKey ?? 'mark:${pin.key}',
                        seconds: pin.voiceSeconds,
                        source: pin.voiceSource,
                        number: pin.number,
                        flip: flip,
                      ),
                    ),
                    SizedBox(
                      width: ArtworkMarkLayer.hitExtent,
                      height: ArtworkMarkLayer.hitExtent,
                      child: Center(child: dot),
                    ),
                  ],
                )
              : Center(child: dot),
        ),
      ),
    );
    final zoom = widget.zoom;
    if (zoom != null) {
      child = ValueListenableBuilder<Matrix4>(
        valueListenable: zoom,
        builder: (context, matrix, child) => Transform.scale(
          scale: 1 / matrix.getMaxScaleOnAxis().clamp(1.0, 10.0),
          // 绕编号的圆心缩放；带语音标签时圆心不在这一块的正中。
          alignment: !tagged
              ? Alignment.center
              : (flip ? Alignment.centerRight : Alignment.centerLeft),
          origin: !tagged ? null : Offset(flip ? -half : half, 0),
          child: child,
        ),
        child: child,
      );
    }
    final link = widget.selectedLink;
    if (link != null && pin.key == widget.selectedKey) {
      child = CompositedTransformTarget(link: link, child: child);
    }
    return Positioned(
      key: ValueKey<String>('mark-pin-${pin.key}'),
      left: flip ? null : position.dx * size.width - half,
      right: flip ? size.width - position.dx * size.width - half : null,
      top: position.dy * size.height - half,
      width: tagged ? null : ArtworkMarkLayer.hitExtent,
      height: ArtworkMarkLayer.hitExtent,
      child: child,
    );
  }
}

/// 编号圆点：墨色实底、白色细边、白字，浅色和深色的画上都看得清。选中时
/// 换成品牌紫并放大一圈（选中的是这一处点评本身）。列表里的编号也用它。
class ArtworkMarkDot extends StatelessWidget {
  const ArtworkMarkDot({
    required this.number,
    this.selected = false,
    this.size,
    super.key,
  });

  final int number;
  final bool selected;

  /// 不传时图上 24、选中 28。
  final double? size;

  @override
  Widget build(BuildContext context) {
    final extent = size ?? (selected ? 28.0 : 24.0);
    return Container(
      width: extent,
      height: extent,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? AppColors.brand : AppColors.ink,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.onBrand, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        '$number',
        maxLines: 1,
        softWrap: false,
        style: AppText.number(
          size: 12,
          color: AppColors.onBrand,
        ).copyWith(height: 1),
      ),
    );
  }
}
