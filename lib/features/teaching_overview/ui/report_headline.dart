import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/ui/ui.dart';
import '../../artworks/data/artwork_models.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import '../state/teaching_report_stats.dart';
import '../state/teaching_report_summary.dart';
import '../state/teaching_student_query.dart';
import 'report_hero.dart';
import 'report_parts.dart';
import 'teaching_student_class_drawer.dart';
import 'teaching_student_drawer.dart';

/// 一张报表头图里的环和焦点卡，以及头图下面的数字卡。
class ReportHeadline {
  const ReportHeadline({required this.ring, required this.focus, this.tiles});

  final Widget Function(bool narrow) ring;
  final Widget Function(bool narrow) focus;
  final List<AppDataTile>? tiles;
}

/// 头图和数字卡要用到的页面动作。
typedef ReportActions = ({
  ValueChanged<String> openTeacher,
  ValueChanged<ArtworkSummary> openWork,
  ValueChanged<String> setChainFilter,
});

const _peopleReports = [
  TeachingReport.attention,
  TeachingReport.myAttention,
  TeachingReport.myStudents,
];

/// 头图上的口径一句：这张报表的数怎么算。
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

/// 有数时的环、焦点卡和数字卡；数据还没到时为 null。
ReportHeadline? reportHeadline(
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
      final subject = ref.watch(
        teacherTableQueryProvider(request).select((query) => query.subject),
      );
      return _teachers(
        summary,
        group: report == TeachingReport.groupTeachers,
        subject: subject,
        actions: actions,
      );
    case TeachingReport.teacher || TeachingReport.myPerformance:
      return profile == null ? null : _profile(profile, actions);
    case TeachingReport.classes || TeachingReport.groupClasses:
      final summary = ref.watch(teachingClassesSummaryProvider(request));
      return summary == null
          ? null
          : _classes(context, summary, request: request);
    case TeachingReport.attendance:
      final attendance = ref.watch(teachingAttendanceProvider(request));
      return attendance == null
          ? null
          : _attendance(attendance, request.parameter, actions);
    default:
      if (!_peopleReports.contains(report)) return null;
      final summary = ref.watch(teachingFollowSummaryProvider(scope));
      final query = ref.read(teachingStudentQueryProvider(scope).notifier);
      return _people(context, summary, setStatus: query.setStatus);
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
  bool change = false,
}) {
  return AppDataTile(
    label: label,
    value: change ? reportChange(value) : reportNumber(value),
    unit: value == null ? '' : unit,
    caption: caption,
    icon: icon,
    tint: tint,
    ratio: percent && value != null
        ? (value / 100).clamp(0.0, 1.0).toDouble()
        : null,
  );
}

ReportHeadline _teachers(
  TeacherTableSummary summary, {
  required bool group,
  required String subject,
  required ReportActions actions,
}) {
  final timely = summary.average('timely');
  final lowest = summary.lowestTimely;
  final scope = subject.isEmpty ? '全部科目' : subject;
  return ReportHeadline(
    ring: (narrow) => reportPercentRing(
      narrow: narrow,
      caption: '平均及时率',
      percent: timely,
      semanticLabel:
          '$scope ${summary.count} 位老师，平均点评及时率 ${reportValue(timely, '%')}',
    ),
    focus: (_) {
      if (lowest == null) {
        return const AppDataFocusCard(
          empty: true,
          icon: Icons.person_search_outlined,
          tint: AppDataTint.teal,
          title: '暂无点评样本',
          reason: '老师有到期作品后计算及时率',
        );
      }
      final id = teachingText(lowest['id']);
      final name = teachingText(lowest['name']);
      final subjectName =
          ArtSubject.tryParse(teachingText(lowest['subject']))?.label ??
          teachingText(lowest['subject']);
      final card = AppDataFocusCard(
        tag: '先关注',
        icon: Icons.schedule_rounded,
        tint: AppDataTint.amber,
        title: subjectName.isEmpty ? name : '$name · $subjectName',
        reason: '点评及时率 ${reportValue(lowest['timely'], '%')}，这张表里最低',
        primaryLabel: group ? null : '查看老师档案',
        onPrimary: group ? null : () => actions.openTeacher(id),
      );
      return reportFocusCard(
        card,
        onTap: group ? null : () => actions.openTeacher(id),
        semanticLabel: '查看$name的老师档案',
      );
    },
    tiles: group
        ? [
            AppDataTile(
              label: '本组老师',
              value: '${summary.count}',
              unit: '位',
              caption: scope,
              icon: Icons.groups_outlined,
              tint: AppDataTint.purple,
            ),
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
            _metricTile(
              label: '点评质量',
              value: summary.average('quality'),
              unit: '星',
              caption: '组长质量评价的平均',
              icon: Icons.star_outline_rounded,
              tint: AppDataTint.pink,
            ),
          ]
        : [
            AppDataTile(
              label: '老师',
              value: '${summary.count}',
              unit: '位',
              caption: scope,
              icon: Icons.groups_outlined,
              tint: AppDataTint.purple,
            ),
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
            _metricTile(
              label: '点评质量',
              value: summary.average('quality'),
              unit: '星',
              caption: '组长质量评价的平均',
              icon: Icons.star_outline_rounded,
              tint: AppDataTint.pink,
            ),
          ],
  );
}

