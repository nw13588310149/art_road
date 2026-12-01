import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import 'teaching_overview_controller.dart';

/// 一份学生名单：哪份报表，以及（班级学情里）哪个班。[classId] 为空时是报表本身的名单。
typedef TeachingStudentScope = ({TeachingRequest request, String classId});

const teachingFollowStatuses = {
  'pending': '待跟进',
  'following': '跟进中',
  'resolved': '已记录处理',
};

/// 名单的搜索、筛选和排序。
class TeachingStudentQuery {
  const TeachingStudentQuery({
    this.keyword = '',
    this.className = '',
    this.subject = '',
    this.status = '',
    this.sort = 'risk',
    this.showAll = false,
  });

  final String keyword;
  final String className;

  /// 只看这一科有分项样本的学生。
  final String subject;

  /// 跟进状态，空串是全部。
  final String status;

  /// `risk`：关注事项优先；`recent`：最近提交优先。
  final String sort;

  /// 从提醒点进来、只看一位学生时，点了「查看完整名单」。
  final bool showAll;

  bool get filtered =>
      keyword.trim().isNotEmpty ||
      className.isNotEmpty ||
      subject.isNotEmpty ||
      status.isNotEmpty;

  TeachingStudentQuery copyWith({
    String? keyword,
    String? className,
    String? subject,
    String? status,
    String? sort,
    bool? showAll,
  }) => TeachingStudentQuery(
    keyword: keyword ?? this.keyword,
    className: className ?? this.className,
    subject: subject ?? this.subject,
    status: status ?? this.status,
    sort: sort ?? this.sort,
    showAll: showAll ?? this.showAll,
  );
}

class TeachingStudentQueryController
    extends StateNotifier<TeachingStudentQuery> {
  TeachingStudentQueryController() : super(const TeachingStudentQuery());

  void setKeyword(String value) => state = state.copyWith(keyword: value);
  void setClass(String value) => state = state.copyWith(className: value);
  void setSubject(String value) => state = state.copyWith(subject: value);
  void setStatus(String value) => state = state.copyWith(status: value);
  void setSort(String value) => state = state.copyWith(sort: value);
  void showAll() => state = state.copyWith(showAll: true);

  void clear() => state = TeachingStudentQuery(sort: state.sort, showAll: true);
}

final teachingStudentQueryProvider = StateNotifierProvider.autoDispose
    .family<
      TeachingStudentQueryController,
      TeachingStudentQuery,
      TeachingStudentScope
    >((ref, _) => TeachingStudentQueryController());

/// 名单里的一行：学生，以及按当前科目挑出的要点（关注信号，或还没改好的问题）。
typedef TeachingStudentLine = ({TeachingStudent student, String summary});

/// 筛选、排序后的名单。
class TeachingStudentView {
  const TeachingStudentView({
    required this.lines,
    required this.total,
    required this.classes,
    required this.focused,
  });

  final List<TeachingStudentLine> lines;

  /// 筛选前的人数。
  final int total;

  /// 名单里出现的班级，用作班级筛选的选项。
  final List<String> classes;

  /// 只显示从提醒点进来的那一位。
  final bool focused;
}

/// 这份名单的全部学生，接口数据变化时解析一次。
final teachingStudentsProvider = Provider.autoDispose
    .family<List<TeachingStudent>, TeachingStudentScope>((ref, scope) {
      final raw = ref.watch(
        teachingOverviewProvider(
          scope.request,
        ).select((value) => value.valueOrNull),
      );
      final List<TeachingRow> rows;
      switch (scope.request.report) {
        case TeachingReport.attendance:
          rows = teachingRows(teachingRow(raw)['students']);
        case TeachingReport.classes || TeachingReport.groupClasses:
          rows = teachingRows(
            teachingRows(raw)
                .where((row) => teachingText(row['id']) == scope.classId)
                .firstOrNull?['students'],
          );
        default:
          rows = teachingRows(raw);
      }
      return [for (final row in rows) TeachingStudent.fromRow(row)];
    });

/// 当前筛选下的名单。搜索、筛选和排序都在这里算，界面只按行取用。
final teachingStudentViewProvider = Provider.autoDispose
    .family<TeachingStudentView, TeachingStudentScope>((ref, scope) {
      final students = ref.watch(teachingStudentsProvider(scope));
      final query = ref.watch(teachingStudentQueryProvider(scope));
      final report = scope.request.report;
      final selected =
          scope.classId.isEmpty &&
              const [
                TeachingReport.attention,
                TeachingReport.myAttention,
                TeachingReport.myStudents,
              ].contains(report)
          ? scope.request.parameter
          : '';
      final focused =
          selected.isNotEmpty &&
          !query.showAll &&
          students.any((student) => student.id == selected);
      final keyword = query.keyword.trim();
      final matched = students.where((student) {
        if (focused && student.id != selected) return false;
        if (keyword.isNotEmpty &&
            !'${student.name} ${student.className} ${student.teacher}'.contains(
              keyword,
            )) {
          return false;
        }
        if (query.className.isNotEmpty &&
            student.className != query.className) {
          return false;
        }
        if (query.subject.isNotEmpty &&
            !student.insights.any(
              (s) => s.subject == query.subject && s.sampleCount > 0,
            )) {
          return false;
        }
        return query.status.isEmpty || student.followStatus == query.status;
      }).toList();
      final order = {
        for (final (index, student) in students.indexed) student: index,
      };
      matched.sort((a, b) {
        final byKey = query.sort == 'recent'
            ? b.latestWork.compareTo(a.latestWork)
            : b.risk.compareTo(a.risk);
        return byKey != 0 ? byKey : order[a]!.compareTo(order[b]!);
      });
      return TeachingStudentView(
        lines: [
          for (final student in matched)
            (student: student, summary: _summary(student, query.subject)),
        ],
        total: students.length,
        classes: {
          for (final student in students)
            if (student.className.isNotEmpty) student.className,
        }.toList(),
        focused: focused,
      );
    });

String _summary(TeachingStudent student, String subject) {
  if (student.reasons.isNotEmpty) return student.reasons.join('；');
  final issues = [
    for (final insight in student.insights)
      if (subject.isEmpty || insight.subject == subject)
        for (final issue in insight.issues) '${insight.subject} · $issue',
  ];
  return issues.isEmpty ? '暂无重复出现的短板记录，继续观察后续作品。' : issues.take(3).join('；');
}
