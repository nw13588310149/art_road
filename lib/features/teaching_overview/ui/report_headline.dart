import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import '../state/teaching_report_stats.dart';
import '../state/teaching_report_summary.dart';
import '../state/teaching_student_query.dart';
import 'report_parts.dart';
import 'teaching_student_class_drawer.dart';

/// 数字卡要用到的页面动作。
typedef ReportActions = ({
  ValueChanged<String> openTeacher,
  ValueChanged<String> setChainFilter,
});

const _peopleReports = [
  TeachingReport.attention,
  TeachingReport.myAttention,
  TeachingReport.myStudents,
];

/// 页头下面的口径一句：这张报表的数怎么算。
String reportScopeLine(TeachingRequest request, {TeacherProfile? profile}) {
  switch (request.report) {
    case TeachingReport.teachers || TeachingReport.groupTeachers:
      return '点评及时率与签到为近 7 天；作品任务、批改率与点评质量为近 30 天；'
          '成绩变化对比最近两次模考。';
    case TeachingReport.teacher || TeachingReport.myPerformance:
      final due = profile?.metric('dueThisWeek');
      final onTime = profile?.metric('onTimeThisWeek');
      final timely = due is num && due > 0
          ? '近 7 天按时点评 ${reportNumber(onTime)} / ${reportNumber(due)} 份'
          : '点评及时率为近 7 天';
      return '$timely；只统计本人的点评，缺样本时显示「—」。';
    case TeachingReport.classes || TeachingReport.groupClasses:
      return '各班最近一次模考的均分，点一行看这个班的均分走势和分项观察。';
    case TeachingReport.attention || TeachingReport.myAttention:
      return '成绩下滑、缺勤或长时间未交作品的学生，关注事项多的排在前面。';
    case TeachingReport.myStudents:
      return '你任课班级里的学生，点一行查看学情与作品。';
    case TeachingReport.attendance:
      return '学生按老师签课时的考勤计到校，老师按今天有课是否签课计在岗。';
    case TeachingReport.reviewChain:
      return '每份作品从提交、任课点评到组长复核走到了哪一步，超时按约定的点评时间计算。';
    default:
      return '';
  }
}

/// 页头下面的数字卡，最多四张；数据还没到时为 null。
List<AppDataTile>? reportTiles(
  BuildContext context,
  WidgetRef ref, {
  required TeachingRequest request,
  required TeachingStudentScope scope,
  required ReviewChainPage? chain,
  required TeacherProfile? profile,
  required String chainFilter,
  required ReportActions actions,
}) {
  final report = request.report;
  if (report == TeachingReport.reviewChain) {
    return chain == null ? null : _chain(chain, chainFilter, actions);
  }
  switch (report) {
    case TeachingReport.teachers || TeachingReport.groupTeachers:
      final summary = ref.watch(teacherTableSummaryProvider(request));
      if (summary == null) return null;
      return _teachers(
        summary,
        group: report == TeachingReport.groupTeachers,
        actions: actions,
      );
    case TeachingReport.teacher || TeachingReport.myPerformance:
      return profile == null ? null : _profile(profile);
    case TeachingReport.classes || TeachingReport.groupClasses:
      final summary = ref.watch(teachingClassesSummaryProvider(request));
      return summary == null
          ? null
          : _classes(context, summary, request: request);
    case TeachingReport.attendance:
      final attendance = ref.watch(teachingAttendanceProvider(request));
      return attendance == null
          ? null
          : _attendance(attendance, request.parameter);
    default:
      if (!_peopleReports.contains(report)) return null;
      final summary = ref.watch(teachingFollowSummaryProvider(scope));
      final query = ref.read(teachingStudentQueryProvider(scope).notifier);
      return _people(summary, setStatus: query.setStatus);
  }
}

AppDataTile _metricTile({
  required String label,
  required num? value,
  required String unit,
  required String caption,
  required IconData icon,
  required AppDataTint tint,
  bool percent = false,
  VoidCallback? onTap,
}) {
  return AppDataTile(
    label: label,
    value: reportNumber(value),
    unit: value == null ? '' : unit,
    caption: caption,
    icon: icon,
    tint: tint,
    ratio: percent && value != null
        ? (value / 100).clamp(0.0, 1.0).toDouble()
        : null,
    onTap: onTap,
  );
}

