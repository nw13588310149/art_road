import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../shell/state/shell_controller.dart';
import '../../data/study_models.dart';
import '../../state/staff_study_controller.dart';
import '../../state/staff_study_stats.dart';
import '../../state/study_center_args.dart';
import '../student/student_growth_view.dart';
import '../student/student_report_view.dart';
import '../student/student_study_parts.dart';
import 'staff_critique_entry.dart';
import 'staff_exam_selector.dart';
import 'staff_overview_parts.dart';
import 'staff_score_charts.dart';
import 'staff_student_list.dart';

/// 「班级学情」（校长带考试进来时是「全校学情」）：班级总览 / 学生成绩报告 /
/// 学生成绩曲线三个页内视图，切换立即生效。
class StaffStudyView extends ConsumerWidget {
  const StaffStudyView({required this.args, super.key});

  final StudyCenterArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = staffStudyControllerProvider(args.examId);
    final section = ref.watch(provider.select((s) => s.section));
    final student = ref.watch(provider.select((s) => s.student));
    final examId = ref.watch(provider.select((s) => s.examId));
    final controller = ref.read(provider.notifier);
    ref.listen<String>(provider.select((s) => s.errorMessage), (
      previous,
      message,
    ) {
      if (message.isEmpty || message == previous) {
        return;
      }
      AppToast.showError(context, message);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (controller.mounted) {
          controller.clearError();
        }
      });
    });

    if (section == StaffStudySection.report && student != null) {
      return StudentReportView(
        key: ValueKey<String>('staff-report-${student.archiveId}-$examId'),
        examId: examId,
        archiveId: student.archiveId,
        studentName: student.studentName,
        onBack: controller.back,
        onOpenTrend: controller.openTrend,
      );
    }
    if (section == StaffStudySection.trend && student != null) {
      return StudentGrowthView(
        key: ValueKey<String>('staff-trend-${student.archiveId}'),
        archiveId: student.archiveId,
        title: '${student.studentName} · 成绩曲线',
        onBack: controller.back,
      );
    }
    return _StaffOverview(
      key: const ValueKey<String>('staff-overview'),
      initialExamId: args.examId,
    );
  }
}

class _StaffOverview extends ConsumerWidget {
  const _StaffOverview({required this.initialExamId, super.key});

  final String initialExamId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = staffStudyControllerProvider(initialExamId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final stats = ref.watch(staffStudyStatsProvider(initialExamId));
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final schoolName = ref.watch(
      shellControllerProvider.select((s) => s.schoolName),
    );
    final exam = state.exam;

    return AppRefreshIndicator(
      onRefresh: controller.refresh,
      child: AppPageBody.slivers(
        key: const PageStorageKey<String>('staff-study-overview'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: (context, wide) {
          final head = <Widget>[
            AppTitleBar(
              title: role.trim() == 'principal' ? '全校学情' : '班级学情',
              caption: schoolName,
              actions: [
                if (state.exams.isNotEmpty)
                  Transform.translate(
                    offset: const Offset(AppSpace.s12, 0),
                    child: StaffExamSelector(
                      exams: state.exams,
                      selectedId: state.examId,
                      onSelected: controller.selectExam,
                    ),
                  ),
              ],
            ),
          ];
          if (exam != null && stats != null) {
            head.addAll([
              const SizedBox(height: AppSpace.s12),
              AppFilterBar<String>(
                items: [
                  const AppFilterItem(value: '', label: '总分'),
                  for (final item in exam.subjects)
                    AppFilterItem(
                      value: item.subjectName,
                      label: item.subjectName,
                    ),
                ],
                value: state.subjectName,
                onChanged: controller.selectSubject,
              ),
            ]);
          }
          head.add(const SizedBox(height: AppSpace.s24));

          final Widget? placeholder = _placeholder(state, controller);
          if (placeholder != null || exam == null || stats == null) {
            return [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...head, placeholder ?? const _StaffSkeleton()],
                ),
              ),
            ];
          }
          final rows = state.rows;
          final waiting = state.rowsLoading && rows.isEmpty;
          return [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...head,
                  StudentColumns(
                    wide: wide,
                    main: _StaffMain(
                      state: state,
                      exam: exam,
                      stats: stats,
                      waiting: waiting,
                      onSelectSubject: controller.selectSubject,
                      onRetry: controller.reloadRows,
                    ),
                    side: _StaffSide(stats: stats, waiting: waiting),
                  ),
                ],
              ),
            ),
            if (rows.isNotEmpty) ...[
              const SliverToBoxAdapter(child: StudentSectionGap()),
              _RankingSliver(
                initialExamId: initialExamId,
                state: state,
                wide: wide,
                onKeywordChanged: controller.setKeyword,
                onOpen: controller.openStudent,
              ),
            ],
            SliverToBoxAdapter(
              child: StudentFootnote(
                [
                  if (schoolName.isNotEmpty) schoolName,
                  '成绩经艺考网阅卷系统复核后发布，仅供机构内部查阅',
                ].join(' · '),
              ),
            ),
          ];
        },
      ),
    );
  }

  /// 考试列表还没有可看的内容时，主体换成加载、出错或空状态。
  static Widget? _placeholder(
    StaffStudyState state,
    StaffStudyController controller,
  ) {
    if (state.exams.isEmpty) {
      if (state.loading) return const _StaffSkeleton();
      if (state.loadFailed) {
        return SizedBox(
          height: 360,
          child: AppErrorState(
            title: '考试列表加载失败',
            description: '请检查网络后重试',
            onRetry: controller.refresh,
          ),
        );
      }
      return const SizedBox(
        height: 360,
        child: AppEmptyState(
          icon: Icons.event_busy_outlined,
          title: '暂无考试记录',
          description: '阅卷系统发布考试成绩后，会在这里汇总班级学情',
        ),
      );
    }
    if (state.exam == null) {
      return const SizedBox(
        height: 360,
        child: AppEmptyState(
          icon: Icons.hourglass_top_rounded,
          title: '考试均在阅卷中',
          description: '出分后可查看分数段分布、校区对比与成绩排名',
        ),
      );
    }
    return null;
  }
}

