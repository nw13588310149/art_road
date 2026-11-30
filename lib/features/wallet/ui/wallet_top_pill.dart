import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../state/wallet_controller.dart';
import 'wallet_drawer.dart';

/// 顶栏算力胶囊：显示当前算力与充值入口，点击打开「我的算力」抽屉。
///
/// 顶栏宽度小于 560 时（[compact] 为 true）只显示数字，读屏名称保持完整。
class WalletTopBarPill extends ConsumerWidget {
  const WalletTopBarPill({this.compact = false, super.key});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(walletControllerProvider.select((s) => s.balance));
    final hasBalance = balance != null;
    final numberText = hasBalance ? '$balance' : '--';
    final semanticLabel = '算力 $numberText，点击充值';
    final numberStyle = AppText.number(
      size: 14,
      color: hasBalance ? AppColors.brand : AppColors.textTertiary,
    );

    return AppPressable(
      semanticLabel: semanticLabel,
      onTap: () => showWalletDrawer(context),
      child: ExcludeSemantics(
        child: Container(
          height: 40,
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.br12,
          ),
          alignment: Alignment.center,
          child: compact
              ? Text(
                  numberText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: numberStyle,
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: '算力 ', style: AppText.body14),
                          TextSpan(text: numberText, style: numberStyle),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(width: 10),
                    Container(width: 1, height: 14, color: AppColors.line),
                    const SizedBox(width: 10),
                    Text('充值', style: AppText.body14),
                  ],
                ),
        ),
      ),
    );
  }
}
