import 'package:flutter/material.dart';

import 'app_button.dart';
import 'app_colors.dart';
import 'app_empty_state.dart';
import 'app_spacing.dart';

/// 无权限状态：接口返回 403 时代替错误状态显示，在父级内居中。
///
/// 说明当前账号看不到这里的内容，并请用户联系学校管理员开通；
/// 不提供「重试」，因为重试不会改变权限。[onBack] 给出离开的路。
class AppForbiddenState extends StatelessWidget {
  const AppForbiddenState({
    this.title = '暂无访问权限',
    this.description = '当前账号还没有开通这部分内容，如需使用请联系学校管理员。',
    this.onBack,
    this.backLabel = '返回',
    super.key,
  });

  final String title;
  final String description;
  final VoidCallback? onBack;
  final String backLabel;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      title: title,
      description: description,
      icon: Icons.lock_outline_rounded,
      iconColor: AppColors.warning,
      iconBackground: AppColors.warningSoft,
      action: onBack == null
          ? null
          : AppButton(
              label: backLabel,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.sm,
              onTap: onBack,
            ),
    );
  }
}
