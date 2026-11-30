import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/image_ask_marker.dart';

export '../ui/image_ask_marker.dart';

/// 这次问图是从哪里发起的；[wire] 随提问一起发给服务端。
enum ImageAskOrigin {
  /// 页面里长按一张图。
  page('page'),

  /// 全屏看图页（顶栏按钮或长按画面）。
  viewer('viewer'),

  /// 点评画布的工具栏按钮（那里的长按用来语音定点）。
  review('review');

  const ImageAskOrigin(this.wire);

  final String wire;
}

/// 「问小美」要看的一张图。
///
/// [src] 和 [snapshot] 至少有一个：知道原图地址时用 [src] 取清晰的原图，不知道时用
/// [snapshot]（屏幕上正在显示的那张解码图）。[snapshot] 归接收方所有，用完调用 [dispose]。
class ImageAskRequest {
  ImageAskRequest({
    this.src = '',
    this.snapshot,
    this.title = '',
    this.subject = '',
    this.origin = ImageAskOrigin.page,
    this.headers,
  });

  /// 原图地址，和 `AppImage.src` 同一套规则（网络地址、后端相对路径、`asset:` 引用）。
  final String src;

  /// 屏幕上那张图的副本；可能是缩小过的缩略图。
  final ui.Image? snapshot;

  /// 图片名称（作品名、范画名），没有就留空。
  final String title;

  /// 科目名称：素描 / 色彩 / 速写，没有就留空。
  final String subject;

  final ImageAskOrigin origin;

  /// 网络图需要鉴权时一起发送。
  final Map<String, String>? headers;

  void dispose() => snapshot?.dispose();
}

/// 打开问图面板。core 只定义入口，具体面板（小美同学）由 App 启动时通过
/// [imageAskHandlerProvider] 注入；没有注入时长按图片什么也不发生。
typedef ImageAskHandler = void Function(ImageAskRequest request);

/// 默认没有；`main.dart` 用小美同学的问图面板覆盖。
final imageAskHandlerProvider = Provider<ImageAskHandler?>((ref) => null);

/// 全局长按层：放在应用根部一次，任何页面里长按一张图就打开「问小美」。
///
/// 手指按下时先看它下面有没有一张够大的图（两边都不小于 [minSide]），有才把自己的
/// 长按识别器加进这次手势；没有图、图太小、是界面自带的图标插画，或者在
/// [ImageAskOptOut] 里，都完全不参与，原来的点按、滑动、缩放不受影响。
///
/// 判定时间 [holdDuration] 比系统长按略长：图片所在的地方自己有长按（消息菜单、
/// 语音定点、拖动排序）时，原来的长按先生效。
///
/// 图片的来源依次取：
/// 1. 外层的 [ImageAskSource]（`AppImage` 自带）；
/// 2. `Image.asset` / `Image.network` 留在渲染对象上的资源名或地址；
/// 3. 都没有时只带屏幕上那张图的副本。
///
/// `assets/demo/` 之外的打包资源是界面自己的图标和插画，不参与。
class ImageAskLayer extends ConsumerStatefulWidget {
  const ImageAskLayer({required this.child, super.key});

  final Widget child;

  /// 显示出来的宽和高都不小于它才算「一张图」。
  static const double minSide = 120;

  /// 按住多久算长按。
  static const Duration holdDuration = Duration(milliseconds: 550);

  @override
  ConsumerState<ImageAskLayer> createState() => _ImageAskLayerState();
}

class _ImageAskLayerState extends ConsumerState<ImageAskLayer> {
  late final _AskLongPressRecognizer _recognizer = _AskLongPressRecognizer(
    debugOwner: this,
  )..onLongPressStart = _onLongPressStart;

  _AskTarget? _target;
  int _pointers = 0;

  @override
  void dispose() {
    _recognizer.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    _pointers += 1;
    if (_pointers > 1) {
      // 第二根手指落下是缩放，不是长按。
      _target = null;
      _recognizer.giveUp();
      return;
    }
    if (event.kind == PointerDeviceKind.mouse &&
        event.buttons != kPrimaryButton) {
      return;
    }
    final target = _findTarget(event.position);
    if (target == null) {
      return;
    }
    _target = target;
    _recognizer.addPointer(event);
  }

  void _onPointerEnd(PointerEvent event) {
    if (_pointers > 0) {
      _pointers -= 1;
    }
  }

  void _onLongPressStart(LongPressStartDetails details) {
    final target = _target;
    _target = null;
    final handler = ref.read(imageAskHandlerProvider);
    if (target == null || handler == null) {
      return;
    }
    final render = target.render;
    final shown = render.attached ? render.image : null;
    if (target.src.isEmpty && shown == null) {
      return;
    }
    HapticFeedback.mediumImpact();
    handler(
      ImageAskRequest(
        src: target.src,
        snapshot: shown?.clone(),
        title: target.title,
        subject: target.subject,
      ),
    );
  }

