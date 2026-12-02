import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/exam_critique_models.dart';
import '../../state/exam_critique_controller.dart';
import '../../state/study_detail_providers.dart';
import 'exam_critique_workspace.dart';

/// 班级学情选了科目后，页头右侧打开讲评工作台的入口。
///
/// 能改时是这一屏唯一的主按钮（「开始讲评」/「继续讲评」），只读且已有讲评时是次要
/// 按钮「查看讲评」，其余情况不占位置。能不能改由接口的 `access.canEdit` 决定。
/// 状态文字在 [StaffCritiqueStatus]。
class StaffCritiqueAction extends ConsumerWidget {
  const StaffCritiqueAction({
    required this.examId,
    required this.subjectId,
    super.key,
  });

  final String examId;
  final String subjectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = StudySubjectKey(examId: examId, subjectId: subjectId);
    final board = ref.watch(staffCritiqueSummaryProvider(key)).valueOrNull;
    if (board == null) return const SizedBox.shrink();

    Future<void> open() async {
      await openExamCritiqueWorkspace(
        context,
        examId: examId,
        subjectId: subjectId,
      );
      ref.invalidate(staffCritiqueSummaryProvider(key));
    }

    final started = board.critique.papers.isNotEmpty;
    if (board.canEdit) {
      return AppButton(label: started ? '继续讲评' : '开始讲评', onTap: open);
    }
    if (started) return AppPlainButton(label: '查看讲评', onTap: open);
    return const SizedBox.shrink();
  }
}

/// 科目切换那一行右侧的「月考讲评」状态：未开始 / 草稿 N 张 / 已发布 N 张，后面跟
/// 讲评老师；还没开始时写一句怎么做。加载失败时在这里重试。
class StaffCritiqueStatus extends ConsumerWidget {
  const StaffCritiqueStatus({
    required this.examId,
    required this.subjectId,
    super.key,
  });

  final String examId;
  final String subjectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = StudySubjectKey(examId: examId, subjectId: subjectId);
    final summary = ref.watch(staffCritiqueSummaryProvider(key));
    final board = summary.valueOrNull;

    final Widget status;
    var note = '';
    Widget? retry;
    if (board == null) {
      if (summary.hasError) {
        status = const AppStatusTag(label: '加载失败', tone: AppTone.warning);
        retry = AppPlainButton(
          label: '重试',
          onTap: () => ref.invalidate(staffCritiqueSummaryProvider(key)),
        );
      } else {
        status = const AppSkeleton(width: 64, height: 16);
      }
    } else {
      final critique = board.critique;
      final started = critique.papers.isNotEmpty;
      status = AppStatusTag(
        label: critiqueStatusText(critique),
        tone: critique.published && started ? AppTone.success : AppTone.neutral,
      );
      note = started && critique.teacherName.isNotEmpty
          ? '${critique.teacherName}老师'
          : (board.canEdit ? '每一档挑一张代表卷，在卷面上标出要讲的地方' : '任课老师发布后学生在「学情」查看');
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('月考讲评', style: AppText.body14Strong),
        const SizedBox(width: AppSpace.s8),
        status,
        if (note.isNotEmpty) ...[
          const SizedBox(width: AppSpace.s8),
          Flexible(
            child: Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption12,
            ),
          ),
        ],
        ?retry,
      ],
    );
  }
}
