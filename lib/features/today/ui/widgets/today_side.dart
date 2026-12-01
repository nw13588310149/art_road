import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/today_models.dart';
import '../today_select.dart';

/// 侧栏最上面：今天做到哪了。一个进度环、一个 32 号的数和连续天数。
class TodayProgressSummary extends ConsumerWidget {
  const TodayProgressSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref
        .watch(todayBoardSlice((board) => board.summary, sameTodaySummary))
        ?.value;
    if (summary == null) return const SizedBox.shrink();
    final ratio = summary.total == 0 ? 0.0 : summary.done / summary.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('今日进度', style: AppText.caption12Strong),
        const SizedBox(height: AppSpace.s12),
        Semantics(
          container: true,
          label:
              '今日进度，已完成 ${summary.done} 件，共 ${summary.total} 件，'
              '完成 ${(ratio * 100).round()}%',
          child: ExcludeSemantics(
            child: Row(
              children: [
                AppProgressRing(value: ratio, size: 56, color: AppColors.ink),
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: '${summary.done}',
                          style: AppText.displayNumber(),
                          children: [
                            TextSpan(
                              text: ' / ${summary.total}',
                              style: AppText.number(
                                size: 14,
                                color: AppColors.textTertiary,
                              ),
                            ),
                            TextSpan(text: ' 件', style: AppText.caption12),
                          ],
                        ),
                      ),
                      if (summary.streakDays > 0)
                        Text(
                          '已${summary.streakLabel} ${summary.streakDays} 天',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption12,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 这个身份今天最该知道的几个数，一行一个，点开直达对应的地方。
class TodayHighlights extends ConsumerWidget {
  const TodayHighlights({required this.onOpen, super.key});

  final ValueChanged<TodayAction> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items =
        ref
            .watch(
              todayBoardSlice(
                (board) => board.highlights.take(4).toList(),
                sameTodayHighlights,
              ),
            )
            ?.value ??
        const <TodayHighlight>[];
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in items) ...[
          const AppRule(),
          _Highlight(item: item, onOpen: onOpen),
        ],
      ],
    );
  }
}

class _Highlight extends StatelessWidget {
  const _Highlight({required this.item, required this.onOpen});

  final TodayHighlight item;
  final ValueChanged<TodayAction> onOpen;

  @override
  Widget build(BuildContext context) {
    final action = item.action;
    final percent = item.unit == '%';
    return AppStatRow(
      label: item.label,
      value: percent ? '${item.value}%' : item.value,
      unit: percent ? '' : item.unit,
      caption: item.caption,
      onTap: action == null ? null : () => onOpen(action),
    );
  }
}
