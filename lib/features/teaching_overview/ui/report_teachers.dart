import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/ui/ui.dart';
import '../../artworks/data/artwork_models.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import '../state/teaching_report_stats.dart';
import 'report_parts.dart';

/// 老师履职 / 本组老师的科目筛选，放在页头下面。
class TeacherSubjectFilter extends ConsumerWidget {
  const TeacherSubjectFilter({required this.request, super.key});

  final TeachingRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subjects = ref.watch(
      teacherTableProvider(request).select((table) => table?.subjects),
    );
    if (subjects == null || subjects.length < 2) return const SizedBox.shrink();
    final subject = ref.watch(
      teacherTableQueryProvider(request).select((query) => query.subject),
    );
    return AppFilterBar<String>(
      items: [
        const AppFilterItem(value: '', label: '全部科目'),
        for (final name in subjects) AppFilterItem(value: name, label: name),
      ],
      value: subject,
      onChanged: ref
          .read(teacherTableQueryProvider(request).notifier)
          .setSubject,
    );
  }
}

/// 履职表（Sliver）：一位老师一行，七项（组长五项）指标，按需构建；校长点一行打开老师档案。
class TeacherTableSliver extends ConsumerWidget {
  const TeacherTableSliver({
    required this.request,
    required this.onOpenTeacher,
    super.key,
  });

  final TeachingRequest request;

  /// 为空时行不可点（组长看本组老师）。
  final ValueChanged<String>? onOpenTeacher;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final table = ref.watch(teacherTableProvider(request));
    if (table == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final query = ref.watch(teacherTableQueryProvider(request));
    final notifier = ref.read(teacherTableQueryProvider(request).notifier);
    final sortMetric = table.metrics
        .where((metric) => metric.key == query.sort)
        .firstOrNull;
    final open = onOpenTeacher;
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: '履职概览',
          note: [
            if (query.subject.isEmpty)
              '${table.total} 位老师'
            else
              '${query.subject} ${table.rows.length} 位',
            if (open != null) '点一行查看老师档案',
          ].join(' · '),
          trailing: Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Builder(
                  builder: (anchor) => AppPlainButton(
                    label: sortMetric == null ? '默认顺序' : '按${sortMetric.label}',
                    icon: Icons.unfold_more_rounded,
                    semanticLabel:
                        '排序，当前${sortMetric == null ? '默认顺序' : '按${sortMetric.label}'}',
                    onTap: () async {
                      final picked = await showAppMenu<String>(
                        context: anchor,
                        width: 200,
                        selected: query.sort,
                        items: [
                          const AppMenuItem(value: '', label: '默认顺序'),
                          for (final metric in table.metrics)
                            AppMenuItem(
                              value: metric.key,
                              label: '按${metric.label}',
                            ),
                        ],
                      );
                      if (picked != null) notifier.setSort(picked);
                    },
                  ),
                ),
                if (sortMetric != null)
                  AppIconAction(
                    icon: query.descending
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 18,
                    semanticLabel: query.descending
                        ? '从高到低，点一下改为从低到高'
                        : '从低到高，点一下改为从高到低',
                    onTap: notifier.toggleDirection,
                  ),
              ],
            ),
          ),
        ),
        Text(
          '点评及时率与签到为近 7 天；作品任务、批改率与点评质量为近 30 天；成绩变化对比最近两次模考。',
          style: AppText.caption12,
        ),
        const SizedBox(height: AppSpace.s12),
      ],
    );
    if (table.rows.isEmpty) {
      return SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            const SizedBox(
              height: 200,
              child: AppEmptyState(
                icon: Icons.person_search_outlined,
                title: '暂无履职数据',
                description: '换个科目看看',
              ),
            ),
          ],
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: heading),
        AppDataTableSliver(
          tappable: open != null,
          columns: [
            const AppTableColumn('老师', flex: 2),
            for (final metric in table.metrics)
              AppTableColumn(metric.label, numeric: true),
          ],
          rowCount: table.rows.length,
          rowBuilder: (index) {
            final row = table.rows[index];
            return AppTableRow(
              [
                _TeacherName(
                  name: teachingText(row['name']),
                  subject: teachingText(row['subject']),
                ),
                for (final metric in table.metrics)
                  reportValue(row[metric.key], metric.unit),
              ],
              onTap: open == null ? null : () => open(teachingText(row['id'])),
            );
          },
        ),
      ],
    );
  }
}

class _TeacherName extends StatelessWidget {
  const _TeacherName({required this.name, required this.subject});

  final String name;
  final String subject;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.body14Strong,
        ),
        if (subject.isNotEmpty)
          Text(
            ArtSubject.tryParse(subject)?.label ?? subject,
            maxLines: 1,
            style: AppText.caption12,
          ),
      ],
    );
  }
}

/// 老师档案 / 我的履职：主栏是三个关键数、近 7 天点评及时率和点评样本，侧栏是其余指标、
/// 点评质量和课堂签到。
class TeacherProfileView extends StatelessWidget {
  const TeacherProfileView({
    required this.profile,
    required this.wide,
    required this.onOpenWork,
    super.key,
  });

