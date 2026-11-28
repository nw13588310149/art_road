import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

DateTime? _parse(String raw) =>
    raw.isEmpty ? null : DateTime.tryParse(raw.replaceFirst(' ', 'T'));

/// 页头说明：「11月28日 周六」。
String admissionsDateCaption(String date) {
  final day = _parse(date);
  if (day == null) return '';
  return '${day.month}月${day.day}日 ${_weekdays[day.weekday - 1]}';
}

/// 一个时间相对 [today]（`yyyy-MM-dd`）的说法：今天 / 明天 / 昨天 / 11月30日，加上钟点。
({String day, String clock}) admissionsWhen(String time, String today) {
  final at = _parse(time);
  final base = _parse(today);
  if (at == null) return (day: '', clock: '');
  final clock =
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
  if (base == null) return (day: '${at.month}月${at.day}日', clock: clock);
  final days = DateTime(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime(base.year, base.month, base.day)).inDays;
  final day = switch (days) {
    0 => '今天',
    1 => '明天',
    -1 => '昨天',
    _ => '${at.month}月${at.day}日',
  };
  return (day: day, clock: clock);
}

/// 「今天 16:30」这样的一整句。
String admissionsWhenText(String time, String today) {
  final when = admissionsWhen(time, today);
  return [when.day, when.clock].where((t) => t.isNotEmpty).join(' ');
}

/// 学生的一行概括：「高一 · 素描」。
String admissionsLeadBrief(AdmissionsLead lead) =>
    [lead.grade, lead.subject].where((t) => t.isNotEmpty).join(' · ');

/// 跟进状态的圆点颜色：超时琥珀、已成交绿，其余灰。状态的文字写在旁边。
Color admissionsStateColor(AdmissionsLead lead) {
  if (lead.stage == 'won') return AppColors.success;
  if (lead.overdue) return AppColors.warning;
  if (lead.dueToday) return AppColors.ink;
  return AppColors.textPlaceholder;
}

/// 三轮沟通用了几轮：三个小圆点加「2/3 轮」。
class AdmissionsRounds extends StatelessWidget {
  const AdmissionsRounds({required this.used, super.key});

  final int used;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '沟通 $used / $admissionsMaxRounds 轮',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < admissionsMaxRounds; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < used ? AppColors.ink : AppColors.line,
              ),
            ),
          ],
          const SizedBox(width: AppSpace.s4),
          Text('$used/$admissionsMaxRounds 轮', style: AppText.caption12),
        ],
      ),
    );
  }
}

/// 线索列表里的一行：跟进时间、状态点、学生和家长、下一步，右边是阶段和沟通轮数。
class AdmissionsLeadRow extends StatelessWidget {
  const AdmissionsLeadRow({
    required this.lead,
    required this.today,
    required this.onTap,
    super.key,
  });

  final AdmissionsLead lead;
  final String today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final when = admissionsWhen(
      lead.closed ? lead.closedAt : lead.nextFollowUp,
      today,
    );
    final detail = [
      lead.guardian,
      lead.source,
      lead.campus,
    ].where((t) => t.isNotEmpty).join(' · ');
    final next = lead.closed
        ? lead.note
        : (lead.nextAction.isEmpty ? '' : '下一步：${lead.nextAction}');
    return AppPressable(
      onTap: onTap,
      semanticLabel: '${lead.name}，${admissionsStageLabel(lead.stage)}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 44,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(when.day, maxLines: 1, style: AppText.caption12),
                    if (!lead.closed && when.clock.isNotEmpty)
                      Text(when.clock, style: AppText.number(size: 13)),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, AppSpace.s12, 0),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: admissionsStateColor(lead),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: lead.name,
                        style: AppText.body14Strong,
                        children: [
                          TextSpan(
                            text: '  ${admissionsLeadBrief(lead)}',
                            style: AppText.caption12,
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body13,
                      ),
                    if (next.isNotEmpty || lead.overdue) ...[
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          children: [
                            if (lead.overdue)
                              TextSpan(
                                text: next.isEmpty ? '已超时' : '已超时 · ',
                                style: AppText.caption12.copyWith(
                                  color: AppColors.warning,
                                ),
                              ),
                            TextSpan(text: next),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption12,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s16),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 72),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      admissionsStageLabel(lead.stage),
                      style: AppText.body13.copyWith(
                        color: lead.closed
                            ? AppColors.textTertiary
                            : AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: AppSpace.s4),
                    AdmissionsRounds(used: lead.communicationCount),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: AppSpace.s8, top: 1),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.textPlaceholder,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 加载时占住和一行同样的位置。
class AdmissionsLeadRowSkeleton extends StatelessWidget {
  const AdmissionsLeadRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSkeleton(width: 36, height: 28),
        SizedBox(width: AppSpace.s24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeleton(width: 160, height: 16),
              SizedBox(height: AppSpace.s8),
              AppSkeleton(width: 260, height: 13),
              SizedBox(height: AppSpace.s8),
              AppSkeleton(width: 200, height: 12),
            ],
          ),
        ),
      ],
    ),
  );
}

/// 首屏的「下一位」：今天最该先跟进的那条线索，带这一屏唯一的主按钮；右边是今天
/// 还要跟进的另外两条。
class AdmissionsNextUp extends StatelessWidget {
  const AdmissionsNextUp({
    required this.lead,
    required this.others,
    required this.today,
    required this.wide,
    required this.onOpen,
    super.key,
  });

