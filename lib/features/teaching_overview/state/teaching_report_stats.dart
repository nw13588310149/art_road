import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/art/art_subject.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import 'teaching_overview_controller.dart';

/// 履职表的一列：接口字段、名称、单位。
typedef TeacherMetric = ({String key, String label, String unit});

/// 老师履职（校长）的七项指标。
const teacherMetrics = <TeacherMetric>[
  (key: 'timely', label: '点评及时率', unit: '%'),
  (key: 'quality', label: '点评质量', unit: '星'),
  (key: 'punctual', label: '签到准时率', unit: '%'),
  (key: 'taskCount', label: '作品任务', unit: '个'),
  (key: 'taskReviewRate', label: '批改率', unit: '%'),
  (key: 'scoreChange', label: '成绩变化', unit: '分'),
  (key: 'adjustRate', label: '调分率', unit: '%'),
];

/// 本组老师（组长）的五项指标。
const groupTeacherMetrics = <TeacherMetric>[
  (key: 'timely', label: '点评及时率', unit: '%'),
  (key: 'quality', label: '点评质量', unit: '星'),
  (key: 'adjustRate', label: '调分率', unit: '%'),
  (key: 'reviewCount', label: '本周点评', unit: '份'),
  (key: 'adjustAverage', label: '平均调分', unit: '分'),
];

/// 履职表的科目筛选和排序。[sort] 为空时按接口顺序。
typedef TeacherTableQuery = ({String subject, String sort, bool descending});

class TeacherTableQueryController extends StateNotifier<TeacherTableQuery> {
  TeacherTableQueryController()
    : super((subject: '', sort: '', descending: true));

  void setSubject(String subject) => state = (
    subject: subject,
    sort: state.sort,
    descending: state.descending,
  );

  void setSort(String sort) =>
      state = (subject: state.subject, sort: sort, descending: true);

  void toggleDirection() => state = (
    subject: state.subject,
    sort: state.sort,
    descending: !state.descending,
  );
}

final teacherTableQueryProvider = StateNotifierProvider.autoDispose
    .family<TeacherTableQueryController, TeacherTableQuery, TeachingRequest>(
      (ref, _) => TeacherTableQueryController(),
    );

/// 履职表：列、当前筛选下排好的行、科目选项。
class TeacherTable {
  const TeacherTable({
    required this.metrics,
    required this.rows,
    required this.subjects,
    required this.total,
  });

  final List<TeacherMetric> metrics;
  final List<TeachingRow> rows;
  final List<String> subjects;
  final int total;
}

final teacherTableProvider = Provider.autoDispose
    .family<TeacherTable?, TeachingRequest>((ref, request) {
      final raw = ref.watch(
        teachingOverviewProvider(request).select((value) => value.valueOrNull),
      );
      if (raw == null) return null;
      final query = ref.watch(teacherTableQueryProvider(request));
      final all = teachingRows(raw);
      final rows = [
        for (final row in all)
          if (query.subject.isEmpty || row['subject'] == query.subject) row,
      ];
      final sort = query.sort;
      if (sort.isNotEmpty) {
        final order = {for (final (index, row) in all.indexed) row: index};
        rows.sort((a, b) {
          final first = a[sort] as num?;
          final second = b[sort] as num?;
          final int byValue;
          if (first == null || second == null) {
            byValue = first == null ? (second == null ? 0 : 1) : -1;
          } else {
            byValue = query.descending
                ? second.compareTo(first)
                : first.compareTo(second);
          }
          return byValue != 0 ? byValue : order[a]!.compareTo(order[b]!);
        });
      }
      return TeacherTable(
        metrics: request.report == TeachingReport.groupTeachers
            ? groupTeacherMetrics
            : teacherMetrics,
        rows: rows,
        total: all.length,
        subjects: {
          if (request.report != TeachingReport.groupTeachers)
            ...ArtSubject.values.map((subject) => subject.label),
          for (final row in all)
            if (teachingText(row['subject']).isNotEmpty)
              teachingText(row['subject']),
        }.toList(),
      );
    });

/// 老师档案 / 我的履职。
final teacherProfileProvider = Provider.autoDispose
    .family<TeacherProfile?, TeachingRequest>((ref, request) {
      final raw = ref.watch(
        teachingOverviewProvider(request).select((value) => value.valueOrNull),
      );
      return raw is Map<String, dynamic> ? TeacherProfile.fromRow(raw) : null;
    });

/// 班级学情 / 本组学情的各班。
final teachingClassesProvider = Provider.autoDispose
    .family<List<TeachingClassStat>?, TeachingRequest>((ref, request) {
      final raw = ref.watch(
        teachingOverviewProvider(request).select((value) => value.valueOrNull),
      );
      if (raw == null) return null;
      return [
        for (final row in teachingRows(raw)) TeachingClassStat.fromRow(row),
      ];
    });

/// 作品点评链当前这一页。
final reviewChainProvider = Provider.autoDispose
    .family<ReviewChainPage?, TeachingRequest>((ref, request) {
      final raw = ref.watch(
        teachingOverviewProvider(request).select((value) => value.valueOrNull),
      );
      return raw is Map<String, dynamic> ? ReviewChainPage.fromRow(raw) : null;
    });

/// 今日到校与在岗。
final teachingAttendanceProvider = Provider.autoDispose
    .family<TeachingAttendance?, TeachingRequest>((ref, request) {
      final raw = ref.watch(
        teachingOverviewProvider(request).select((value) => value.valueOrNull),
      );
      return raw is Map<String, dynamic>
          ? TeachingAttendance.fromRow(raw)
          : null;
    });
