import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../shell/state/shell_controller.dart';
import '../../../shell/ui/shell_layout.dart';
import '../../data/study_logic.dart';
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

/// 成绩报告 / 曲线仍是留白语言，在数据页路由上自铺白底板。
Widget _staffDetailSurface(Widget child) => ShellPageSurface(
  color: AppColors.surface,
  clipBehavior: Clip.antiAlias,
  child: child,
);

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
      return _staffDetailSurface(
        StudentReportView(
          key: ValueKey<String>('staff-report-${student.archiveId}-$examId'),
          examId: examId,
          archiveId: student.archiveId,
          studentName: student.studentName,
          onBack: controller.back,
          onOpenTrend: controller.openTrend,
        ),
      );
    }
    if (section == StaffStudySection.trend && student != null) {
      return _staffDetailSurface(
        StudentGrowthView(
          key: ValueKey<String>('staff-trend-${student.archiveId}'),
          archiveId: student.archiveId,
          title: '${student.studentName} · 成绩曲线',
          onBack: controller.back,
        ),
      );
    }
    return _StaffOverview(
      key: const ValueKey<String>('staff-overview'),
      initialExamId: args.examId,
    );
  }
}

class _StaffOverview extends ConsumerStatefulWidget {
  const _StaffOverview({required this.initialExamId, super.key});

  final String initialExamId;

  @override
  ConsumerState<_StaffOverview> createState() => _StaffOverviewState();
}

class _StaffOverviewState extends ConsumerState<_StaffOverview> {
  static const double _gap = AppSpace.s16;

  final _scrollController = ScrollController();
  final _rankingKey = GlobalKey();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToRanking() {
    final target = _rankingKey.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      duration: AppMotion.overlay,
      curve: AppMotion.overlayCurve,
      alignment: 0.05,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = staffStudyControllerProvider(widget.initialExamId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final stats = ref.watch(staffStudyStatsProvider(widget.initialExamId));
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final schoolName = ref.watch(
      shellControllerProvider.select((s) => s.schoolName),
    );
    final exam = state.exam;
    final title = role.trim() == 'principal' ? '全校学情' : '班级学情';

    final subject = state.subject;
    final placeholder = _placeholder(state, controller);
    final ready = placeholder == null && exam != null && stats != null;
    final examDate = exam == null ? '' : studyDateText(exam.examTime);

    // 页头：名称、学校和考试日期，右侧换考试、（选了科目时）月考讲评、刷新。
    final header = AppTitleBar(
      title: title,
      caption: [
        if (schoolName.isNotEmpty) schoolName,
        if (ready && examDate.isNotEmpty) '$examDate 考试',
      ].join(' · '),
      actions: [
        if (state.exams.isNotEmpty)
          StaffExamSelector(
            exams: state.exams,
            selectedId: state.examId,
            onSelected: controller.selectExam,
          ),
        if (ready && subject != null)
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.s4),
            child: StaffCritiqueAction(
              examId: exam.examId,
              subjectId: subject.subjectId,
            ),
          ),
        // 图标在 44 见方的点击区域中间，右移 12 让它和下面卡片的右边缘对齐。
        Transform.translate(
          offset: const Offset(AppSpace.s12, 0),
          child: AppIconAction(
            icon: Icons.refresh_rounded,
            semanticLabel: '刷新学情数据',
            onTap: state.loading || state.rowsLoading
                ? null
                : controller.refresh,
          ),
        ),
      ],
    );

    final Widget content;
    if (!ready) {
      content = placeholder ?? const _StaffSkeleton();
    } else {
      final waiting = state.rowsLoading && state.rows.isEmpty;
      content = Opacity(
        opacity: state.rowsLoading && state.rows.isNotEmpty
            ? AppOpacity.disabled
            : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (exam.subjects.isNotEmpty) ...[
              _SubjectRow(
                exam: exam,
                subject: subject,
                onSelect: controller.selectSubject,
              ),
              const SizedBox(height: _gap),
            ],
            StaffStudyTiles(
              stats: stats,
              loading: waiting,
              onOpenRanking: _scrollToRanking,
            ),
            const SizedBox(height: _gap),
            LayoutBuilder(
              builder: (context, box) {
                final sideWidth = box.maxWidth >= 900 ? 300.0 : 260.0;
                final main = _StaffMainCards(
                  state: state,
                  stats: stats,
                  waiting: waiting,
                  onSelectSubject: controller.selectSubject,
                  onRetry: controller.reloadRows,
                );
                final side = AppCard(
                  child: waiting
                      ? const AppSkeletonText(lines: 6, lineHeight: 20)
                      : StaffCampusList(
                          groups: stats.groups,
                          overallAverage: stats.summary.average,
                          subjectLabel: stats.subjectLabel,
                        ),
                );
                if (box.maxWidth - _gap - sideWidth < 480) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      main,
                      const SizedBox(height: _gap),
                      side,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: main),
                    const SizedBox(width: _gap),
                    SizedBox(width: sideWidth, child: side),
                  ],
                );
              },
            ),
            if (state.rows.isNotEmpty) ...[
              const SizedBox(height: _gap),
              KeyedSubtree(
                key: _rankingKey,
                child: AppCard(
                  child: _RankingCard(
                    initialExamId: widget.initialExamId,
                    state: state,
                    onKeywordChanged: controller.setKeyword,
                    onOpen: controller.openStudent,
                  ),
                ),
              ),
            ],
            StudentFootnote(
              [
                if (schoolName.isNotEmpty) schoolName,
                '成绩经艺考网阅卷系统复核后发布，仅供机构内部查阅',
              ].join(' · '),
            ),
          ],
        ),
      );
    }

    return ColoredBox(
      color: AppColors.page,
      child: AppDataPageScaffold(
        paintPage: false,
        gap: _gap,
        onRefresh: controller.refresh,
        controller: _scrollController,
        children: [header, content],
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
          child: AppCard(
            child: AppErrorState(
              title: '考试列表加载失败',
              description: '请检查网络后重试',
              onRetry: controller.refresh,
            ),
          ),
        );
      }
      return const SizedBox(
        height: 360,
        child: AppCard(
          child: AppEmptyState(
            icon: Icons.event_busy_outlined,
            title: '暂无考试记录',
            description: '阅卷系统发布考试成绩后，会在这里汇总班级学情',
          ),
        ),
      );
    }
    if (state.exam == null) {
      return const SizedBox(
        height: 360,
        child: AppCard(
          child: AppEmptyState(
            icon: Icons.hourglass_top_rounded,
            title: '考试均在阅卷中',
            description: '出分后可查看分数段分布、校区对比与成绩排名',
          ),
        ),
      );
    }
    return null;
  }
}

