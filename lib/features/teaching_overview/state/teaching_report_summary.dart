import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import 'teaching_report_stats.dart';
import 'teaching_student_query.dart';

/// 履职表头图和数字卡用的汇总：按当前科目筛出的老师，缺样本的指标不计入平均。
class TeacherTableSummary {
  const TeacherTableSummary({
    required this.count,
    required this.averages,
    required this.sums,
    required this.lowestTimely,
  });

  final int count;
  final Map<String, double?> averages;
  final Map<String, double> sums;

  /// 点评及时率最低的一位（有样本的老师里）。
  final TeachingRow? lowestTimely;

  double? average(String key) => averages[key];
}

final teacherTableSummaryProvider = Provider.autoDispose
    .family<TeacherTableSummary?, TeachingRequest>((ref, request) {
      final table = ref.watch(teacherTableProvider(request));
      if (table == null) return null;
      final averages = <String, double?>{};
      final sums = <String, double>{};
      for (final metric in table.metrics) {
        final values = [
          for (final row in table.rows)
            if (row[metric.key] is num) (row[metric.key] as num).toDouble(),
        ];
        final sum = values.fold<double>(0, (a, b) => a + b);
        sums[metric.key] = sum;
        averages[metric.key] = values.isEmpty ? null : sum / values.length;
      }
      TeachingRow? lowest;
      for (final row in table.rows) {
        final value = row['timely'];
        if (value is! num) continue;
        final current = lowest?['timely'] as num?;
        if (current == null || value < current) lowest = row;
      }
      return TeacherTableSummary(
        count: table.rows.length,
        averages: averages,
        sums: sums,
        lowestTimely: lowest,
      );
    });

/// 名单的跟进情况：待跟进、跟进中、已记录处理的人数，以及最该先跟进的一位。
class TeachingFollowSummary {
  const TeachingFollowSummary({
    required this.total,
    required this.pending,
    required this.following,
    required this.resolved,
    required this.unresolved,
    required this.next,
  });

  final int total;
  final int pending;
  final int following;
  final int resolved;

  /// 名单里还没改好的问题数之和。
  final int unresolved;

  /// 待跟进里关注信号最多的一位；都跟进过时为 null。
  final TeachingStudent? next;

  int get followed => following + resolved;
}

final teachingFollowSummaryProvider = Provider.autoDispose
    .family<TeachingFollowSummary, TeachingStudentScope>((ref, scope) {
      final students = ref.watch(teachingStudentsProvider(scope));
      var pending = 0;
      var following = 0;
      var resolved = 0;
      var unresolved = 0;
      TeachingStudent? next;
      for (final student in students) {
        unresolved += student.unresolvedCount;
        switch (student.followStatus) {
          case 'following':
            following++;
          case 'resolved':
            resolved++;
          default:
            pending++;
            if (next == null || student.risk > next.risk) next = student;
        }
      }
      return TeachingFollowSummary(
        total: students.length,
        pending: pending,
        following: following,
        resolved: resolved,
        unresolved: unresolved,
        next: next,
      );
    });

/// 各班成绩的汇总：均分高低、较上次上升的班数、下降最多的班。
class TeachingClassesSummary {
  const TeachingClassesSummary({
    required this.count,
    required this.students,
    required this.highest,
    required this.lowest,
    required this.rising,
    required this.compared,
    required this.dropped,
  });

  final int count;

  /// 带学生名单时的总人数；不带时为 null。
  final int? students;
  final TeachingClassStat? highest;
  final TeachingClassStat? lowest;

  /// 比上一次均分上升的班数，以及能比较（有两次模考）的班数。
  final int rising;
  final int compared;

  /// 比上一次下降最多的班；没有下降时为 null。
  final TeachingClassStat? dropped;
}

final teachingClassesSummaryProvider = Provider.autoDispose
    .family<TeachingClassesSummary?, TeachingRequest>((ref, request) {
      final classes = ref.watch(teachingClassesProvider(request));
      if (classes == null) return null;
      TeachingClassStat? highest;
      TeachingClassStat? lowest;
      TeachingClassStat? dropped;
      var rising = 0;
      var compared = 0;
      var students = 0;
      var withStudents = false;
      for (final item in classes) {
        if (item.hasStudents) {
          withStudents = true;
          students += item.studentCount;
        }
        final mean = item.latest?.mean;
        if (mean != null) {
          if (highest == null || mean > highest.latest!.mean!) highest = item;
          if (lowest == null || mean < lowest.latest!.mean!) lowest = item;
        }
        final change = item.change;
        if (change == null) continue;
        compared++;
        if (change > 0) rising++;
        if (change < 0 && (dropped == null || change < dropped.change!)) {
          dropped = item;
        }
      }
      return TeachingClassesSummary(
        count: classes.length,
        students: withStudents ? students : null,
        highest: highest,
        lowest: lowest,
        rising: rising,
        compared: compared,
        dropped: dropped,
      );
    });