/// 老师履职 / 本组老师：环上的平均及时率是第一张卡，下面一行写及时率最低的一位；
/// 校长点这张卡打开那位老师的档案。
List<AppDataTile> _teachers(
  TeacherTableSummary summary, {
  required bool group,
  required ReportActions actions,
}) {
  final lowest = summary.lowestTimely;
  final timely = _metricTile(
    label: '平均及时率',
    value: summary.average('timely'),
    unit: '%',
    caption: lowest == null
        ? '老师有到期作品后计算'
        : '最低 ${teachingText(lowest['name'])} '
              '${reportValue(lowest['timely'], '%')}',
    icon: Icons.schedule_rounded,
    tint: AppDataTint.purple,
    percent: true,
    onTap: group || lowest == null
        ? null
        : () => actions.openTeacher(teachingText(lowest['id'])),
  );
  final quality = _metricTile(
    label: '点评质量',
    value: summary.average('quality'),
    unit: '星',
    caption: '组长质量评价的平均',
    icon: Icons.star_outline_rounded,
    tint: AppDataTint.pink,
  );
  if (group) {
    return [
      timely,
      AppDataTile(
        label: '本周点评',
        value: reportNumber(summary.sums['reviewCount']),
        unit: '份',
        caption: '本组老师合计',
        icon: Icons.rate_review_outlined,
        tint: AppDataTint.teal,
      ),
      _metricTile(
        label: '调分率',
        value: summary.average('adjustRate'),
        unit: '%',
        caption: '复核时调整分数的比例',
        icon: Icons.tune_rounded,
        tint: AppDataTint.amber,
        percent: true,
      ),
      quality,
    ];
  }
  return [
    timely,
    _metricTile(
      label: '签到准时率',
      value: summary.average('punctual'),
      unit: '%',
      caption: '近 7 天的平均',
      icon: Icons.event_available_outlined,
      tint: AppDataTint.teal,
      percent: true,
    ),
    _metricTile(
      label: '批改率',
      value: summary.average('taskReviewRate'),
      unit: '%',
      caption: '近 30 天布置的作品任务',
      icon: Icons.fact_check_outlined,
      tint: AppDataTint.blue,
      percent: true,
    ),
    quality,
  ];
}

/// 老师档案 / 我的履职：成绩变化、作品任务和调分率在下面的「其他指标」里。
List<AppDataTile> _profile(TeacherProfile p) {
  return [
    _metricTile(
      label: '点评及时率',
      value: p.metric('timely'),
      unit: '%',
      caption: '近 7 天',
      icon: Icons.schedule_rounded,
      tint: AppDataTint.purple,
      percent: true,
    ),
    _metricTile(
      label: '签到准时率',
      value: p.metric('punctual'),
      unit: '%',
      caption: '近 7 天',
      icon: Icons.event_available_outlined,
      tint: AppDataTint.teal,
      percent: true,
    ),
    _metricTile(
      label: '批改率',
      value: p.metric('taskReviewRate'),
      unit: '%',
      caption: '近 30 天布置的作品任务',
      icon: Icons.fact_check_outlined,
      tint: AppDataTint.blue,
      percent: true,
    ),
    _metricTile(
      label: '点评质量',
      value: p.metric('quality'),
      unit: '星',
      caption: '组长质量评价 ${reportNumber(p.metric('qualitySampleCount') ?? 0)} 条',
      icon: Icons.star_outline_rounded,
      tint: AppDataTint.pink,
    ),
  ];
}

/// 班级学情 / 本组学情：最后一张是比上次上升的班数，下面一行写下降最多的班，
/// 带学生名单时点开这个班的学生。
List<AppDataTile> _classes(
  BuildContext context,
  TeachingClassesSummary summary, {
  required TeachingRequest request,
}) {
  final dropped = summary.dropped;
  final highest = summary.highest;
  final lowest = summary.lowest;
  return [
    AppDataTile(
      label: '班级',
      value: '${summary.count}',
      unit: '个',
      caption: summary.students == null
          ? '最近一次模考'
          : '共 ${summary.students} 位学生',
      icon: Icons.groups_outlined,
      tint: AppDataTint.purple,
    ),
    AppDataTile(
      label: '均分最高',
      value: reportNumber(highest?.latest?.mean),
      unit: highest == null ? '' : '分',
      caption: highest?.name ?? '暂无模考',
      icon: Icons.emoji_events_outlined,
      tint: AppDataTint.teal,
    ),
    AppDataTile(
      label: '均分最低',
      value: reportNumber(lowest?.latest?.mean),
      unit: lowest == null ? '' : '分',
      caption: lowest?.name ?? '暂无模考',
      icon: Icons.flag_outlined,
      tint: AppDataTint.amber,
    ),
    AppDataTile(
      label: '较上次上升',
      value: summary.compared == 0
          ? '—'
          : '${summary.rising} / ${summary.compared}',
      unit: summary.compared == 0 ? '' : '个班',
      caption: summary.compared == 0
          ? '还没有两次模考可比较'
          : dropped == null
          ? '各班均分都没有下降'
          : '${dropped.name}下降最多',
      icon: Icons.trending_up_rounded,
      tint: AppDataTint.blue,
      onTap: dropped != null && dropped.hasStudents
          ? () => showTeachingClassStudents(
              context,
              request: request,
              stat: dropped,
            )
          : null,
    ),
  ];
}

