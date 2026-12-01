import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/art/art_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../data/exam_critique_models.dart';
import '../../data/study_logic.dart';
import '../../data/study_models.dart';
import '../../state/exam_critique_controller.dart';
import '../../state/staff_study_stats.dart';
import '../../state/study_detail_providers.dart';
import 'exam_critique_workspace.dart';
import 'staff_exam_selector.dart';

/// 班级学情头图：标题 + 学校 + 考试胶囊，中间均分环，右边「月考讲评 / 查看排名」。
class StaffStudyHero extends StatelessWidget {
  const StaffStudyHero({
    required this.title,
    required this.schoolName,
    required this.exam,
    required this.stats,
    required this.exams,
    required this.onSelectExam,
    required this.onRefresh,
    required this.onScrollToRanking,
    this.refreshing = false,
    this.subjectId = '',
    this.subjectName = '',
    super.key,
  });

  final String title;
  final String schoolName;
  final TeacherExam exam;
  final StaffStudyStats stats;
  final List<TeacherExam> exams;
  final ValueChanged<String> onSelectExam;
  final VoidCallback onRefresh;
  final VoidCallback onScrollToRanking;
  final bool refreshing;

  /// 当前科目 id；空表示总分，焦点卡改成「查看排名」。
  final String subjectId;
  final String subjectName;

  @override
  Widget build(BuildContext context) {
    final summary = stats.summary;
    final full = stats.fullScore;
    final average = summary.average;
    final ratio = average == null || full == null || full <= 0
        ? 0.0
        : (average / full).clamp(0.0, 1.0).toDouble();
    final line = [
      studyDateText(exam.examTime),
      '${summary.count} 人参考',
      stats.subjectLabel,
    ].join(' · ');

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
              overflow: TextOverflow.ellipsis,
              style: AppText.title24.copyWith(color: AppColors.onBrand),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              line,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.body14.copyWith(
                color: AppColors.onBrand.withValues(alpha: 0.86),
              ),
            ),
            if (exams.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s12),
              StaffExamSelector(
                exams: exams,
                selectedId: exam.examId,
                onSelected: onSelectExam,
                heroStyle: true,
              ),
            ],
          ],
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: '均分',
          primary: formatScore(average),
          secondary: full == null ? '' : ' / ${formatScore(full)}',
          ratio: ratio,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel:
              '${stats.subjectLabel}均分 ${formatScore(average)}'
              '${full == null ? '' : '，满分 ${formatScore(full)}'}，'
              '${summary.count} 人参考',
        ),
        focus: (_) => subjectId.isEmpty
            ? AppDataFocusCard(
                tag: '下一步',
                icon: Icons.format_list_numbered_rounded,
                tint: AppDataTint.teal,
                title: '查看排名',
                reason: '共 ${summary.count} 人，点一行打开成绩报告',
                primaryLabel: '去排名',
                onPrimary: onScrollToRanking,
              )
            : StaffCritiqueFocusCard(
                examId: exam.examId,
                subjectId: subjectId,
                subjectName: subjectName,
                onScrollToRanking: onScrollToRanking,
              ),
      ),
    );
  }
}

/// 选了科目后头图右侧的「月考讲评」焦点卡。
class StaffCritiqueFocusCard extends ConsumerWidget {
  const StaffCritiqueFocusCard({
    required this.examId,
    required this.subjectId,
    required this.subjectName,
    required this.onScrollToRanking,
    super.key,
  });

  final String examId;
  final String subjectId;
  final String subjectName;
  final VoidCallback onScrollToRanking;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = StudySubjectKey(examId: examId, subjectId: subjectId);
    final summary = ref.watch(staffCritiqueSummaryProvider(key));
    final board = summary.valueOrNull;

    Future<void> open() async {
      await openExamCritiqueWorkspace(
        context,
        examId: examId,
        subjectId: subjectId,
      );
      ref.invalidate(staffCritiqueSummaryProvider(key));
    }

    if (board == null) {
      if (summary.hasError) {
        return AppDataFocusCard(
          tag: '加载失败',
          urgent: true,
          icon: Icons.menu_book_outlined,
          tint: AppDataTint.amber,
          title: '月考讲评',
          reason: '讲评状态加载失败，请重试',
          primaryLabel: '重试',
          onPrimary: () => ref.invalidate(staffCritiqueSummaryProvider(key)),
          secondaryLabel: '查看排名',
          onSecondary: onScrollToRanking,
        );
      }
      return AppDataFocusCard(
        tag: '月考讲评',
        icon: Icons.menu_book_outlined,
        tint: AppDataTint.purple,
        title: subjectName.isEmpty ? '月考讲评' : '$subjectName讲评',
        reason: '正在加载讲评状态…',
        secondaryLabel: '查看排名',
        onSecondary: onScrollToRanking,
      );
    }

    final critique = board.critique;
    final started = critique.papers.isNotEmpty;
    final note = started && critique.teacherName.isNotEmpty
        ? '${critique.teacherName}老师 · ${critiqueStatusText(critique)}'
        : (board.canEdit
              ? '每一档挑一张代表卷，在卷面上标出要讲的地方'
              : '任课老师发布后学生在「学情」查看');
    final String? primary;
    final VoidCallback? onPrimary;
    if (board.canEdit) {
      primary = started ? '继续讲评' : '开始讲评';
      onPrimary = open;
    } else if (started) {
      primary = '查看讲评';
      onPrimary = open;
    } else {
      primary = null;
      onPrimary = null;
    }

    return AppDataFocusCard(
      tag: '月考讲评',
      icon: Icons.menu_book_outlined,
      tint: AppDataTint.purple,
      title: subjectName.isEmpty ? '月考讲评' : '$subjectName讲评',
      reason: note,
      primaryLabel: primary,
      onPrimary: onPrimary,
      secondaryLabel: '查看排名',
      onSecondary: onScrollToRanking,
    );
  }
}
