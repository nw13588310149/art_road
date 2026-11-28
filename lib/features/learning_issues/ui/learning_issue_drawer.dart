import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../data/learning_issue_models.dart';
import '../state/learning_issue_controller.dart';
import 'learning_issue_parts.dart';

/// 打开一个问题：老师看到的表现、学习建议、来源和复查。提出它的老师复查后在这里
/// 标记为已解决。[student] 为 true 时按学生的口吻写。
Future<void> showLearningIssueDrawer(
  BuildContext context, {
  required String issueId,
  required bool student,
}) => showAppDrawer<void>(
  context: context,
  builder: (_) => LearningIssueDrawer(issueId: issueId, student: student),
);

class LearningIssueDrawer extends ConsumerStatefulWidget {
  const LearningIssueDrawer({
    required this.issueId,
    required this.student,
    super.key,
  });

  final String issueId;
  final bool student;

  @override
  ConsumerState<LearningIssueDrawer> createState() =>
      _LearningIssueDrawerState();
}

class _LearningIssueDrawerState extends ConsumerState<LearningIssueDrawer> {
  final _note = TextEditingController();
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _resolve(LearningIssue issue) async {
    final confirmed = await showAppConfirm(
      context: context,
      title: '标记为已解决？',
      message: '${issue.studentName}会在问题列表里看到你的复查说明。',
      confirmLabel: '标记为已解决',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _saving = true;
      _error = '';
    });
    final error = await ref
        .read(learningIssueMutationProvider)
        .resolve(issue.id, _note.text.trim());
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    ref.invalidate(learningIssueSummaryProvider);
    Navigator.of(context).pop();
    AppToast.showSuccess(context, '已标记为已解决');
  }

  void _openSource(LearningIssue issue) {
    final navigator = Navigator.of(context);
    navigator.pop();
    if (issue.sourceType == 'artwork') {
      navigator.pushNamed(
        RoutePaths.artworks,
        arguments: {'artworkId': issue.sourceId},
      );
      return;
    }
    final parts = issue.sourceId.split(':');
    navigator.pushNamed(
      RoutePaths.studyCenter,
      arguments: {
        'examId': parts.first,
        if (widget.student) ...{
          'view': 'paper',
          if (parts.length > 1) 'subjectId': parts[1],
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(learningIssueSummaryProvider).valueOrNull;
    final issue = summary?.issues
        .where((item) => item.id == widget.issueId)
        .firstOrNull;
    if (issue == null) {
      return const AppDrawer(
        title: '学生问题',
        child: SizedBox(
          height: 320,
          child: AppEmptyState(
            title: '找不到这个问题',
            description: '它可能已经被撤回，回到问题列表看看。',
          ),
        ),
      );
    }
    final (status, _) = issueStatus(issue);
    final source = issueSource(issue);
    final canOpenSource =
        issue.sourceId.isNotEmpty &&
        (issue.sourceType == 'artwork' || issue.sourceType == 'exam');
    return AppDrawer(
      width: AppSize.drawerWide,
      title: issue.title,
      subtitle: widget.student
          ? '${issue.teacherName}老师 · ${issue.subject}'
          : '${issue.studentName} · ${issue.subject}',
      actions: [
        if (issue.canResolve)
          AppButton(
            label: '标记为已解决',
            loading: _saving,
            onTap: () => _resolve(issue),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AppStatusTag(
                label: status,
                tone: issue.resolved
                    ? AppTone.success
                    : (issue.due ? AppTone.warning : AppTone.neutral),
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Text(
                  [
                    '${issueDate(issue.createdAt)}提出',
                    if (issue.resolved)
                      '${issueDate(issue.resolvedAt)}解决'
                    else if (issue.reviewAt.isNotEmpty)
                      '计划${issueDate(issue.reviewAt)}复查',
                  ].join(' · '),
                  style: AppText.body13,
                ),
              ),
            ],
          ),
          const _Gap(),
          AppSectionTitle(title: widget.student ? '老师看到的表现' : '观察到的表现'),
          const SizedBox(height: AppSpace.s8),
          Text(
            issue.observation.isEmpty ? '没有填写。' : issue.observation,
            style: issue.observation.isEmpty
                ? AppText.body13
                : AppText.body14,
          ),
          const SizedBox(height: AppSpace.s20),
          const AppSectionTitle(title: '学习建议'),
          const SizedBox(height: AppSpace.s8),
          Text(issue.suggestion, style: AppText.body14),
          const _Gap(),
          _Line(
            label: '提出老师',
            value: issue.teacherName,
          ),
          if (!widget.student) _Line(label: '学生', value: issue.studentName),
          if (source.isNotEmpty)
            _Line(
              label: '来源',
              value: source,
              trailing: canOpenSource
                  ? Transform.translate(
                      offset: const Offset(AppSpace.s12, 0),
                      child: AppPlainButton(
                        label: issue.sourceType == 'artwork' ? '看作品' : '看试卷',
                        onTap: () => _openSource(issue),
                      ),
                    )
                  : null,
            ),
          if (issue.resolved) ...[
            const _Gap(),
            const AppSectionTitle(title: '复查结果'),
            const SizedBox(height: AppSpace.s8),
            Text(
              issue.resolutionNote.isEmpty ? '复查后已解决。' : issue.resolutionNote,
              style: AppText.body14,
            ),
          ] else if (issue.canResolve) ...[
            const _Gap(),
            AppInputField(
              controller: _note,
              label: '复查说明',
              hint: '写下复查时看到的变化，学生会看到',
              multiline: true,
              minLines: 3,
              maxLines: 5,
              maxLength: 200,
              errorText: _error.isEmpty ? null : _error,
            ),
          ] else if (widget.student) ...[
            const _Gap(),
            Text(
              '按建议练好后，请${issue.teacherName}老师复查，老师确认后这里会变成已解决。',
              style: AppText.body13,
            ),
          ],
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.trailing});

  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (value.isEmpty) return const SizedBox.shrink();
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label, style: AppText.body13)),
          Expanded(child: Text(value, style: AppText.body14)),
          ?trailing,
        ],
      ),
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s20),
    child: AppRule(),
  );
}
