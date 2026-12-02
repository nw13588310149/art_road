import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_button.dart';
import 'app_colors.dart';
import 'app_data_look.dart';
import 'app_data_tint.dart';
import 'app_pressable.dart';
import 'app_spacing.dart';
import 'app_tag.dart';
import 'app_text.dart';

/// 数据页头图的渐变壳：品牌紫渐变 + 两团柔光，内容由调用方排。
class AppDataHero extends StatelessWidget {
  const AppDataHero({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: AppDataLook.heroGradient,
        borderRadius: AppRadius.br16,
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(painter: AppDataHeroGlow()),
            ),
          ),
          Padding(padding: const EdgeInsets.all(AppSpace.s20), child: child),
        ],
      ),
    );
  }
}

/// 头图上的柔光，让渐变不发平。对外公开以便单测或特殊叠层复用。
class AppDataHeroGlow extends CustomPainter {
  const AppDataHeroGlow();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(
        Offset(size.width * 0.46, -size.height * 0.2),
        150,
        Paint()..color = const Color(0x1AFFFFFF),
      )
      ..drawCircle(
        Offset(size.width * 0.08, size.height * 1.25),
        120,
        Paint()..color = const Color(0x14FFFFFF),
      )
      ..drawCircle(
        Offset(size.width * 0.98, size.height * 1.1),
        170,
        Paint()..color = const Color(0x12FFFFFF),
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 渐变底上的半透明胶囊：日期、连续天数、校区筛选等。
class AppDataHeroPill extends StatelessWidget {
  const AppDataHeroPill({
    required this.icon,
    required this.label,
    this.alert = false,
    this.trailing,
    super.key,
  });

  final IconData icon;
  final String label;

  /// 提醒：白底红字，从紫色底上跳出来。
  final bool alert;

  /// 右侧小图标（如下拉箭头）。
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    final color = alert ? AppColors.danger : AppColors.onBrand;
    final labelStyle = AppText.caption12Strong.copyWith(color: color);
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: alert ? AppColors.surface : AppDataLook.glassFill,
        borderRadius: AppRadius.brPill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          if (trailing != null)
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            )
          else
            Text(label, style: labelStyle),
          if (trailing != null) ...[
            const SizedBox(width: 2),
            Icon(trailing, size: 16, color: color),
          ],
        ],
      ),
    );
  }
}

/// 渐变底上的圆形玻璃图标钮（刷新等）。
class AppDataGlassIconButton extends StatelessWidget {
  const AppDataGlassIconButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: AppPressable(
        enabled: enabled,
        semanticLabel: label,
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: AppDataLook.glassFill,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: AppColors.onBrand),
        ),
      ),
    );
  }
}

/// 头图中间的白环：上方小标题，中间大数 / 分母。
class AppDataHeroRing extends StatelessWidget {
  const AppDataHeroRing({
    required this.caption,
    required this.primary,
    required this.secondary,
    required this.ratio,
    required this.size,
    required this.semanticLabel,
    super.key,
  });

  final String caption;
  final String primary;
  final String secondary;
  final double ratio;
  final double size;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _HeroRingPainter(ratio),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      caption,
                      style: AppText.caption12.copyWith(
                        color: AppColors.onBrand.withValues(alpha: 0.8),
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: primary,
                            style: AppText.displayNumber(
                              size: 32,
                              color: AppColors.onBrand,
                            ),
                          ),
                          TextSpan(
                            text: secondary,
                            style: AppText.number(
                              size: 14,
                              color: AppColors.onBrand.withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroRingPainter extends CustomPainter {
  const _HeroRingPainter(this.ratio);

  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = AppDataLook.ringTrack,
    );
    if (ratio <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * ratio.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = AppColors.onBrand,
    );
  }

  @override
  bool shouldRepaint(covariant _HeroRingPainter oldDelegate) =>
      oldDelegate.ratio != ratio;
}

/// 浮在渐变底上的「先处理 / 下一步」白卡。
///
/// [empty] 为 true 时只显示图标 + 空态标题 / 说明，不画标签和按钮。
class AppDataFocusCard extends StatelessWidget {
  const AppDataFocusCard({
    required this.icon,
    required this.tint,
    required this.title,
    required this.reason,
    this.tag,
    this.urgent = false,
    this.trailing,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.empty = false,
    this.reasonColor,
    super.key,
  });

  final IconData icon;
  final AppDataTint tint;
  final String title;
  final String reason;

  /// 左上角标签；空态可不传。
  final String? tag;
  final bool urgent;

  /// 右上角辅文（如时间段）。
  final String? trailing;

  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// 空态：一行图标 + 文案，无按钮。
  final bool empty;

  /// 覆盖说明文字颜色（如超时用危险色）。
  final Color? reasonColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.br16,
        boxShadow: [AppDataLook.focusShadow],
      ),
      child: empty
          ? Row(
              children: [
                AppDataIconChip(icon: icon, tint: tint, size: 44),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: AppText.title16),
                      const SizedBox(height: 2),
                      Text(reason, style: AppText.body13),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (tag != null)
                      AppTag(
                        label: tag!,
                        tone: urgent ? AppTone.danger : AppTone.brand,
                      ),
                    const SizedBox(width: AppSpace.s8),
                    // 辅文靠右；标签和它放不下时辅文收缩省略，不撑破卡片。
                    Expanded(
                      child: trailing != null && trailing!.isNotEmpty
                          ? Text(
                              trailing!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: AppText.number(
                                size: 13,
                                color: AppColors.textSecondary,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                Row(
                  children: [
                    AppDataIconChip(icon: icon, tint: tint, size: 44),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.title16,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            reason,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body13.copyWith(
                              color:
                                  reasonColor ??
                                  (urgent ? AppColors.danger : null),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (primaryLabel != null || secondaryLabel != null) ...[
                  const SizedBox(height: AppSpace.s12),
                  Row(
                    children: [
                      if (primaryLabel != null)
                        Expanded(
                          child: AppButton(
                            label: primaryLabel!,
                            size: AppButtonSize.sm,
                            expand: true,
                            onTap: onPrimary,
                          ),
                        ),
                      if (primaryLabel != null && secondaryLabel != null)
                        const SizedBox(width: AppSpace.s8),
                      if (secondaryLabel != null)
                        AppButton(
                          label: secondaryLabel!,
                          size: AppButtonSize.sm,
                          variant: AppButtonVariant.secondary,
                          onTap: onSecondary,
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

/// 头图标准三栏：左文案、中环、右焦点卡。窄屏时收窄环与卡宽。
class AppDataHeroRow extends StatelessWidget {
  const AppDataHeroRow({
    required this.leading,
    required this.ring,
    required this.focus,
    super.key,
  });

  final Widget leading;

  /// 按是否窄屏给出中间环。
  final Widget Function(bool narrow) ring;

  /// 按是否窄屏给出右侧焦点卡。
  final Widget Function(bool narrow) focus;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final narrow = box.maxWidth < AppDataLook.narrowBreakpoint;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: leading),
            const SizedBox(width: AppSpace.s16),
            ring(narrow),
            SizedBox(width: narrow ? AppSpace.s16 : AppSpace.s24),
            SizedBox(
              width: narrow
                  ? AppDataLook.narrowFocusWidth
                  : AppDataLook.wideFocusWidth,
              child: focus(narrow),
            ),
          ],
        );
      },
    );
  }
}
