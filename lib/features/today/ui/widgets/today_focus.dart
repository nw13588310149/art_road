import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/today_models.dart';
import '../today_select.dart';
import '../today_style.dart';
import 'today_checklist.dart';

typedef _FocusView = ({
  TodayStep? step,
  String reason,
  bool busy,
  bool allDone,
});

bool _sameFocus(_FocusView a, _FocusView b) =>
    a.reason == b.reason &&
    a.busy == b.busy &&
    a.allDone == b.allDone &&
    (a.step == null || b.step == null
        ? a.step == b.step
        : sameTodayStep(a.step!, b.step!));

/// 下一步：这一屏唯一的主按钮。
///
/// 一句「下一步」或「先做这件」，24 号写这件事，下面一句为什么先做它，然后是去做的
/// 主按钮和「怎么做」。要本人打勾的事，名称左边就是打勾的圆圈。这件事不再在清单里
/// 重复出现。
class TodayFocus extends ConsumerWidget {
  const TodayFocus({
    required this.onAct,
    required this.onShow,
    required this.onToggle,
    super.key,
  });

  final ValueChanged<TodayStep> onAct;
  final ValueChanged<TodayStep> onShow;
  final ValueChanged<TodayStep> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref
        .watch(
          todaySlice<_FocusView>((state) {
            final board = state.board;
            final step = board?.focus;
            return (
              step: step,
              reason: board?.focusReason ?? '',
              busy: step != null && state.busy.contains(step.id),
              allDone: board?.summary.allDone ?? false,
            );
          }, _sameFocus),
        )
        .value;
    final step = view.step;
    if (step == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('下一步', style: AppText.caption12Strong),
          const SizedBox(height: AppSpace.s8),
          Text(
            view.allDone ? '今天的安排都完成了' : '今天没有需要处理的事',
            style: AppText.title24,
          ),
          const SizedBox(height: AppSpace.s4),
          Text('可以休息一下，或者提前看看明天的安排。', style: AppText.body14),
        ],
      );
    }
    final overdue = step.status == TodayStepStatus.overdue;
    final reason = view.reason.isNotEmpty ? view.reason : step.detail;
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(overdue ? '先做这件' : '下一步', style: AppText.caption12Strong),
              if (step.timeRange.isNotEmpty) ...[
                const SizedBox(width: AppSpace.s8),
                Text(
                  step.timeRange,
                  style: AppText.number(
                    size: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (overdue) ...[
                const SizedBox(width: AppSpace.s12),
                const Flexible(
                  child: TodayStatusDot(color: TodayPalette.bad, label: '已超时'),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (step.manual) ...[
                SizedBox(
                  width: 44,
                  height: 44,
                  child: TodayStatusMark(
                    step: step,
                    enabled: !view.busy,
                    onTap: () => onToggle(step),
                  ),
                ),
                const SizedBox(width: AppSpace.s4),
              ],
              Expanded(
                child: Padding(
                  // 和 44 高的圆圈居中对齐。
                  padding: EdgeInsets.only(top: step.manual ? 6 : 0),
                  child: Text(
                    step.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.title24,
                  ),
                ),
              ),
            ],
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s4),
            Text(
              reason,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.body14.copyWith(color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: AppSpace.s16),
          Row(
            children: [
              AppButton(
                label: step.action?.label ?? '打勾',
                enabled: !view.busy,
                onTap: () => onAct(step),
              ),
              const SizedBox(width: AppSpace.s8),
              AppPlainButton(
                label: '怎么做',
                semanticLabel: '怎么做：${step.title}',
                onTap: () => onShow(step),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
