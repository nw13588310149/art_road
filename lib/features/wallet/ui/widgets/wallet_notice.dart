import 'package:flutter/material.dart';

import '../../../../core/theme/app_font.dart';
import '../../../../core/ui/ui.dart';

/// 和算力有关的一条提示：左边说明情况，右端写着点了去哪，整条都可以点。
///
/// 算力不足时问图面板里的「去钱包」、兑换到账后「我的算力」里的「继续提问」都是它。
/// 看上去高 36，上下各让出 4 的点击区域，凑够 44；外面留白时把这 4 算进去。
class WalletNotice extends StatelessWidget {
  const WalletNotice({
    required this.message,
    required this.actionLabel,
    required this.onTap,
    this.tone = AppTone.warning,
    super.key,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onTap;

  /// 琥珀色是算力不够，绿色是已经到账。
  final AppTone tone;

  /// 上下各让给点击区域的高度。
  static const double hitInset = AppSpace.s4;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: hitInset),
        child: AppNotice(
          tone: tone,
          icon: tone == AppTone.warning ? Icons.error_outline_rounded : null,
          message: message,
          action: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: AppText.body13.copyWith(
                  color: AppColors.ink,
                  fontWeight: AppFont.w500,
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                size: 16,
                color: AppColors.ink,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
