import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_spacing.dart';

/// 数据页图标底色的五种色调：紫、粉、青、琥珀、蓝。
///
/// 只用来给图标分组上色，不承载数据含义；和首页九宫格是同一家。
enum AppDataTint {
  purple(Color(0xFF715EFE), Color(0xFFEFECFF)),
  pink(Color(0xFFF2557F), Color(0xFFFFECF1)),
  teal(Color(0xFF0FA89A), Color(0xFFE0F6F2)),
  amber(Color(0xFFDD8A00), Color(0xFFFFF2D8)),
  blue(Color(0xFF3B7CF5), Color(0xFFE7F0FF));

  const AppDataTint(this.color, this.soft);

  final Color color;
  final Color soft;

  static AppDataTint parse(String name) => switch (name) {
    'pink' => AppDataTint.pink,
    'teal' => AppDataTint.teal,
    'amber' => AppDataTint.amber,
    'blue' => AppDataTint.blue,
    _ => AppDataTint.purple,
  };
}

/// 图标底座：圆角方块 + 线性图标，颜色取一种 [AppDataTint]。
class AppDataIconChip extends StatelessWidget {
  const AppDataIconChip({
    required this.icon,
    required this.tint,
    this.size = 40,
    this.muted = false,
    super.key,
  });

  final IconData icon;
  final AppDataTint tint;
  final double size;

  /// 已完成或不做的事：图标变灰。
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: muted ? AppColors.surfaceSubtle : tint.soft,
        borderRadius: size >= 36 ? AppRadius.br12 : AppRadius.br8,
      ),
      child: Icon(
        icon,
        size: size * 0.5,
        color: muted ? AppColors.textTertiary : tint.color,
      ),
    );
  }
}
