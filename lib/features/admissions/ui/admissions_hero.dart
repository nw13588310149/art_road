import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import 'admissions_parts.dart';

/// 招生老师「招生工作台」的头图：日期、标题、今天待联系的摘要、下一位的沟通进度环，
/// 右侧「下一位要联系」焦点卡。校长和管理员只读的「招生数据」不用头图。
class AdmissionsHero extends StatelessWidget {
  const AdmissionsHero({
    required this.overview,
    required this.next,
    required this.refreshing,
    required this.onRefresh,
    required this.onOpen,
    super.key,
  });

  final AdmissionsOverview overview;

  /// 下一位要联系的人；今天都联系完了时为空。
  final AdmissionsLead? next;
  final bool refreshing;
  final VoidCallback onRefresh;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final due = overview.overdueCount + overview.dueTodayCount;
    final line = due == 0
        ? '今天要联系的都联系完了。'
        : '今日待联系 $due 位'
              '${overview.overdueCount > 0 ? '，其中超时 ${overview.overdueCount} 位' : ''}。';

    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                AppDataHeroPill(
                  icon: Icons.calendar_today_outlined,
                  label: admissionsDateCaption(overview.date),
                ),
                const SizedBox(width: AppSpace.s8),
                AppDataGlassIconButton(
                  icon: Icons.refresh_rounded,
                  label: '刷新招生数据',
                  enabled: !refreshing,
                  onTap: onRefresh,
                ),
                if (overview.overdueCount > 0) ...[
                  const SizedBox(width: AppSpace.s8),
                  AppDataHeroPill(
                    icon: Icons.error_outline_rounded,
                    label: '${overview.overdueCount} 位已超时',
                    alert: true,
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Text(
              '招生工作台',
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
          ],
        ),
        ring: (narrow) => _ring(narrow),
        focus: (_) => _focus(),
      ),
    );
  }

  Widget _ring(bool narrow) {
    final size = narrow
        ? AppDataLook.narrowRingSize
        : AppDataLook.wideRingSize;
    final lead = next;
    if (lead != null) {
      final used = lead.usedRounds.clamp(0, admissionsMaxRounds);
      final ratio = used / admissionsMaxRounds;
      return AppDataHeroRing(
        caption: '沟通进度',
        primary: '$used',
        secondary: ' / $admissionsMaxRounds',
        ratio: ratio,
        size: size,
        semanticLabel:
            '下一位沟通进度，已沟通 $used 次，共 $admissionsMaxRounds 次',
      );
    }
    final rate = overview.conversionRate;
    return AppDataHeroRing(
      caption: '成交率',
      primary: '$rate',
      secondary: '%',
      ratio: (rate / 100).clamp(0.0, 1.0),
      size: size,
      semanticLabel: '线索到成交转化率 $rate%',
    );
  }

  Widget _focus() {
    final lead = next;
    if (lead != null) {
      final when = admissionsWhenText(lead.nextFollowUp, overview.date);
      final todo = lead.nextAction.isEmpty
          ? admissionsRoundLabel(lead.usedRounds + 1)
          : lead.nextAction;
      return AppDataFocusCard(
        tag: '下一位要联系',
        urgent: lead.overdue,
        trailing: when,
        icon: Icons.phone_forwarded_outlined,
        tint: lead.overdue ? AppDataTint.amber : AppDataTint.pink,
        title: lead.name,
        reason: lead.overdue ? '已超时，原定 $when' : todo,
        primaryLabel: '去跟进',
        onPrimary: () => onOpen(lead.id),
      );
    }
    return const AppDataFocusCard(
      empty: true,
      icon: Icons.check_rounded,
      tint: AppDataTint.teal,
      title: '今天要联系的都联系完了',
      reason: '新线索和约好的回访到时间会出现在这里。',
    );
  }
}
