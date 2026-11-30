import 'package:the_road_of_art_flutter/core/ui/ui.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_font.dart';
import '../../../../core/widgets/scaled_dialog.dart';
import '../../../shell/ui/shell_layout.dart';
import 'face_id_frame_overlay.dart';
import 'face_id_image_prepare.dart';
import 'face_id_photo_crop.dart';
import 'face_id_photo_spec.dart';
import 'face_image_picker.dart';

/// 证件照裁切页：相册选图 / 相机原图均经此页调整并输出标准尺寸。
class FaceIdPhotoCropPage extends StatefulWidget {
  const FaceIdPhotoCropPage({
    this.sourceBytes,
    this.sourcePath,
    required this.sourceName,
    this.title = '调整证件照',
    this.hint = '拖动或双指缩放图片，将面部对准框内后点击确认',
    super.key,
  }) : assert(
         sourceBytes != null || sourcePath != null,
         'sourceBytes or sourcePath required',
       );

  final Uint8List? sourceBytes;
  final String? sourcePath;
  final String sourceName;
  final String title;
  final String hint;

  @override
  State<FaceIdPhotoCropPage> createState() => _FaceIdPhotoCropPageState();
}

class _FaceIdPhotoCropPageState extends State<FaceIdPhotoCropPage> {
  Uint8List? _displayBytes;
  Size _imageSize = Size.zero;
  bool _decodeFailed = false;
  bool _preparing = true;
  String? _prepareError;

  Size _viewportSize = Size.zero;
  Rect _frameRect = Rect.zero;
  double _scale = 1;
  Offset _offset = Offset.zero;
  double _minScale = 0.2;
  double _maxScale = 8;

  double _gestureStartScale = 1;
  Offset _gestureStartOffset = Offset.zero;

  bool _busy = false;
  bool _layoutReady = false;

  @override
  void initState() {
    super.initState();
    unawaited(_prepareImage());
  }

  Future<void> _prepareImage() async {
    try {
      final raw = await _loadRawBytes();
      if (!mounted) return;
      if (raw == null || raw.isEmpty) {
        setState(() {
          _preparing = false;
          _decodeFailed = true;
          _prepareError = '无法读取图片';
        });
        return;
      }

      final prepared = await prepareFaceIdDisplayImage(raw);
      if (!mounted) return;
      if (prepared == null) {
        setState(() {
          _preparing = false;
          _decodeFailed = true;
          _displayBytes = raw;
          _prepareError = '无法解析图片';
        });
        return;
      }

      setState(() {
        _preparing = false;
        _decodeFailed = false;
        _displayBytes = prepared.bytes;
        _imageSize = prepared.size;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _preparing = false;
        _decodeFailed = true;
        _prepareError = '$e';
      });
    }
  }

  Future<Uint8List?> _loadRawBytes() async {
    final inline = widget.sourceBytes;
    if (inline != null && inline.isNotEmpty) {
      return inline;
    }
    final path = widget.sourcePath;
    if (path == null || path.isEmpty) {
      return null;
    }
    return compute(_readFileBytes, path);
  }

  static Uint8List? _readFileBytes(String path) {
    try {
      return File(path).readAsBytesSync();
    } catch (_) {
      return null;
    }
  }

  void _applyInitialTransform(Size viewport) {
    final cover = faceIdPhotoCoverScale(
      imageSize: _imageSize,
      viewportSize: viewport,
    );
    _scale = cover;
    _offset = Offset.zero;
    _minScale = cover * 0.35;
    _maxScale = cover * 6;
    _layoutReady = true;
  }

  void _onViewportSizeChanged(Size size) {
    if (_decodeFailed || _preparing || size == _viewportSize) return;
    _viewportSize = size;
    _frameRect = FaceIdPhotoSpec.frameRectInPreview(size);
    if (!_layoutReady) {
      _applyInitialTransform(size);
    }
  }

