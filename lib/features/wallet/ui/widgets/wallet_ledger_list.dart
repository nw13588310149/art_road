import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/wallet_models.dart';
import '../wallet_format.dart';

/// 算力流水：一行一笔，行与行之间一条细线，行按需构建。放在 `CustomScrollView` 里。
///
/// 末尾在还有更多时是「查看更多」，翻过页并且全部显示后写「已显示全部 N 条」。
class WalletLedgerSliver extends StatelessWidget {
  const WalletLedgerSliver({
    required this.entries,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
    required this.pageSize,
    this.fillWhenEmpty = true,
    super.key,
  });

  final List<WalletLedgerEntry> entries;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;

  /// 一页几条；显示的条数超过一页才在末尾写「已显示全部」。
  final int pageSize;

  /// 没有记录时空状态占满剩下的高度；和别的内容一起滚动时给一个固定的高度。
  final bool fillWhenEmpty;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      const empty = AppEmptyState(
        icon: Icons.receipt_long_outlined,
        title: '还没有记录',
        description: '兑换和提问以后，每一笔都会记在这里',
      );
      return fillWhenEmpty
          ? const SliverFillRemaining(hasScrollBody: false, child: empty)
          : const SliverToBoxAdapter(child: SizedBox(height: 240, child: empty));
    }
    final now = DateTime.now();
    final showFooter = hasMore || entries.length > pageSize;
    return SliverList.builder(
      itemCount: entries.length + (showFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == entries.length) {
          return _LedgerFooter(
            count: entries.length,
            hasMore: hasMore,
            loadingMore: loadingMore,
            onLoadMore: onLoadMore,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (index > 0) const AppRule(),
            _LedgerRow(entry: entries[index], now: now),
          ],
        );
      },
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry, required this.now});

  final WalletLedgerEntry entry;
  final DateTime now;

  /// 到账的几种各有图标；其余都按提问算。
  IconData get _icon => switch (entry.kind) {
    'gift' => Icons.card_giftcard_rounded,
    'redeem' => Icons.confirmation_number_outlined,
    'refund' => Icons.replay_rounded,
    'grant' => Icons.add_circle_outline_rounded,
    _ => Icons.chat_bubble_outline_rounded,
  };

  // 到账的几笔图标带颜色，提问的是灰的：一列看下来，哪几笔是进账一眼能找到。
  // 名称、时间和右边的数各对齐到一条线上。
  @override
  Widget build(BuildContext context) {
    final positive = entry.delta > 0;
    final timeText = walletTimeText(entry.createTime, now);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
        child: Row(
          children: [
            AppDataIconChip(
              icon: _icon,
              tint: AppDataTint.teal,
              size: 32,
              muted: !positive,
            ),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    entry.title.isEmpty ? '算力变动' : entry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body14Strong,
                  ),
                  if (timeText.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    // 时间里有「今天」「月」「日」，数字跟着文字用正文字体。
                    Text(
                      timeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption12,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  entry.formattedDelta,
                  style: AppText.number(
                    color: positive ? AppColors.success : AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: '余额 ', style: AppText.caption12),
                      TextSpan(
                        text: '${entry.balance}',
                        style: AppText.number(
                          size: 12,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LedgerFooter extends StatelessWidget {
  const _LedgerFooter({
    required this.count,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
  });

  final int count;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (loadingMore) {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.textTertiary,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Text('正在加载', style: AppText.caption12),
        ],
      );
    } else if (hasMore) {
      child = AppPlainButton(label: '查看更多', onTap: onLoadMore);
    } else {
      child = Text('已显示全部 $count 条', style: AppText.caption12);
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: SizedBox(
        height: AppPlainButton.height,
        child: Center(child: child),
      ),
    );
  }
}