ReportHeadline _profile(TeacherProfile p, ReportActions actions) {
  final timely = p.metric('timely');
  final latest = p.reviews.firstOrNull;
  return ReportHeadline(
    ring: (narrow) => reportPercentRing(
      narrow: narrow,
      caption: '点评及时率',
      percent: timely,
      semanticLabel: '近 7 天点评及时率 ${reportValue(timely, '%')}',
    ),
    focus: (_) {
      if (latest == null) {
        return const AppDataFocusCard(
          empty: true,
          icon: Icons.rate_review_outlined,
          tint: AppDataTint.teal,
          title: '近期还没有已点评的作品',
          reason: '点评完成后会出现在点评样本里',
        );
      }
      final subject =
          ArtSubject.tryParse(latest.subject)?.label ?? latest.subject;
      return AppDataFocusCard(
        tag: '最近点评',
        icon: Icons.rate_review_outlined,
        tint: AppDataTint.purple,
        title: latest.studentName.isEmpty ? '最近点评的作品' : latest.studentName,
        reason: [
          subject,
          '${latest.reviewedCount}/${latest.teacherCount} 位任课老师已点评',
        ].where((part) => part.isNotEmpty).join(' · '),
        primaryLabel: '看原作和点评',
        onPrimary: () => actions.openWork(latest),
      );
    },
    tiles: [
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
      _metricTile(
        label: '成绩变化',
        value: p.metric('scoreChange'),
        unit: '分',
        caption: '最近两次模考的本科均分',
        icon: Icons.trending_up_rounded,
        tint: AppDataTint.purple,
        change: true,
      ),
    ],
  );
}

ReportHeadline _classes(
  BuildContext context,
  TeachingClassesSummary summary, {
  required TeachingRequest request,
}) {
  final dropped = summary.dropped;
  final highest = summary.highest;
  final lowest = summary.lowest;
  return ReportHeadline(
    ring: (narrow) => reportCountRing(
      narrow: narrow,
      caption: '均分上升的班',
      part: summary.rising,
      whole: summary.compared,
      semanticLabel: summary.compared == 0
          ? '还没有两次模考可比较'
          : '${summary.compared} 个班里 ${summary.rising} 个班均分比上次上升',
    ),
    focus: (_) {
      if (dropped == null) {
        return AppDataFocusCard(
          empty: true,
          icon: Icons.trending_up_rounded,
          tint: AppDataTint.teal,
          title: summary.compared == 0 ? '还没有可比较的模考' : '各班均分都没有下降',
          reason: '对比每个班最近两次模考',
        );
      }
      void open() => showTeachingClassStudents(
        context,
        request: request,
        stat: dropped,
      );
      final card = AppDataFocusCard(
        tag: '先关注',
        icon: Icons.trending_down_rounded,
        tint: AppDataTint.amber,
        title: dropped.name,
        reason: '均分较上次 ${reportChange(dropped.change)} 分',
        primaryLabel: dropped.hasStudents ? '看这个班的学生' : null,
        onPrimary: dropped.hasStudents ? open : null,
      );
      return reportFocusCard(
        card,
        onTap: dropped.hasStudents ? open : null,
        semanticLabel: '查看${dropped.name}的学生',
      );
    },
    tiles: [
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
    ],
  );
}

