import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';

/// 「我的算力」的页头：名称和关闭。
class WalletDialogHeader extends StatelessWidget {
  const WalletDialogHeader({required this.onClose, super.key});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppTitleBar.height,
      child: Row(
        children: [
          const SizedBox(width: AppSpace.s4),
          Expanded(
            child: Semantics(
              header: true,
              child: Text('我的算力', style: AppText.title20),
            ),
          ),
          // 图标的右边缘和下面的头图对齐，点击区域向外多出 12。
          Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: AppIconAction(
              icon: Icons.close_rounded,
              semanticLabel: '关闭',
              onTap: onClose,
            ),
          ),
        ],
      ),
    );
  }
}

/// 弹窗里的白卡：圆角 16 加一圈很淡的描边，和数据页的卡片一样。
class WalletCard extends StatelessWidget {
  const WalletCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.s16),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  static final decoration = BoxDecoration(
    color: AppColors.surface,
    borderRadius: AppRadius.br16,
    border: Border.all(color: AppColors.lineSoft),
  );

  @override
  Widget build(BuildContext context) {
    return Container(padding: padding, decoration: decoration, child: child);
  }
}

/// 头图以下的加载占位：一排数字卡和一张记录卡，和取到以后的位置、大小一样。
class WalletBodySkeleton extends StatelessWidget {
  const WalletBodySkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: AppSpace.s4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AppSkeleton(width: 72, height: 20),
          ),
        ),
        const SizedBox(height: AppSpace.s8 + 4),
        Row(
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: AppSpace.s12),
              const Expanded(
                child: WalletCard(
                  padding: EdgeInsets.fromLTRB(14, 14, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppSkeleton(width: 96, height: 32, radius: 8),
                      SizedBox(height: AppSpace.s12),
                      AppSkeleton(width: 72, height: 24),
                      SizedBox(height: AppSpace.s12),
                      AppSkeleton(width: 56),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.s12),
        Expanded(
          child: WalletCard(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppSkeleton(width: 72, height: 20),
                  for (var i = 0; i < 4; i++) ...[
                    const SizedBox(height: AppSpace.s20),
                    const Row(
                      children: [
                        AppSkeleton(width: 32, height: 32, radius: 8),
                        SizedBox(width: AppSpace.s12),
                        SizedBox(
                          width: 168,
                          child: AppSkeletonText(lines: 2, lineHeight: 12),
                        ),
                        Spacer(),
                        AppSkeleton(width: 40, height: 16),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
