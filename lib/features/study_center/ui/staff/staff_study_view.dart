import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../shell/state/shell_controller.dart';
import '../../../shell/ui/shell_layout.dart';
import '../../data/study_models.dart';
import '../../state/staff_study_controller.dart';
import '../../state/staff_study_stats.dart';
import '../../state/study_center_args.dart';
import '../student/student_growth_view.dart';
import '../student/student_report_view.dart';
import '../student/student_study_parts.dart';
import 'staff_exam_selector.dart';
import 'staff_overview_parts.dart';
import 'staff_score_charts.dart';
import 'staff_student_list.dart';
import 'staff_study_hero.dart';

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

    final Widget content;
    final placeholder = _placeholder(state, controller);
    if (placeholder != null || exam == null || stats == null) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _EmptyHero(
            title: title,
            schoolName: schoolName,
            exams: state.exams,
            selectedId: state.examId,
            onSelectExam: controller.selectExam,
            onRefresh: controller.refresh,
            refreshing: state.loading,
          ),
          const SizedBox(height: _gap),
          placeholder ?? const _StaffSkeleton(),
        ],
      );
    } else {
      final waiting = state.rowsLoading && state.rows.isEmpty;
      final subject = state.subject;
      content = Opacity(
        opacity: state.rowsLoading && state.rows.isNotEmpty
            ? AppOpacity.disabled
            : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StaffStudyHero(
              title: title,
              schoolName: schoolName,
              exam: exam,
              stats: stats,
              exams: state.exams,
              onSelectExam: controller.selectExam,
              onRefresh: controller.refresh,
              onScrollToRanking: _scrollToRanking,
              refreshing: state.loading || state.rowsLoading,
              subjectId: subject?.subjectId ?? '',
              subjectName: subject?.subjectName ?? '',
            ),
            const SizedBox(height: _gap),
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
            const SizedBox(height: _gap),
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
        onRefresh: controller.refresh,
        controller: _scrollController,
        children: [content],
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

class _EmptyHero extends StatelessWidget {
  const _EmptyHero({
    required this.title,
    required this.schoolName,
    required this.exams,
    required this.selectedId,
    required this.onSelectExam,
    required this.onRefresh,
    required this.refreshing,
  });

  final String title;
  final String schoolName;
  final List<TeacherExam> exams;
  final String selectedId;
  final ValueChanged<String> onSelectExam;
  final VoidCallback onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (schoolName.isNotEmpty) ...[
                  Flexible(
                    child: AppDataHeroPill(
                      icon: Icons.apartment_rounded,
                      label: schoolName,
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                ],
                AppDataGlassIconButton(
                  icon: Icons.refresh_rounded,
                  label: '刷新学情数据',
                  enabled: !refreshing,
                  onTap: onRefresh,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Text(
              title,
              maxLines: 1,
              style: AppText.title24.copyWith(color: AppColors.onBrand),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              exams.isEmpty ? '还没有可查看的考试' : '请选择一场已出分的考试',
              style: AppText.body14.copyWith(
                color: AppColors.onBrand.withValues(alpha: 0.86),
              ),
            ),
            if (exams.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s12),
              StaffExamSelector(
                exams: exams,
                selectedId: selectedId,
                onSelected: onSelectExam,
                heroStyle: true,
              ),
            ],
          ],
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: '均分',
          primary: '—',
          secondary: '',
          ratio: 0,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel: '暂无均分',
        ),
        focus: (_) => const AppDataFocusCard(
          empty: true,
          icon: Icons.insights_outlined,
          tint: AppDataTint.purple,
          title: '暂无学情',
          reason: '出分后这里会提示下一步',
        ),
      ),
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
        AppSkeleton(height: 168, radius: AppRadius.card),
        SizedBox(height: AppSpace.s16),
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