ReportHeadline _people(
  BuildContext context,
  TeachingFollowSummary summary, {
  required ValueChanged<String> setStatus,
}) {
  final next = summary.next;
  return ReportHeadline(
    ring: (narrow) => reportCountRing(
      narrow: narrow,
      caption: '已跟进',
      part: summary.followed,
      whole: summary.total,
      semanticLabel: '名单 ${summary.total} 人，已跟进 ${summary.followed} 人',
    ),
    focus: (_) {
      if (next == null) {
        return AppDataFocusCard(
          empty: true,
          icon: Icons.check_rounded,
          tint: AppDataTint.teal,
          title: summary.total == 0 ? '名单里还没有学生' : '名单里的学生都跟进过了',
          reason: '新的关注信号出现时会列进来',
        );
      }
      void open() => showTeachingStudentDrawer(context, next);
      final reason = next.reasons.isNotEmpty
          ? next.reasons.first
          : (next.unresolvedCount > 0
                ? '还有 ${next.unresolvedCount} 个问题没改好'
                : '还没有跟进记录');
      return reportFocusCard(
        AppDataFocusCard(
          tag: '先跟进',
          icon: Icons.person_search_outlined,
          tint: AppDataTint.pink,
          title: next.name,
          reason: reason,
          primaryLabel: '查看学情与作品',
          onPrimary: open,
        ),
        onTap: open,
        semanticLabel: '查看${next.name}的学情与作品',
      );
    },
    tiles: [
      AppDataTile(
        label: '待跟进',
        value: '${summary.pending}',
        unit: '人',
        caption: '还没有跟进记录',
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
    ],
  );
}

ReportHeadline _attendance(
  TeachingAttendance a,
  String category,
  ReportActions actions,
) {
  final teachersFirst = category == 'teachers';
  final absentStudents = (a.studentExpected - a.studentPresent).clamp(0, 9999);
  final absentTeachers = (a.teacherExpected - a.teacherPresent).clamp(0, 9999);
  final absentTile = AppDataTile(
    label: '未到校学生',
    value: '$absentStudents',
    unit: '人',
    caption: '老师签课时标为缺勤',
    icon: Icons.person_off_outlined,
    tint: AppDataTint.pink,
  );
  final unsignedTile = AppDataTile(
    label: '未签课老师',
    value: '$absentTeachers',
    unit: '位',
    caption: '今天有课还没签课',
    icon: Icons.event_busy_outlined,
    tint: AppDataTint.amber,
  );
  final teacher = category == 'students' ? null : a.teachers.firstOrNull;
  return ReportHeadline(
    ring: (narrow) => teachersFirst
        ? reportCountRing(
            narrow: narrow,
            caption: '在岗',
            part: a.teacherPresent,
            whole: a.teacherExpected,
            semanticLabel:
                '老师在岗，已签课 ${a.teacherPresent} 位，有课老师 ${a.teacherExpected} 位',
          )
        : reportCountRing(
            narrow: narrow,
            caption: '到校',
            part: a.studentPresent,
            whole: a.studentExpected,
            semanticLabel:
                '学生到校，已签到 ${a.studentPresent} 人，应到 ${a.studentExpected} 人',
          ),
    focus: (_) {
      if (teacher != null) {
        final id = teachingText(teacher['id']);
        final name = teachingText(teacher['name']);
        final subject =
            ArtSubject.tryParse(teachingText(teacher['subject']))?.label ??
            teachingText(teacher['subject']);
        return reportFocusCard(
          AppDataFocusCard(
            tag: '未签课',
            urgent: true,
            icon: Icons.event_busy_outlined,
            tint: AppDataTint.amber,
            title: name,
            reason: [
              subject,
              teachingText(teacher['campus']),
            ].where((part) => part.isNotEmpty).join(' · '),
            primaryLabel: '查看老师档案',
            onPrimary: () => actions.openTeacher(id),
          ),
          onTap: () => actions.openTeacher(id),
          semanticLabel: '查看$name的老师档案',
        );
      }
      if (!teachersFirst && absentStudents > 0) {
        return AppDataFocusCard(
          empty: true,
          icon: Icons.person_off_outlined,
          tint: AppDataTint.pink,
          title: '$absentStudents 位学生还没到校',
          reason: '名单在下面，点一行查看学情',
        );
      }
      return AppDataFocusCard(
        empty: true,
        icon: Icons.check_rounded,
        tint: AppDataTint.teal,
        title: teachersFirst ? '有课的老师都已签课' : '应到的学生都已签到',
        reason: '以今天的签课记录为准',
      );
    },
    tiles: teachersFirst
        ? [
            unsignedTile,
            AppDataTile(
              label: '学生到校',
              value: '${a.studentPresent} / ${a.studentExpected}',
              unit: '人',
              caption: '已签到 / 应到',
              icon: Icons.how_to_reg_outlined,
              tint: AppDataTint.teal,
              ratio: a.studentExpected <= 0
                  ? null
                  : a.studentPresent / a.studentExpected,
            ),
            absentTile,
          ]
        : [
            absentTile,
            AppDataTile(
              label: '老师在岗',
              value: '${a.teacherPresent} / ${a.teacherExpected}',
              unit: '位',
              caption: '已签课 / 有课老师',
              icon: Icons.badge_outlined,
              tint: AppDataTint.purple,
              ratio: a.teacherExpected <= 0
                  ? null
                  : a.teacherPresent / a.teacherExpected,
            ),
            unsignedTile,
          ],
  );
}

ReportHeadline _chain(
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
  ArtworkSummary? overdueWork;
  for (final work in page.records) {
    if (work.overdue || work.leadOverdue) {
      overdueWork = work;
      break;
    }
  }
  return ReportHeadline(
    ring: (narrow) => reportCountRing(
      narrow: narrow,
      caption: '已点评',
      part: page.reviewed,
      whole: page.total,
      semanticLabel: '提交 ${page.total} 份，已点评 ${page.reviewed} 份',
    ),
    focus: (_) {
      final work = overdueWork;
      if (work == null && page.overdue + page.leadOverdue > 0) {
        final key = page.overdue > 0 ? '点评超时' : '复核超时';
        return AppDataFocusCard(
          tag: '有超时',
          urgent: true,
          icon: Icons.schedule_rounded,
          tint: AppDataTint.amber,
          title: '有作品超过约定时间',
          reason: '点「$key」只看这些',
        );
      }
      if (work == null) {
        return AppDataFocusCard(
          empty: true,
          icon: Icons.check_rounded,
          tint: AppDataTint.teal,
          title: page.total == 0 ? '还没有提交的作品' : '没有超时的作品',
          reason: '超时按约定的点评时间计算',
        );
      }
      final status = artworkChainStatus(work);
      return AppDataFocusCard(
        tag: status.label,
        urgent: true,
        icon: Icons.schedule_rounded,
        tint: AppDataTint.amber,
        title: '先看超时的作品',
        reason: [
          work.studentName,
          ArtSubject.tryParse(work.subject)?.label ?? work.subject,
        ].where((part) => part.isNotEmpty).join(' · '),
        primaryLabel: '打开作品',
        onPrimary: () => actions.openWork(work),
      );
    },
    tiles: [
      AppDataTile(
        label: '复核中',
        value: '${page.inReview}',
        unit: '份',
        caption: '在组长复核池里',
        icon: Icons.fact_check_outlined,
        tint: AppDataTint.purple,
      ),
      AppDataTile(
        label: '已复核',
        value: '${page.done}',
        unit: '份',
        caption: '组长已复核',
        icon: Icons.task_alt_rounded,
        tint: AppDataTint.blue,
      ),
      overdue('overdue', '点评超时', page.overdue, Icons.schedule_rounded),
      overdue('leadOverdue', '复核超时', page.leadOverdue, Icons.timer_outlined),
    ],
  );
}