/// 页头下面一行：左边切换总分和各科，右边是所选科目的月考讲评状态。
class _SubjectRow extends StatelessWidget {
  const _SubjectRow({
    required this.exam,
    required this.subject,
    required this.onSelect,
  });

  final TeacherExam exam;

  /// 当前科目；空表示总分。
  final TeacherExamSubject? subject;

  /// 选科目；空串回到总分。
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final current = subject;
    final filter = Semantics(
      container: true,
      label: '科目',
      child: AppFilterBar<String>(
        items: [
          const AppFilterItem(value: '', label: '总分'),
          for (final item in exam.subjects)
            AppFilterItem(value: item.subjectName, label: item.subjectName),
        ],
        value: current?.subjectName ?? '',
        onChanged: onSelect,
      ),
    );
    if (current == null) return filter;
    // 两边各自最多占一半、分靠两端：科目多时左边可以横向滑动，右边的说明放不下就省略。
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(child: filter),
        const SizedBox(width: AppSpace.s16),
        Flexible(
          child: StaffCritiqueStatus(
            examId: exam.examId,
            subjectId: current.subjectId,
          ),
        ),
      ],
    );
  }
}

class _StaffMainCards extends StatelessWidget {
  const _StaffMainCards({
    required this.state,
    required this.stats,
    required this.waiting,
    required this.onSelectSubject,
    required this.onRetry,
  });

  final StaffStudyState state;
  final StaffStudyStats stats;
  final bool waiting;
  final ValueChanged<String> onSelectSubject;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.rowsFailed) {
      return AppCard(
        child: SizedBox(
          height: 240,
          child: AppErrorState(
            title: '成绩数据加载失败',
            description: '请检查网络后重试',
            onRetry: onRetry,
          ),
        ),
      );
    }
    if (waiting) {
      return const AppCard(child: AppSkeletonText(lines: 6, lineHeight: 20));
    }
    if (state.rows.isEmpty) {
      return const AppCard(
        child: SizedBox(
          height: 240,
          child: AppEmptyState(
            icon: Icons.inbox_outlined,
            title: '本场考试暂无成绩',
            description: '阅卷完成并发布成绩后会显示在这里',
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: StaffDistributionSection(
            buckets: stats.buckets,
            byGrade: stats.byGrade,
            subjectLabel: stats.subjectLabel,
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        AppCard(
          child: StaffSubjectTable(
            subjects: stats.subjects,
            selectedSubject: state.subjectName,
            onSelect: onSelectSubject,
          ),
        ),
      ],
    );
  }
}

class _RankingCard extends ConsumerWidget {
  const _RankingCard({
    required this.initialExamId,
    required this.state,
    required this.onKeywordChanged,
    required this.onOpen,
  });

  final String initialExamId;
  final StaffStudyState state;
  final ValueChanged<String> onKeywordChanged;
  final ValueChanged<ScoreQueryRow> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, box) {
        return StaffStudentRanking(
          rows: ref.watch(staffRankedRowsProvider(initialExamId)),
          subjectName: state.subjectName,
          totalCount: state.rows.length,
          overflowCount: state.rowsTotal - state.rows.length,
          keyword: state.keyword,
          onKeywordChanged: onKeywordChanged,
          onOpen: onOpen,
          wide: box.maxWidth >= 640,
        );
      },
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
        Row(
          children: [
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
          ],
        ),
        SizedBox(height: AppSpace.s16),
        AppCard(child: AppSkeleton(height: 220)),
      ],
    );
  }
}
