import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import 'admissions_parts.dart';

/// 招生页头图：日期、标题、摘要、沟通/转化进度环，右侧「下一位要联系」焦点卡。
class AdmissionsHero extends StatelessWidget {
  const AdmissionsHero({
    required this.overview,
    required this.teacher,
    required this.next,
    required this.refreshing,
    required this.onRefresh,
    required this.onOpen,
    super.key,
  });

  final AdmissionsOverview overview;
  final bool teacher;
  final AdmissionsLead? next;
  final bool refreshing;
  final VoidCallback onRefresh;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final due = overview.overdueCount + overview.dueTodayCount;
    final title = teacher ? '招生工作台' : '招生数据';
    final line = teacher
        ? (due == 0
              ? '今天要联系的都联系完了。'
              : '今日待联系 $due 位'
                    '${overview.overdueCount > 0 ? '，其中超时 ${overview.overdueCount} 位' : ''}。')
        : '全部线索 ${overview.total} 条，近 7 日成交 ${overview.weekWon} 人。';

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
                if (!teacher) ...[
                  const SizedBox(width: AppSpace.s8),
                  const AppDataHeroPill(
                    icon: Icons.visibility_outlined,
                    label: '只读',
                  ),
                ],
                if (teacher && overview.overdueCount > 0) ...[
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
              title,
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
    if (teacher && lead != null) {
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
    if (teacher && lead != null) {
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
    if (teacher) {
      return const AppDataFocusCard(
        empty: true,
        icon: Icons.check_rounded,
        tint: AppDataTint.teal,
        title: '今天要联系的都联系完了',
        reason: '新线索和约好的回访到时间会出现在这里。',
      );
    }
    final overdue = overview.overdueCount;
    return AppDataFocusCard(
      empty: true,
      icon: overdue > 0
          ? Icons.notification_important_outlined
          : Icons.insights_outlined,
      tint: overdue > 0 ? AppDataTint.amber : AppDataTint.purple,
      title: overdue > 0 ? '有 $overdue 位跟进已超时' : '招生数据一览',
      reason: overdue > 0
          ? '可在列表里查看超时线索和各招生老师的跟进情况'
          : '可查看转化漏斗、来源和各招生老师的跟进情况',
    );
  }
}