/// 学生名单：三种跟进状态各一张，点一下按这个状态筛；环上的「已跟进」写在第一张下面。
List<AppDataTile> _people(
  TeachingFollowSummary summary, {
  required ValueChanged<String> setStatus,
}) {
  return [
    AppDataTile(
      label: '待跟进',
      value: '${summary.pending}',
      unit: '人',
      caption: summary.total == 0
          ? '名单里还没有学生'
          : '共 ${summary.total} 人，已跟进 ${summary.followed} 人',
      icon: Icons.person_search_outlined,
      tint: AppDataTint.pink,
      onTap: () => setStatus('pending'),
    ),
    AppDataTile(
      label: '跟进中',
      value: '${summary.following}',
      unit: '人',
      caption: '已记录跟进，还在观察',
      icon: Icons.edit_note_rounded,
      tint: AppDataTint.purple,
      onTap: () => setStatus('following'),
    ),
    AppDataTile(
      label: '已记录处理',
      value: '${summary.resolved}',
      unit: '人',
      caption: '记录过处理结果',
      icon: Icons.check_circle_outline_rounded,
      tint: AppDataTint.teal,
      onTap: () => setStatus('resolved'),
    ),
    AppDataTile(
      label: '待改问题',
      value: '${summary.unresolved}',
      unit: '个',
      caption: '作品里还没改好的问题',
      icon: Icons.track_changes_outlined,
      tint: AppDataTint.amber,
    ),
  ];
}

/// 到校与在岗：学生和老师各两张，从「老师在岗」进来时老师的两张排前面。
List<AppDataTile> _attendance(TeachingAttendance a, String category) {
  final absentStudents = (a.studentExpected - a.studentPresent).clamp(0, 9999);
  final absentTeachers = (a.teacherExpected - a.teacherPresent).clamp(0, 9999);
  final students = [
    AppDataTile(
      label: '学生到校',
      value: '${a.studentPresent} / ${a.studentExpected}',
      unit: '人',
      caption: '已签到 / 应到',
      icon: Icons.how_to_reg_outlined,
      tint: AppDataTint.teal,
      ratio: a.studentExpected <= 0
          ? null
          : (a.studentPresent / a.studentExpected).clamp(0.0, 1.0).toDouble(),
    ),
    AppDataTile(
      label: '未到校学生',
      value: '$absentStudents',
      unit: '人',
      caption: '老师签课时标为缺勤',
      icon: Icons.person_off_outlined,
      tint: AppDataTint.pink,
    ),
  ];
  final teachers = [
    AppDataTile(
      label: '老师在岗',
      value: '${a.teacherPresent} / ${a.teacherExpected}',
      unit: '位',
      caption: '已签课 / 有课老师',
      icon: Icons.badge_outlined,
      tint: AppDataTint.purple,
      ratio: a.teacherExpected <= 0
          ? null
          : (a.teacherPresent / a.teacherExpected).clamp(0.0, 1.0).toDouble(),
    ),
    AppDataTile(
      label: '未签课老师',
      value: '$absentTeachers',
      unit: '位',
      caption: '今天有课还没签课',
      icon: Icons.event_busy_outlined,
      tint: AppDataTint.amber,
    ),
  ];
  return category == 'teachers'
      ? [...teachers, ...students]
      : [...students, ...teachers];
}

/// 作品点评链：已点评、已复核，以及两张超时数，点一下只看超时的、再点一下看全部。
List<AppDataTile> _chain(
  ReviewChainPage page,
  String filter,
  ReportActions actions,
) {
  AppDataTile overdue(String key, String label, int count, IconData icon) =>
      AppDataTile(
        label: label,
        value: '$count',
        unit: '份',
        caption: filter == key
            ? '再点一下看全部'
            : count > 0
            ? '点一下只看这些'
            : '没有超时',
        icon: icon,
        tint: count > 0 ? AppDataTint.amber : AppDataTint.teal,
        onTap: filter == key || count > 0
            ? () => actions.setChainFilter(filter == key ? '' : key)
            : null,
      );
  return [
    AppDataTile(
      label: '已点评',
      value: '${page.reviewed}',
      unit: '份',
      caption: '共提交 ${page.total} 份',
      icon: Icons.rate_review_outlined,
      tint: AppDataTint.purple,
      ratio: page.total <= 0
          ? null
          : (page.reviewed / page.total).clamp(0.0, 1.0).toDouble(),
    ),
    AppDataTile(
      label: '已复核',
      value: '${page.done}',
      unit: '份',
      caption: page.inReview > 0 ? '另有 ${page.inReview} 份在复核中' : '复核池里没有待复核的',
      icon: Icons.task_alt_rounded,
      tint: AppDataTint.blue,
    ),
    overdue('overdue', '点评超时', page.overdue, Icons.schedule_rounded),
    overdue('leadOverdue', '复核超时', page.leadOverdue, Icons.timer_outlined),
  ];
}
