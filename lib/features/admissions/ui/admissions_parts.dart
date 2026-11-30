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

/// 家长和怎么联系上：「叶先生 · 13909310025 · 老生转介绍」。
String admissionsContactLine(AdmissionsLead lead) => [
  lead.guardian,
  lead.mobile,
  lead.source,
].where((t) => t.isNotEmpty).join(' · ');

/// 「已沟通 1 次，还能沟通 2 次」：当前负责人这一轮的次数。
String admissionsRoundsText(AdmissionsLead lead) {
  final used = lead.usedRounds.clamp(0, admissionsMaxRounds);
  final left = admissionsMaxRounds - used;
  if (used == 0) return '还没沟通，可以沟通 $admissionsMaxRounds 次';
  if (left == 0) return '已沟通 $admissionsMaxRounds 次，次数用完了';
  return '已沟通 $used 次，还能沟通 $left 次';
}

/// 线索按「该什么时候联系」分成的组，清单里按这个顺序排。
enum AdmissionsGroup {
  overdue('已超时', '原定的联系时间已经过了'),
  today('今天', '约好今天联系'),
  later('之后', '还没到约定的时间'),
  pool('公共池', '沟通 3 次仍未报名，等待认领'),
  paused('暂缓', '家长暂时不考虑，到时间会提醒回访'),
  closed('已结束', '已报名或已标记无效');

  const AdmissionsGroup(this.title, this.note);

  final String title;
  final String note;
}

AdmissionsGroup admissionsGroupOf(AdmissionsLead lead) {
  if (lead.closed) return AdmissionsGroup.closed;
  if (lead.inPool) return AdmissionsGroup.pool;
  if (lead.stage == 'paused') return AdmissionsGroup.paused;
  if (lead.overdue) return AdmissionsGroup.overdue;
  if (lead.dueToday) return AdmissionsGroup.today;
  return AdmissionsGroup.later;
}

/// 跟进状态的圆点颜色：超时琥珀、已成交绿、今天要联系墨色，其余灰。状态的文字写在组名里。
Color admissionsStateColor(AdmissionsLead lead) {
  if (lead.stage == 'won') return AppColors.success;
  if (lead.overdue) return AppColors.warning;
  if (lead.dueToday) return AppColors.ink;
  return AppColors.textPlaceholder;
}

/// 清单里的一组：组名、一句说明，下面是这一组的线索。
class AdmissionsGroupTitle extends StatelessWidget {
  const AdmissionsGroupTitle({
    required this.group,
    required this.count,
    super.key,
  });

  final AdmissionsGroup group;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s20, bottom: AppSpace.s8),
      child: Text.rich(
        TextSpan(
          text: '${group.title} $count',
          style: AppText.body14Strong.copyWith(
            color: group == AdmissionsGroup.overdue
                ? AppColors.warning
                : AppColors.ink,
          ),
          children: [
            TextSpan(text: '   ${group.note}', style: AppText.caption12),
          ],
        ),
      ),
    );
  }
}

/// 线索清单里的一行：学生、家长电话、下一步；右边是什么时候联系和已沟通几次。整行打开详情。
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
    final contact = admissionsContactLine(lead);
    final next = switch (lead) {
      _ when lead.closed => lead.note,
      _ when lead.inPool => '认领后由你继续跟进，可以再沟通 $admissionsMaxRounds 次',
      _ => lead.nextAction.isEmpty ? '' : '下一步：${lead.nextAction}',
    };
    final when = lead.closed
        ? admissionsWhenText(lead.closedAt, today)
        : admissionsWhenText(lead.nextFollowUp, today);
    final stage = admissionsStageLabel(lead.stage);
    final rounds = lead.closed || lead.inPool
        ? stage
        : '$stage · 沟通 ${lead.usedRounds}/$admissionsMaxRounds 次';
    return AppPressable(
      onTap: onTap,
      semanticLabel:
          '${lead.name}，$stage'
          '${when.isEmpty ? '' : '，${lead.closed ? '' : '联系时间'}$when'}',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 6, AppSpace.s12, 0),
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
                    if (contact.isNotEmpty)
                      Text(
                        contact,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body13,
                      ),
                    if (next.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(next, maxLines: 2, style: AppText.caption12),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s16),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 96),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (when.isNotEmpty)
                      Text(
                        when,
                        style: AppText.number(size: 13).copyWith(
                          color: lead.overdue
                              ? AppColors.warning
                              : (lead.closed
                                    ? AppColors.textTertiary
                                    : AppColors.ink),
                        ),
                      ),
                    const SizedBox(height: 2),
                    Text(rounds, style: AppText.caption12),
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
    padding: EdgeInsets.symmetric(vertical: AppSpace.s12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
        SizedBox(width: AppSpace.s24),
        AppSkeleton(width: 72, height: 28),
      ],
    ),
  );
}