  void _onScaleStart(ScaleStartDetails details) {
    _gestureStartScale = _scale;
    _gestureStartOffset = _offset;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_viewportSize == Size.zero) return;
    setState(() {
      _scale = (_gestureStartScale * details.scale).clamp(_minScale, _maxScale);
      _offset = _gestureStartOffset + details.focalPointDelta;
    });
  }

  Matrix4 get _imageToViewport => faceIdPhotoTransformFromGesture(
    imageSize: _imageSize,
    viewportSize: _viewportSize,
    scale: _scale,
    offset: _offset,
  );

  Future<void> _confirm() async {
    if (_busy || _frameRect == Rect.zero || _viewportSize == Size.zero) return;
    final displayBytes = _displayBytes;
    if (displayBytes == null) return;

    setState(() => _busy = true);
    try {
      final cropped = await cropFaceIdPhotoFromViewportInBackground(
        sourceBytes: displayBytes,
        frameInViewport: _frameRect,
        imageToViewport: _imageToViewport,
      );
      if (!mounted) return;
      if (cropped == null || cropped.isEmpty) {
        AppToast.show(context, '裁切失败，请重试');
        setState(() => _busy = false);
        return;
      }
      final ext = _outputExtension(widget.sourceName);
      final name = 'face-${DateTime.now().millisecondsSinceEpoch}$ext';
      Navigator.of(context).pop(
        FaceCapturedPhoto(bytes: cropped, name: name, mimeType: 'image/jpeg'),
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.show(context, '裁切失败：$e');
      setState(() => _busy = false);
    }
  }

  static String _outputExtension(String sourceName) {
    final dot = sourceName.lastIndexOf('.');
    if (dot >= 0) return sourceName.substring(dot);
    return '.jpg';
  }

  @override
  Widget build(BuildContext context) =>
      // 证件照不参与长按问图。
      ImageAskOptOut(child: _buildPage(context));

  Widget _buildPage(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: ui(16),
                vertical: ui(8),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      color: AppColors.surface,
                      size: ui(24),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: ui(16),
                        color: AppColors.surface,
                        fontWeight: AppFont.w600,
                      ),
                    ),
                  ),
                  SizedBox(width: ui(48)),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: ui(24)),
              child: Text(
                widget.hint,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: ui(13),
                  color: Colors.white70,
                  fontWeight: AppFont.w400,
                  height: 1.5,
                ),
              ),
            ),
            SizedBox(height: ui(12)),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: ui(20)),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(ui(12)),
                  child: _buildPreview(ui),
                ),
              ),
            ),
            SizedBox(height: ui(16)),
            Padding(
              padding: EdgeInsets.fromLTRB(ui(24), 0, ui(24), ui(20)),
              child: AppDialogActionBar(
                cancelLabel: '取消',
                confirmLabel: _busy ? '处理中…' : '确认裁切',
                confirmEnabled:
                    !_busy && !_decodeFailed && !_preparing && _layoutReady,
                onCancel: _busy ? () {} : () => Navigator.of(context).pop(),
                onConfirm: _confirm,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreview(double Function(num) ui) {
    if (_preparing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLoadingIndicator(color: AppColors.surface),
            SizedBox(height: 12),
            Text(
              '正在加载图片…',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      );
    }
    if (_decodeFailed) {
      return Center(
        child: Text(
          _prepareError ?? '无法读取图片，请换一张重试',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
      );
    }
    final displayBytes = _displayBytes;
    if (displayBytes == null) {
      return const Center(child: AppLoadingIndicator(color: AppColors.surface));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size != _viewportSize) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(() => _onViewportSizeChanged(size));
          });
        }
        return _FaceIdCropViewport(
          displayBytes: displayBytes,
          imageSize: _imageSize,
          viewportSize: size.isEmpty ? Size.zero : size,
          frameRect: _frameRect,
          scale: _scale,
          offset: _offset,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
        );
      },
    );
  }
}

/// 裁切视口：居中缩放平移 + 证件照框（替代 InteractiveViewer，避免 iPad 大图错位）。
class _FaceIdCropViewport extends StatelessWidget {
  const _FaceIdCropViewport({
    required this.displayBytes,
    required this.imageSize,
    required this.viewportSize,
    required this.frameRect,
    required this.scale,
    required this.offset,
    required this.onScaleStart,
    required this.onScaleUpdate,
  });

  final Uint8List displayBytes;
  final Size imageSize;
  final Size viewportSize;
  final Rect frameRect;
  final double scale;
  final Offset offset;
  final GestureScaleStartCallback onScaleStart;
  final GestureScaleUpdateCallback onScaleUpdate;

  @override
  Widget build(BuildContext context) {
    if (viewportSize == Size.zero || imageSize == Size.zero) {
      return const Center(child: AppLoadingIndicator(color: AppColors.surface));
    }

    final drawW = imageSize.width * scale;
    final drawH = imageSize.height * scale;
    final left = viewportSize.width / 2 + offset.dx - drawW / 2;
    final top = viewportSize.height / 2 + offset.dy - drawH / 2;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: onScaleStart,
      onScaleUpdate: onScaleUpdate,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            left: left,
            top: top,
            width: drawW,
            height: drawH,
            child: Image.memory(
              displayBytes,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.high,
              gaplessPlayback: true,
            ),
          ),
          IgnorePointer(
            child: CustomPaint(
              painter: FaceIdFramePainter(
                frameRect: frameRect,
                previewSize: viewportSize,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
