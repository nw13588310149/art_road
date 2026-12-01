import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/study_logic.dart';
import '../data/study_models.dart';
import 'staff_study_controller.dart';

/// 一科在本场考试里的概况，「各科成绩」表的一行。
class StaffSubjectStat {
  const StaffSubjectStat({
    required this.subject,
    required this.summary,
    required this.topCount,
  });

  final TeacherExamSubject subject;
  final ScoreSummary summary;

  /// A 档人数。
  final int topCount;

  double? get rate {
    final average = summary.average;
    final full = subject.fullScore;
    return average == null || full == null || full <= 0 ? null : average / full;
  }
}

/// 「班级学情」当前考试、当前科目（空串是总分）的统计。
///
/// 由 [staffStudyStatsProvider] 在成绩、科目或打分规则变化时算一次，界面只取用。
class StaffStudyStats {
  const StaffStudyStats({
    required this.subjectLabel,
    required this.summary,
    required this.fullScore,
    required this.buckets,
    required this.byGrade,
    required this.groups,
    required this.subjects,
    this.aboveAverage = 0,
  });

  factory StaffStudyStats.compute({
    required TeacherExam exam,
    required String subjectName,
    required List<ScoreQueryRow> rows,
    required Map<String, GradeStandard> gradeRules,
  }) {
    final subject = subjectName.isEmpty ? null : exam.subjectNamed(subjectName);
    final values = [for (final row in rows) ?rowScore(row, subjectName)];
    final rule = subject == null ? null : gradeRules[subject.subjectId];
    final List<ScoreBucket> buckets;
    if (subject == null) {
      buckets = bucketsByStep(values);
    } else if (rule != null && rule.bands.isNotEmpty) {
      buckets = bucketsByBands(values, rule.bands);
    } else {
      buckets = bucketsByGrades([
        for (final row in rows) ?row.subjectNamed(subjectName)?.grade,
      ]);
    }
    final summary = summarizeScores(values);
    final average = summary.average;
    return StaffStudyStats(
      subjectLabel: subject == null ? '总分' : subjectName,
      summary: summary,
      aboveAverage: average == null
          ? 0
          : values.where((value) => value > average).length,
      fullScore: subject == null ? exam.fullScore : subject.fullScore,
      buckets: buckets,
      byGrade: subject != null,
      groups: groupStats<ScoreQueryRow>(
        rows,
        (row) => row.organizationName,
        (row) => rowScore(row, subjectName),
      ),
      subjects: [
        for (final item in exam.subjects)
          StaffSubjectStat(
            subject: item,
            summary: summarizeScores(
              rows
                  .map((row) => row.subjectNamed(item.subjectName)?.score)
                  .whereType<double>(),
            ),
            topCount: rows
                .where(
                  (row) => row.subjectNamed(item.subjectName)?.grade == 'A',
                )
                .length,
          ),
      ],
    );
  }

  /// 「总分」或科目名。
  final String subjectLabel;
  final ScoreSummary summary;
  final double? fullScore;

  /// 当前科目分数高于均分的人数。
  final int aboveAverage;

  /// 总分按分数段，科目按档位。
  final List<ScoreBucket> buckets;
  final bool byGrade;

  /// 各校区，按平均分从高到低。
  final List<GroupStat> groups;
  final List<StaffSubjectStat> subjects;
}

/// 当前考试的统计；还没有可看的考试时为 null。参数同 [staffStudyControllerProvider]。
final staffStudyStatsProvider = Provider.autoDispose
    .family<StaffStudyStats?, String>((ref, initialExamId) {
      final input = ref.watch(
        staffStudyControllerProvider(initialExamId).select(
          (s) => (
            exam: s.exam,
            subjectName: s.subjectName,
            rows: s.rows,
            rules: s.gradeRules,
          ),
        ),
      );
      final exam = input.exam;
      if (exam == null) return null;
      return StaffStudyStats.compute(
        exam: exam,
        subjectName: input.subjectName,
        rows: input.rows,
        gradeRules: input.rules,
      );
    });

/// 排名表：按当前科目排好、按搜索词筛过的学生。参数同 [staffStudyControllerProvider]。
final staffRankedRowsProvider = Provider.autoDispose
    .family<List<ScoreQueryRow>, String>((ref, initialExamId) {
      final input = ref.watch(
        staffStudyControllerProvider(initialExamId).select(
          (s) => (rows: s.rows, subjectName: s.subjectName, keyword: s.keyword),
        ),
      );
      return rankedScoreRows(
        input.rows,
        subjectName: input.subjectName,
        keyword: input.keyword,
      );
    });