  final AdmissionsLead lead;
  final List<AdmissionsLead> others;
  final String today;
  final bool wide;
  final ValueChanged<AdmissionsLead> onOpen;

  @override
  Widget build(BuildContext context) {
    final when = admissionsWhenText(lead.nextFollowUp, today);
    final label = lead.overdue ? '下一位 · 已超时，原定 $when' : '下一位 · $when';
    final main = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppText.caption12.copyWith(
                  color: lead.overdue ? AppColors.danger : AppColors.textTertiary,
                ),
              ),
              const SizedBox(height: AppSpace.s4),
              Text.rich(
                TextSpan(
                  text: lead.name,
                  style: AppText.title16,
                  children: [
                    TextSpan(
                      text: '  ${admissionsLeadBrief(lead)}',
                      style: AppText.body13,
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                lead.nextAction.isEmpty
                    ? '第 ${lead.communicationCount + 1} 轮沟通'
                    : lead.nextAction,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.body13,
              ),
              const SizedBox(height: AppSpace.s8),
              AdmissionsRounds(used: lead.communicationCount),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.s16),
        AppButton(label: '去跟进', onTap: () => onOpen(lead)),
      ],
    );
    if (!wide || others.isEmpty) return main;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: main),
          const AppRule.vertical(gap: 49),
          SizedBox(
            width: AppPageBody.sideWidth(wide),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('今天还要跟进', style: AppText.caption12),
                for (final other in others.take(2))
                  AppPressable(
                    onTap: () => onOpen(other),
                    semanticLabel: '跟进${other.name}',
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  other.name,
                                  maxLines: 1,
                                  style: AppText.body14Strong,
                                ),
                                Text(
                                  other.nextAction,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.caption12,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpace.s8),
                          Text(
                            other.overdue
                                ? '超时'
                                : admissionsWhen(other.nextFollowUp, today).clock,
                            style: other.overdue
                                ? AppText.caption12.copyWith(
                                    color: AppColors.warning,
                                  )
                                : AppText.number(size: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 侧栏：转化漏斗、来源渠道、近 7 天的三个数。
class AdmissionsSidePanel extends StatelessWidget {
  const AdmissionsSidePanel({required this.overview, super.key});

  final AdmissionsOverview overview;

  @override
  Widget build(BuildContext context) {
    final top = overview.funnel.isEmpty ? 0 : overview.funnel.first.count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: '转化漏斗',
          note: '线索到成交 ${overview.conversionRate}%',
        ),
        const SizedBox(height: AppSpace.s8),
        for (final (index, step) in overview.funnel.indexed)
          _FunnelRow(
            step: step,
            ratio: top == 0 ? 0 : step.count / top,
            emphasis: index == overview.funnel.length - 1,
          ),
        const _Gap(),
        const AppSectionTitle(title: '来源渠道', note: '成交 / 线索'),
        const SizedBox(height: AppSpace.s4),
        for (final source in overview.sources)
          SizedBox(
            height: 36,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    source.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body14,
                  ),
                ),
                Text(
                  '${source.won} / ${source.total}',
                  style: AppText.number(size: 14),
                ),
              ],
            ),
          ),
        const _Gap(),
        const AppSectionTitle(title: '近 7 天'),
        AppStatRow(
          label: '新增线索',
          value: '${overview.weekNewLeads}',
          unit: '条',
        ),
        const AppRule(),
        AppStatRow(
          label: '记录沟通',
          value: '${overview.weekCommunications}',
          unit: '次',
        ),
        const AppRule(),
        AppStatRow(label: '成交', value: '${overview.weekWon}', unit: '人'),
      ],
    );
  }
}

class _FunnelRow extends StatelessWidget {
  const _FunnelRow({
    required this.step,
    required this.ratio,
    required this.emphasis,
  });

  final AdmissionsFunnelStep step;
  final double ratio;

  /// 最后一级（成交）是这张图的重点，用品牌紫；其余用中性灰。
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(step.label, style: AppText.body14)),
              Text('${step.count}', style: AppText.number(size: 14)),
            ],
          ),
          const SizedBox(height: AppSpace.s4),
          AppProgressBar(
            value: ratio,
            height: 4,
            color: emphasis ? AppColors.brand : AppColors.textPlaceholder,
            trackColor: AppColors.lineSoft,
          ),
        ],
      ),
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
    child: AppRule(),
  );
}

/// 校长看的招生老师工作情况。
class AdmissionsOwnerTable extends StatelessWidget {
  const AdmissionsOwnerTable({required this.owners, super.key});

  final List<AdmissionsOwnerStat> owners;

  @override
  Widget build(BuildContext context) {
    return AppDataTable(
      semanticLabel: '招生老师工作情况',
      columns: const [
        AppTableColumn('招生老师', flex: 2),
        AppTableColumn('负责', numeric: true),
        AppTableColumn('跟进中', numeric: true),
        AppTableColumn('近 7 天沟通', flex: 2, numeric: true),
        AppTableColumn('约到访', numeric: true),
        AppTableColumn('成交', numeric: true),
        AppTableColumn('超时', numeric: true),
      ],
      rows: [
        for (final owner in owners)
          AppTableRow([
            owner.name,
            '${owner.leads}',
            '${owner.open}',
            '${owner.communications}',
            '${owner.visits}',
            '${owner.won}',
            '${owner.overdue}',
          ]),
      ],
    );
  }
}
