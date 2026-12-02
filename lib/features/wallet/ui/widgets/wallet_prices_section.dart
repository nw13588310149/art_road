import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/wallet_models.dart';

/// 消耗说明：每种提问一张数字卡，写着问一次扣多少、现在的算力还能问几次。
///
/// 样子和今日的四张数字卡一样。算力不够问的那几种变淡并写明「算力不够」。
class WalletPricesSection extends StatelessWidget {
  const WalletPricesSection({
    required this.balance,
    required this.prices,
    this.notes = const <String>[],
    this.wide = true,
    super.key,
  });

  /// 还没取到时为 null，这时不写还能问几次。
  final int? balance;
  final List<WalletPriceItem> prices;
  final List<String> notes;

  /// 宽的时候一排四张，附注跟在标题后面；窄的时候一排两张，附注放在下面。
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final perRow = wide ? 4 : 2;
    final first = prices.length < perRow ? prices.length : perRow;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
          child: AppSectionTitle(
            title: '消耗说明',
            note: wide ? notes.join(' · ') : '',
          ),
        ),
        for (var start = 0; start < prices.length; start += perRow) ...[
          SizedBox(height: start == 0 ? AppSpace.s8 : AppSpace.s12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 第一排不满时几张平分整行；后面的排按第一排的宽度对齐。
              for (var i = 0; i < first; i++) ...[
                if (i > 0) const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: start + i < prices.length
                      ? _PriceTile(item: prices[start + i], balance: balance)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
        if (!wide && notes.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          for (final note in notes)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.s4, 2, AppSpace.s4, 0),
              child: Text(note, style: AppText.caption12),
            ),
        ],
      ],
    );
  }
}

/// 一种提问的图标和色调，按接口给的 key 取；不认识的按文字提问算。
(IconData, AppDataTint) _visualOf(String key) {
  if (key.contains('vision')) {
    return key.contains('follow')
        ? (Icons.forum_outlined, AppDataTint.blue)
        : (Icons.image_outlined, AppDataTint.teal);
  }
  if (key.contains('pro')) {
    return (Icons.auto_awesome_outlined, AppDataTint.pink);
  }
  return (Icons.chat_bubble_outline_rounded, AppDataTint.purple);
}

class _PriceTile extends StatelessWidget {
  const _PriceTile({required this.item, required this.balance});

  final WalletPriceItem item;
  final int? balance;

  @override
  Widget build(BuildContext context) {
    final known = balance;
    final affordable = known == null || item.cost <= known;
    final strong = affordable ? AppColors.ink : AppColors.textTertiary;
    final (icon, tint) = _visualOf(item.key);
    final times = known == null || item.cost <= 0 ? null : known ~/ item.cost;
    final tile = Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.br16,
        border: Border.all(color: AppColors.lineSoft),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AppDataIconChip(
                icon: icon,
                tint: tint,
                size: 32,
                muted: !affordable,
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body14Strong.copyWith(color: strong),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          SizedBox(
            height: 32,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${item.cost}',
                          style: AppText.displayNumber(size: 24, color: strong),
                        ),
                        TextSpan(text: ' 算力 / 次', style: AppText.body13),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (!affordable)
                  const _Shortage()
                else if (times != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('可问 $times 次', style: AppText.caption12),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s4),
          Text(
            item.desc,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12,
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: [
        item.title,
        '${item.cost} 算力 / 次',
        if (!affordable) '算力不够' else if (times != null) '可问 $times 次',
        item.desc,
      ].where((text) => text.isNotEmpty).join('，'),
      child: ExcludeSemantics(child: tile),
    );
  }
}

/// 算力不够问这一种：琥珀色圆点加文字。
class _Shortage extends StatelessWidget {
  const _Shortage();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.warning,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AppSpace.s4),
          Text(
            '算力不够',
            style: AppText.caption12.copyWith(color: AppColors.warning),
          ),
        ],
      ),
    );
  }
}
