import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';

/// 「我的算力」的头图：左边是当前算力，右边一张白卡放兑换码。
///
/// 结构和今日的头图一样（左文案、右「下一步」白卡），底色换成墨色加一团品牌紫的光，
/// 像一张算力卡。整个弹窗只有这一块深色。
class WalletHero extends StatelessWidget {
  const WalletHero({
    required this.balance,
    required this.redeem,
    this.granted = 0,
    this.stacked = false,
    super.key,
  });

  /// 还没取到时为 null，显示「--」。
  final int? balance;

  /// 打开弹窗以后兑换到账的算力，大于 0 时标在数字旁边。
  final int granted;

  /// 白卡里的内容：兑换码输入框和「兑换」。
  final Widget redeem;

  /// 屏幕很窄时上下排：算力在上，白卡在下。
  final bool stacked;

  static const _focusShadow = BoxShadow(
    color: Color(0x66000000),
    blurRadius: 24,
    offset: Offset(0, 10),
  );

  @override
  Widget build(BuildContext context) {
    final summary = WalletBalanceCard(balance: balance, granted: granted);
    final card = Container(
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.br16,
        boxShadow: [_focusShadow],
      ),
      child: redeem,
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.ink, AppColors.navSelection],
        ),
        borderRadius: AppRadius.br16,
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: ExcludeSemantics(
              child: CustomPaint(painter: _HeroGlowPainter()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      summary,
                      const SizedBox(height: AppSpace.s16),
                      card,
                    ],
                  )
                : Row(
                    children: [
                      Expanded(flex: 5, child: summary),
                      const SizedBox(width: AppSpace.s24),
                      Expanded(flex: 6, child: card),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// 头图左边的当前算力：这一屏最大的数字，白色。
class WalletBalanceCard extends StatelessWidget {
  const WalletBalanceCard({required this.balance, this.granted = 0, super.key});

  final int? balance;
  final int granted;

  @override
  Widget build(BuildContext context) {
    final known = balance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppDataHeroPill(icon: Icons.bolt_rounded, label: '当前算力'),
        const SizedBox(height: AppSpace.s12),
        Row(
          children: [
            Flexible(
              child: Text(
                known == null ? '--' : '$known',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.displayNumber(color: AppColors.onCanvasDark),
              ),
            ),
            if (granted > 0) ...[
              const SizedBox(width: AppSpace.s12),
              _GrantedTag(granted: granted),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          '用来向小美同学提问，按次消耗',
          style: AppText.body13.copyWith(color: AppColors.onCanvasDarkMuted),
        ),
      ],
    );
  }
}

/// 刚兑换到账的算力：数字旁边的一枚小标签，关掉弹窗后不再显示。
class _GrantedTag extends StatelessWidget {
  const _GrantedTag({required this.granted});

  final int granted;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppSize.tag,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s8),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppDataLook.glassFill,
        borderRadius: AppRadius.brPill,
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '+$granted',
              style: AppText.number(size: 12, color: AppColors.onCanvasDark),
            ),
            TextSpan(
              text: ' 刚到账',
              style: AppText.caption12.copyWith(
                color: AppColors.onCanvasDarkMuted,
              ),
            ),
          ],
        ),
        maxLines: 1,
      ),
    );
  }
}

/// 头图上的一团品牌紫的光和几圈细弧线。只是底纹，不表示数量。
class _HeroGlowPainter extends CustomPainter {
  const _HeroGlowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width * 0.3, -size.height * 0.45);
    final radius = size.width * 0.5;
    canvas
      ..save()
      ..clipRect(rect)
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(center, radius, [
            AppColors.brand.withValues(alpha: 0.7),
            AppColors.brand.withValues(alpha: 0),
          ]),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(size.width, size.height * 1.3),
            size.width * 0.4,
            [
              AppColors.brandSoft.withValues(alpha: 0.42),
              AppColors.brandSoft.withValues(alpha: 0),
            ],
          ),
      );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.onCanvasDark.withValues(alpha: 0.07);
    for (var ring = 1; ring <= 5; ring++) {
      canvas.drawCircle(center, radius * 0.22 * ring, line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HeroGlowPainter oldDelegate) => false;
}