  final TeacherProfile profile;
  final bool wide;
  final ValueChanged<ArtworkSummary> onOpenWork;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    final due = p.metric('dueThisWeek');
    final onTime = p.metric('onTimeThisWeek');
    return ReportColumns(
      wide: wide,
      main: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportMetricStrip(
            items: [
              ReportMetric(
                label: '点评及时率',
                value: reportValue(p.metric('timely'), '%'),
                caption: due is num && due > 0
                    ? '近 7 天 · 按时 ${reportNumber(onTime)} / ${reportNumber(due)} 份'
                    : '近 7 天',
              ),
              ReportMetric(
                label: '签到准时率',
                value: reportValue(p.metric('punctual'), '%'),
                caption: '近 7 天',
              ),
              ReportMetric(
                label: '批改率',
                value: reportValue(p.metric('taskReviewRate'), '%'),
                caption: '近 30 天布置的作品任务',
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),
          Text('只统计本人的点评记录，缺少样本时显示「—」。', style: AppText.caption12),
          const ReportSectionGap(),
          ReportLineSection(
            title: '点评及时率',
            note: '近 7 天 · 没有到期作品的一天不画点',
            columnLabel: '点评及时率',
            percent: true,
            points: [
              for (final point in p.trend)
                (
                  label: reportShortDate(point.date),
                  detail: point.date,
                  value: point.value,
                ),
            ],
          ),
          const ReportSectionGap(),
          AppSectionTitle(
            title: '点评样本',
            note: p.reviews.isEmpty ? '' : '最近已点评的作品 · 点一行查看原作和点评依据',
          ),
          const SizedBox(height: AppSpace.s4),
          if (p.reviews.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
              child: Text('近期还没有已点评的作品', style: AppText.body13),
            )
          else ...[
            const AppRule(),
            for (final work in p.reviews)
              ReportWorkRow(work: work, onTap: () => onOpenWork(work)),
          ],
        ],
      ),
      side: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppSectionTitle(title: '其他指标'),
          const SizedBox(height: AppSpace.s4),
          const AppRule(),
          for (final (label, key, unit, caption) in [
            (
              '点评质量',
              'quality',
              '星',
              '组长质量评价 ${reportNumber(p.metric('qualitySampleCount') ?? 0)} 条',
            ),
            ('作品任务', 'taskCount', '个', '近 30 天布置'),
            ('成绩变化', 'scoreChange', '分', '最近两次模考的本科均分'),
            ('调分率', 'adjustRate', '%', '组长复核时调整分数的比例'),
          ]) ...[
            AppStatRow(
              label: label,
              caption: caption,
              value: key == 'scoreChange'
                  ? reportChange(p.metric(key))
                  : reportNumber(p.metric(key)),
              unit: p.metric(key) == null ? '' : unit,
            ),
            const AppRule(),
          ],
          const SizedBox(height: AppSpace.s24),
          AppSectionTitle(
            title: '点评写法',
            note:
                '近 30 天 ${reportNumber(p.metric('reviewSampleCount') ?? 0)} 份',
          ),
          const SizedBox(height: AppSpace.s4),
          const AppRule(),
          for (final (label, key, unit) in [
            ('评语字数', 'commentLength', '字'),
            ('批注率', 'annotationRate', '%'),
            ('分项填写率', 'dimensionRate', '%'),
          ]) ...[
            AppStatRow(
              label: label,
              value: reportNumber(p.metric(key)),
              unit: p.metric(key) == null ? '' : unit,
            ),
            const AppRule(),
          ],
          const SizedBox(height: AppSpace.s24),
          AppSectionTitle(
            title: '课堂签到',
            note: p.signs.isEmpty ? '' : '最近 ${p.signs.length} 节',
          ),
          const SizedBox(height: AppSpace.s4),
          if (p.signs.isEmpty)
            Text('近 30 天没有课', style: AppText.body13)
          else ...[
            const AppRule(),
            for (final sign in p.signs) ...[
              _SignRow(sign: sign),
              const AppRule(),
            ],
          ],
        ],
      ),
    );
  }
}

class _SignRow extends StatelessWidget {
  const _SignRow({required this.sign});

  final TeachingSign sign;

  @override
  Widget build(BuildContext context) {
    final signed = sign.time.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${reportShortDate(sign.date)} ${sign.course}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body14,
                ),
                Text('开课 ${sign.start}', style: AppText.caption12),
              ],
            ),
          ),
          Text(
            signed ? '签到 ${_clock(sign.time)}' : '未签到',
            style: AppText.body13.copyWith(
              color: signed ? AppColors.textSecondary : AppColors.warning,
            ),
          ),
        ],
      ),
    );
  }

  /// `2026-11-30 08:25:00` 或 `08:25` → `08:25`。
  static String _clock(String time) {
    final match = RegExp(r'\d{2}:\d{2}').firstMatch(time);
    return match?.group(0) ?? time;
  }
}
