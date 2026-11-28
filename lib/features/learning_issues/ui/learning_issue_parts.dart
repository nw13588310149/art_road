import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/learning_issue_models.dart';

DateTime? _parse(String raw) =>
    raw.isEmpty ? null : DateTime.tryParse(raw.replaceFirst(' ', 'T'));

/// 「12月2日」。
String issueDate(String raw) {
  final at = _parse(raw);
  return at == null ? '' : '${at.month}月${at.day}日';
}

/// 时间列里的短写法「12-02」。
String issueShortDate(String raw) {
  final at = _parse(raw);
  if (at == null) return '';
  return '${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';
}

/// 来源的说法：作品《几何体明暗关系》、9 月月考 · 素描。
String issueSource(LearningIssue issue) {
  if (issue.sourceTitle.isEmpty) return '';
  return issue.sourceType == 'artwork'
      ? '作品《${issue.sourceTitle}》'
      : issue.sourceTitle;
}

/// 状态的叫法和颜色：已解决绿、到复查时间琥珀、其余灰。
(String, Color) issueStatus(LearningIssue issue) {
  if (issue.resolved) return ('已解决', AppColors.success);
  if (issue.due) return ('待复查', AppColors.warning);
  return ('待解决', AppColors.textPlaceholder);
}

/// 一行问题：提出日期、状态点、标题和学习建议、出处，右边是状态。整行打开详情。
class LearningIssueRow extends StatelessWidget {
  const LearningIssueRow({
    required this.issue,
    required this.showStudent,
    required this.showTeacher,
    required this.onTap,
    super.key,
  });

  final LearningIssue issue;

  /// 老师和校长看到学生姓名；学生看自己的问题时不写。
  final bool showStudent;

  /// 学生和校长看到是哪位老师提的；老师看自己提的时不写。
  final bool showTeacher;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (status, color) = issueStatus(issue);
    final source = issueSource(issue);
    final meta = [
      // 试卷的出处已经写了科目（9 月月考 · 素描），不再重复。
      if (!source.contains(issue.subject)) issue.subject,
      if (showTeacher && issue.teacherName.isNotEmpty) '${issue.teacherName}老师',
      source,
      issue.resolved
          ? '${issueDate(issue.resolvedAt)}解决'
          : (issue.reviewAt.isEmpty ? '' : '${issueDate(issue.reviewAt)}复查'),
    ].where((t) => t.isNotEmpty).join(' · ');
    return AppPressable(
      onTap: onTap,
      semanticLabel: '${issue.title}，$status',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  issueShortDate(issue.createdAt),
                  style: AppText.number(size: 13, color: AppColors.textTertiary),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, AppSpace.s12, 0),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showStudent && issue.studentName.isNotEmpty
                          ? '${issue.studentName} · ${issue.title}'
                          : issue.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body14Strong,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      issue.suggestion,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body13,
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption12,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s16),
              Text(
                status,
                style: AppText.body13.copyWith(
                  color: issue.resolved
                      ? AppColors.textTertiary
                      : (issue.due ? AppColors.warning : AppColors.ink),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: AppSpace.s8, top: 1),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.textPlaceholder,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 加载时占住和一行同样的位置。
class LearningIssueRowSkeleton extends StatelessWidget {
  const LearningIssueRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSkeleton(width: 36, height: 14),
        SizedBox(width: AppSpace.s24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeleton(width: 220, height: 16),
              SizedBox(height: AppSpace.s8),
              AppSkeleton(width: 360, height: 13),
              SizedBox(height: AppSpace.s8),
              AppSkeleton(width: 240, height: 12),
            ],
          ),
        ),
      ],
    ),
  );
}
