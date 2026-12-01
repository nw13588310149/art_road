import 'package:flutter/material.dart';

import '../../../../core/art/art_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../data/study_logic.dart';
import '../../data/study_models.dart';
import '../../state/staff_study_stats.dart';
import '../student/student_study_parts.dart';
import '../widgets/study_common.dart';

/// 这场考试、这一科的一行概况：平均分是这一屏的大数字，旁边是最高、最低和中位数。
class StaffHeadline extends StatelessWidget {
  const StaffHeadline({
    required this.exam,
    required this.stats,
    this.loading = false,
    super.key,
  });

  final TeacherExam exam;
  final StaffStudyStats stats;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final summary = stats.summary;
    final meta = [
      studyDateText(exam.examTime),
      '${loading ? exam.participantCount : summary.count} 人参考',
      stats.subjectLabel,
    ].join(' · ');
    if (loading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(meta, style: AppText.caption12),
          const SizedBox(height: AppSpace.s8),
          const AppSkeleton(width: 280, height: 40),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(meta, style: AppText.caption12),
        const SizedBox(height: AppSpace.s8),
        Wrap(
          spacing: AppSpace.s32,
          runSpacing: AppSpace.s16,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            _Metric(
              label: '平均分',
              value: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: formatScore(summary.average),
                      style: AppText.displayNumber(),
                    ),
                    if (stats.fullScore != null)
                      TextSpan(
                        text: ' / ${formatScore(stats.fullScore)} 分',
                        style: AppText.body13,
                      ),
                  ],
                ),
              ),
            ),
            IntrinsicHeight(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Metric(label: '最高分', value: _score(summary.max)),
                  const AppRule.vertical(gap: AppSpace.s32 + 1),
                  _Metric(label: '最低分', value: _score(summary.min)),
                  const AppRule.vertical(gap: AppSpace.s32 + 1),
                  _Metric(label: '中位数', value: _score(summary.median)),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  static Widget _score(double? value) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: formatScore(value), style: AppText.number(size: 20)),
        if (value != null) TextSpan(text: ' 分', style: AppText.caption12),
      ],
    ),
    maxLines: 1,
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppText.caption12),
        const SizedBox(height: AppSpace.s4),
        value,
      ],
    );
  }
}

/// 各科成绩：一科一行，整行点开那一科的分布与排名，再点一次回到总分。
class StaffSubjectTable extends StatelessWidget {
  const StaffSubjectTable({
    required this.subjects,
    required this.selectedSubject,
    required this.onSelect,
    super.key,
  });

  final List<StaffSubjectStat> subjects;
  final String selectedSubject;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: '各科成绩',
          note: selectedSubject.isEmpty
              ? '点一科查看它的分布与排名'
              : '再点$selectedSubject回到总分',
        ),
        const SizedBox(height: AppSpace.s4),
        AppDataTable(
          semanticLabel: '各科成绩',
          columns: const [
            AppTableColumn('科目', flex: 3),
            AppTableColumn('平均分', flex: 4, numeric: true),
            AppTableColumn('得分率', flex: 2, numeric: true),
            AppTableColumn('最高', flex: 2, numeric: true),
            AppTableColumn('最低', flex: 2, numeric: true),
            AppTableColumn('A 档', flex: 2, numeric: true),
          ],
          rows: [
            for (final item in subjects)
              AppTableRow(
                [
                  item.subject.subjectName,
                  StudyScoreCell(
                    score: item.summary.average,
                    maxScore: item.subject.fullScore,
                  ),
                  studyPercentText(item.rate),
                  formatScore(item.summary.max),
                  formatScore(item.summary.min),
                  '${item.topCount} 人',
                ],
                emphasis: item.subject.subjectName == selectedSubject,
                onTap: () => onSelect(
                  item.subject.subjectName == selectedSubject
                      ? ''
                      : item.subject.subjectName,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// 校区对比（侧栏）：各校区平均分，下面一行人数和最高分，右边和全体平均比高低。
class StaffCampusList extends StatelessWidget {
  const StaffCampusList({
    required this.groups,
    required this.overallAverage,
    required this.subjectLabel,
    super.key,
  });

  final List<GroupStat> groups;
  final double? overallAverage;
  final String subjectLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(title: '校区对比', note: '$subjectLabel均分'),
        const SizedBox(height: AppSpace.s4),
        const AppRule(),
        if (groups.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
            child: Text('学生档案填写所属校区后会按校区统计', style: AppText.body13),
          )
        else
          for (final group in groups) ...[
            _CampusRow(group: group, overallAverage: overallAverage),
            const AppRule(),
          ],
      ],
    );
  }
}

class _CampusRow extends StatelessWidget {
  const _CampusRow({required this.group, required this.overallAverage});

  final GroupStat group;
  final double? overallAverage;

  @override
  Widget build(BuildContext context) {
    final average = group.average;
    final overall = overallAverage;
    final delta = average == null || overall == null
        ? null
        : roundTo(average - overall, 1);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body14,
                  ),
                  Text(
                    '${group.count} 人参考 · 最高 ${formatScore(group.max)} 分',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption12,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatScore(average),
                        style: AppText.number(size: 20),
                      ),
                      TextSpan(text: ' 分', style: AppText.caption12),
                    ],
                  ),
                ),
                if (delta != null)
                  Semantics(
                    label: '比全体平均${_deltaWords(delta)}',
                    excludeSemantics: true,
                    child: StudyDeltaText(delta, size: 12),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _deltaWords(double delta) {
    if (delta.abs() < 0.05) return '持平';
    return '${delta > 0 ? '高' : '低'} ${formatScoreDelta(delta.abs())} 分';
  }
}