  /// 手指下可以问的那张图；没有就返回 null。
  _AskTarget? _findTarget(Offset position) {
    final root = context.findRenderObject();
    if (root is! RenderBox || !root.hasSize) {
      return null;
    }
    final result = BoxHitTestResult();
    root.hitTest(result, position: root.globalToLocal(position));

    // 命中路径从最里层排到最外层。图片上面盖着一层透明按钮时（卡片常见的写法），
    // 命中的是按钮而不是图片，所以再看最近几层 Stack 里被盖住的图片。
    final seen = <RenderImage>{};
    final stacks = <RenderStack>[];
    for (final entry in result.path) {
      final node = entry.target;
      if (node is RenderMetaData && node.metaData is ImageAskOptOutData) {
        return null;
      }
    }
    for (final entry in result.path) {
      final node = entry.target;
      if (node is RenderImage && seen.add(node)) {
        final verdict = _inspect(node, position, root);
        if (verdict.stop) {
          return verdict.target;
        }
      } else if (node is RenderStack && stacks.length < _maxStacks) {
        stacks.add(node);
      }
    }
    for (final stack in stacks) {
      final covered = <RenderImage>[];
      var budget = _maxNodes;
      void visit(RenderObject node, int depth) {
        if (budget <= 0) {
          return;
        }
        budget -= 1;
        if (node is RenderImage) {
          covered.add(node);
          return;
        }
        if (depth < _maxDepth) {
          // 只走看得见的子节点（切走的标签页、Offstage 不算）。
          node.visitChildrenForSemantics((child) => visit(child, depth + 1));
        }
      }

      visit(stack, 0);
      // 后画的在上面，先看上面的。
      for (final node in covered.reversed) {
        if (!seen.add(node)) {
          continue;
        }
        final verdict = _inspect(node, position, root);
        if (verdict.stop) {
          return verdict.target;
        }
      }
    }
    return null;
  }

  /// 看一张候选图：可以问（带上来源）、明确不让问（不再找别的）、还是跳过看下一张。
  _Verdict _inspect(RenderImage render, Offset position, RenderObject root) {
    if (!render.attached || !render.hasSize || render.image == null) {
      return _Verdict.skip;
    }
    final rect = MatrixUtils.transformRect(
      render.getTransformTo(null),
      Offset.zero & render.size,
    );
    if (!rect.contains(position)) {
      return _Verdict.skip;
    }
    var src = '';
    var title = '';
    var subject = '';
    for (
      RenderObject? node = render.parent;
      node != null && !identical(node, root);
      node = node.parent
    ) {
      if (node is! RenderMetaData) {
        continue;
      }
      final data = node.metaData;
      if (data is ImageAskOptOutData) {
        return _Verdict.blocked;
      }
      if (data is ImageAskSourceData) {
        if (src.isEmpty) src = data.src.trim();
        if (title.isEmpty) title = data.title.trim();
        if (subject.isEmpty) subject = data.subject.trim();
      }
    }
    if (rect.width < ImageAskLayer.minSide ||
        rect.height < ImageAskLayer.minSide) {
      return _Verdict.skip;
    }
    if (src.isEmpty) {
      src = _srcOfLabel(render.debugImageLabel);
    }
    if (_isInterfaceAsset(src)) {
      return _Verdict.skip;
    }
    return _Verdict.found(
      _AskTarget(render: render, src: src, title: title, subject: subject),
    );
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(imageAskHandlerProvider) != null;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: enabled ? _onPointerDown : null,
      onPointerUp: enabled ? _onPointerEnd : null,
      onPointerCancel: enabled ? _onPointerEnd : null,
      child: widget.child,
    );
  }
}

const int _maxStacks = 4;
const int _maxDepth = 10;
const int _maxNodes = 240;

final RegExp _resizedSuffix = RegExp(r'\s-\sResized\(.*\)$');

/// `Image.asset` / `Image.network` 把资源名或地址留在渲染对象上；整理成和 `AppImage.src`
/// 同一套规则的地址。认不出来（本地文件、内存图片）返回空串。
String _srcOfLabel(String? label) {
  final value = (label ?? '').replaceFirst(_resizedSuffix, '').trim();
  if (value.startsWith('assets/') || value.startsWith('packages/')) {
    return 'asset:$value';
  }
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value;
  }
  return '';
}

/// 界面自己的图标和插画：`assets/demo/` 之外的打包资源。
bool _isInterfaceAsset(String src) {
  final String key;
  if (src.startsWith('asset:')) {
    key = src.substring('asset:'.length);
  } else if (src.startsWith('assets/') || src.startsWith('packages/')) {
    key = src;
  } else {
    return false;
  }
  return !key.startsWith('assets/demo/');
}

class _AskTarget {
  const _AskTarget({
    required this.render,
    required this.src,
    required this.title,
    required this.subject,
  });

  final RenderImage render;
  final String src;
  final String title;
  final String subject;
}

class _Verdict {
  const _Verdict._(this.stop, this.target);

  const _Verdict.found(_AskTarget target) : this._(true, target);

  /// 这张不算，看下一张。
  static const skip = _Verdict._(false, null);

  /// 这里明确不让问，不再找别的图。
  static const blocked = _Verdict._(true, null);

  final bool stop;
  final _AskTarget? target;
}

class _AskLongPressRecognizer extends LongPressGestureRecognizer {
  _AskLongPressRecognizer({super.debugOwner})
    : super(duration: ImageAskLayer.holdDuration);

  /// 还没判定成长按时退出这次手势。
  void giveUp() {
    if (state == GestureRecognizerState.possible) {
      resolve(GestureDisposition.rejected);
    }
  }
}
