import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../logic/geometry.dart';

/// 灭点 1、2、3 的颜色，和工具箱「透视辅助」一致。
const kVanishingPointColors = <Color>[
  AppColors.danger,
  AppColors.success,
  AppColors.warning,
];

/// 看图页和随页工具共用的透视辅助线：视平线、灭点和从灭点放射出去的线。
///
/// [points] 是灭点在画面里的相对位置（0–1，可以贴着边），前两个在同一条视平线上。
/// [scale] 是画面被放大的倍数，线宽和文字除以它，放大后粗细不变。
/// [active] 是正被拖着的灭点，画得大一圈。
void paintPerspectiveGuides(
  Canvas canvas,
  Size size,
  List<Offset> points, {
  double scale = 1,
  int linesPerPoint = 9,
  int? active,
}) {
  if (points.isEmpty || size.isEmpty) {
    return;
  }
  final s = scale <= 0 ? 1.0 : scale;
  final rect = Offset.zero & size;
  final centers = [
    for (final p in points) Offset(p.dx * size.width, p.dy * size.height),
  ];
  final halo = Paint()
    ..color = AppColors.ink.withValues(alpha: 0.25)
    ..strokeWidth = 2.6 / s;
  for (var i = 0; i < centers.length; i++) {
    final line = Paint()
      ..color = kVanishingPointColors[i].withValues(alpha: 0.85)
      ..strokeWidth = 1.2 / s;
    for (final direction in insideFanDirections(
      centers[i],
      rect,
      linesPerPoint,
    )) {
      final segment = clipRay(centers[i], direction, rect);
      if (segment == null) {
        continue;
      }
      canvas
        ..drawLine(segment.$1, segment.$2, halo)
        ..drawLine(segment.$1, segment.$2, line);
    }
  }

  final y = centers.first.dy;
  canvas
    ..drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = AppColors.ink.withValues(alpha: 0.4)
        ..strokeWidth = 4 / s,
    )
    ..drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..color = AppColors.surface
        ..strokeWidth = 2 / s,
    );

  for (var i = 0; i < centers.length; i++) {
    final radius = (active == i ? 13 : 10) / s;
    canvas
      ..drawCircle(
        centers[i],
        radius + 2 / s,
        Paint()..color = AppColors.surface,
      )
      ..drawCircle(
        centers[i],
        radius,
        Paint()..color = kVanishingPointColors[i],
      )
      ..drawCircle(centers[i], 3 / s, Paint()..color = AppColors.surface);
    _label(canvas, '灭点 ${i + 1}', centers[i], size, s);
  }
}

/// 名称写在灭点下面，贴近下边时写在上面；左右不出画面。
void _label(Canvas canvas, String text, Offset at, Size size, double s) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: AppText.caption12Strong.copyWith(
        color: AppColors.onBrand,
        fontSize: 12 / s,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width + 12 / s;
  final height = painter.height + 8 / s;
  final below = at.dy + 18 / s + height <= size.height;
  final bubble = Rect.fromLTWH(
    size.width <= width
        ? at.dx - width / 2
        : (at.dx - width / 2).clamp(0.0, size.width - width),
    below ? at.dy + 18 / s : at.dy - 18 / s - height,
    width,
    height,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(bubble, Radius.circular(4 / s)),
    Paint()..color = AppColors.ink.withValues(alpha: 0.6),
  );
  painter
    ..paint(
      canvas,
      bubble.center - Offset(painter.width / 2, painter.height / 2),
    )
    ..dispose();
}
