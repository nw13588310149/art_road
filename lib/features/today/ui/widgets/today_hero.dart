import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/today_models.dart';
import '../today_style.dart';

/// 页面顶部的头图：问候、今天的进度环，以及下一步该做什么。
///
/// 品牌紫渐变底上只放三样东西——左边一句话说清今天还剩多少，中间一个进度环，
/// 右边一张白卡片写着现在最该做的那件事和一个直达的按钮。
class TodayHero extends StatelessWidget {
  const TodayHero({
    required this.board,
    required this.greeting,
    required this.dateLabel,
    required this.refreshing,
    required this.onRefresh,
    required this.onAct,
    required this.onShow,
    super.key,
  });

  final TodayBoard board;
  final String greeting;
  final String dateLabel;
  final bool refreshing;
  final VoidCallback onRefresh;

  /// 去做下一步。
  final ValueChanged<TodayStep> onAct;

  /// 看下一步怎么做。
  final ValueChanged<TodayStep> onShow;

  @override
  Widget build(BuildContext context) {
    final summary = board.summary;
    final String line;
    if (summary.total == 0) {
      line = '今天没有安排，可以给自己加几件事。';
    } else if (summary.allDone) {
      line = '今天的 ${summary.total} 件事都完成了。';
    } else {
      line =
          '今天共 ${summary.total} 件事，已完成 ${summary.done} 件，'
          '还有 ${summary.remaining} 件没做。';
    }
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Semantics(
          container: true,
          label: board.title,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  AppDataHeroPill(
                    icon: Icons.calendar_today_outlined,
                    label: dateLabel,
                  ),
                  const SizedBox(width: AppSpace.s8),
                  AppDataGlassIconButton(
                    icon: Icons.refresh_rounded,
                    label: '刷新今日内容',
                    enabled: !refreshing,
                    onTap: onRefresh,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Text(
                greeting,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.title24.copyWith(color: AppColors.onBrand),
              ),
              const SizedBox(height: AppSpace.s4),
              Text(
                line,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.body14.copyWith(
                  color: AppColors.onBrand.withValues(alpha: 0.86),
                ),
              ),
              const SizedBox(height: AppSpace.s12),
              Wrap(
                spacing: AppSpace.s8,
                runSpacing: AppSpace.s8,
                children: [
                  if (summary.streakDays > 0)
                    AppDataHeroPill(
                      icon: Icons.local_fire_department_outlined,
                      label: '已${summary.streakLabel} ${summary.streakDays} 天',
                    ),
                  if (summary.overdue > 0)
                    AppDataHeroPill(
                      icon: Icons.error_outline_rounded,
                      label: '${summary.overdue} 件已超时',
                      alert: true,
                    ),
                ],
              ),
            ],
          ),
        ),
        ring: (narrow) {
          final ratio = summary.total == 0
              ? 0.0
              : summary.done / summary.total;
          return AppDataHeroRing(
            caption: '今日进度',
            primary: '${summary.done}',
            secondary: ' / ${summary.total}',
            ratio: ratio,
            size: narrow
                ? AppDataLook.narrowRingSize
                : AppDataLook.wideRingSize,
            semanticLabel:
                '今日进度，已完成 ${summary.done} 件，共 ${summary.total} 件，'
                '完成 ${(ratio * 100).round()}%',
          );
        },
        focus: (_) => _NextStep(
          step: board.focus,
          reason: board.focusReason,
          allDone: summary.allDone,
          onAct: onAct,
          onShow: onShow,
        ),
      ),
    );
  }
}

/// 「下一步」：浮在渐变底上的一张白卡片，只写一件事。
class _NextStep extends StatelessWidget {
  const _NextStep({
    required this.step,
    required this.reason,
    required this.allDone,
    required this.onAct,
    required this.onShow,
  });

  final TodayStep? step;
  final String reason;
  final bool allDone;
  final ValueChanged<TodayStep> onAct;
  final ValueChanged<TodayStep> onShow;

  @override
  Widget build(BuildContext context) {
    final current = step;
    if (current == null) {
      return AppDataFocusCard(
        empty: true,
        icon: allDone
            ? Icons.check_rounded
            : Icons.event_available_outlined,
        tint: AppDataTint.teal,
        title: allDone ? '今天的安排都完成了' : '今天没有需要处理的事',
        reason: '可以休息一下，或者提前看看明天的安排。',
      );
    }
    final overdue = current.status == TodayStepStatus.overdue;
    return AppDataFocusCard(
      tag: overdue ? '先做这件' : '下一步',
      urgent: overdue,
      trailing: current.timeRange.isNotEmpty ? current.timeRange : null,
      icon: todayStepIcon(current.kind),
      tint: todayStepTint(current.kind),
      title: current.title,
      reason: reason,
      primaryLabel: current.action?.label ?? '打勾',
      onPrimary: () => onAct(current),
      secondaryLabel: '怎么做',
      onSecondary: () => onShow(current),
    );
  }
}