class _StaffMain extends StatelessWidget {
  const _StaffMain({
    required this.state,
    required this.exam,
    required this.stats,
    required this.waiting,
    required this.onSelectSubject,
    required this.onRetry,
  });

  final StaffStudyState state;
  final TeacherExam exam;
  final StaffStudyStats stats;
  final bool waiting;
  final ValueChanged<String> onSelectSubject;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final subject = state.subject;
    final Widget body;
    if (state.rowsFailed) {
      body = SizedBox(
        height: 240,
        child: AppErrorState(
          title: '成绩数据加载失败',
          description: '请检查网络后重试',
          onRetry: onRetry,
        ),
      );
    } else if (waiting) {
      body = const AppSkeletonText(lines: 6, lineHeight: 20);
    } else if (state.rows.isEmpty) {
      body = const SizedBox(
        height: 240,
        child: AppEmptyState(
          icon: Icons.inbox_outlined,
          title: '本场考试暂无成绩',
          description: '阅卷完成并发布成绩后会显示在这里',
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StaffDistributionSection(
            buckets: stats.buckets,
            byGrade: stats.byGrade,
            subjectLabel: stats.subjectLabel,
          ),
          const StudentSectionGap(),
          StaffSubjectTable(
            subjects: stats.subjects,
            selectedSubject: state.subjectName,
            onSelect: onSelectSubject,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaffHeadline(exam: exam, stats: stats, loading: waiting),
        if (subject != null) ...[
          const SizedBox(height: AppSpace.s24),
          StaffCritiqueEntry(
            key: ValueKey<String>(
              'critique-entry-${exam.examId}-${subject.subjectId}',
            ),
            examId: exam.examId,
            subjectId: subject.subjectId,
          ),
        ],
        const StudentSectionGap(),
        body,
      ],
    );
  }
}

class _StaffSide extends StatelessWidget {
  const _StaffSide({required this.stats, required this.waiting});

  final StaffStudyStats stats;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    if (waiting) {
      return const AppSkeletonText(lines: 6, lineHeight: 20);
    }
    return StaffCampusList(
      groups: stats.groups,
      overallAverage: stats.summary.average,
      subjectLabel: stats.subjectLabel,
    );
  }
}

/// 排名表单独订阅排好序的名单，打字搜索时只重建这一块。
class _RankingSliver extends ConsumerWidget {
  const _RankingSliver({
    required this.initialExamId,
    required this.state,
    required this.wide,
    required this.onKeywordChanged,
    required this.onOpen,
  });

  final String initialExamId;
  final StaffStudyState state;
  final bool wide;
  final ValueChanged<String> onKeywordChanged;
  final ValueChanged<ScoreQueryRow> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return StaffStudentListSliver(
      rows: ref.watch(staffRankedRowsProvider(initialExamId)),
      subjectName: state.subjectName,
      totalCount: state.rows.length,
      overflowCount: state.rowsTotal - state.rows.length,
      keyword: state.keyword,
      onKeywordChanged: onKeywordChanged,
      onOpen: onOpen,
      wide: wide,
    );
  }
}

class _StaffSkeleton extends StatelessWidget {
  const _StaffSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSkeleton(width: 320, height: 56),
        StudentSectionGap(),
        AppSkeleton(height: 220),
        StudentSectionGap(),
        AppSkeletonText(lines: 4, lineHeight: 20),
      ],
    );
  }
}
