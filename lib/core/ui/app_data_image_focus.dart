import 'package:flutter/material.dart';

import 'app_button.dart';
import 'app_colors.dart';
import 'app_data_look.dart';
import 'app_pressable.dart';
import 'app_spacing.dart';
import 'app_tag.dart';
import 'app_text.dart';

/// 头图右侧带小图的白卡：一幅作品的缩略图、标签、名称和一行说明，下面一个主按钮。
/// 整张卡和主按钮做同一件事（打开这幅作品或这笔订单）。
class AppDataImageFocusCard extends StatelessWidget {
  const AppDataImageFocusCard({
    required this.image,
    required this.tag,
    required this.title,
    required this.meta,
    required this.actionLabel,
    required this.onTap,
    this.urgent = false,
    super.key,
  });

  /// 缩略图，放进 64 见方的位置；框和底色由调用方给（如 `AppImageTile.frame`）。
  final Widget image;
  final String tag;
  final String title;
  final String meta;
  final String actionLabel;
  final VoidCallback onTap;

  /// 待付款等要尽快处理的事：标签用危险色。
  final bool urgent;

  static const double imageSize = 64;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.br16,
        boxShadow: [AppDataLook.focusShadow],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppPressable(
            onTap: onTap,
            semanticLabel: '$tag：$title，$meta',
            child: ExcludeSemantics(
              child: Row(
                children: [
                  SizedBox.square(dimension: imageSize, child: image),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppTag(
                          label: tag,
                          tone: urgent ? AppTone.danger : AppTone.brand,
                        ),
                        const SizedBox(height: AppSpace.s4),
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body14Strong,
                        ),
                        Text(
                          meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption12.copyWith(
                            color: urgent ? AppColors.danger : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s12),
          AppButton(
            label: actionLabel,
            size: AppButtonSize.sm,
            expand: true,
            onTap: onTap,
          ),
        ],
      ),
    );
  }
}
