import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../data/learning_issue_models.dart';
import '../state/learning_issue_controller.dart';

class LearningIssuesPage extends ConsumerWidget {
  const LearningIssuesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(learningIssueSummaryProvider);
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final canResolve = role == 'principal' ||
        role == 'teacher' ||
        role == 'headTeacher';
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('问题列表加载失败：$error')),
        data: (summary) => _LearningIssuesBody(
          summary: summary,
          canResolve: canResolve,
        ),
      ),
    );
  }
}

class _LearningIssuesBody extends StatelessWidget {
  const _LearningIssuesBody({required this.summary, required this.canResolve});

  final LearningIssueSummary summary;
  final bool canResolve;

  @override
  Widget build(BuildContext context) {
    final teachers = summary.byTeacher.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('学生问题', style: AppText.title24),
        const SizedBox(height: 6),
        Text('把作品和试卷中的表现转成可追踪的学习目标，复查后再标记解决。', style: AppText.body13),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _Stat(label: '提出问题', value: '${summary.total}', color: const Color(0xFF715EFE)),
            _Stat(label: '待解决', value: '${summary.openCount}', color: const Color(0xFFFFA450)),
            _Stat(label: '已解决', value: '${summary.resolvedCount}', color: const Color(0xFF2CC7B0)),
            _Stat(label: '解决率', value: '${summary.resolutionRate}%', color: const Color(0xFF48A868)),
          ],
        ),
        if (teachers.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text('教师提出情况', style: AppText.title16),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in teachers)
                AppTag(label: '${entry.key}  ${entry.value} 个'),
            ],
          ),
        ],
        const SizedBox(height: 18),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE8EAF2)),
            ),
            child: ListView.separated(
              padding: const EdgeInsets.all(14),
              itemCount: summary.issues.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (_, index) => _IssueRow(
                issue: summary.issues[index],
                canResolve: canResolve,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE8EAF2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.caption12),
          const SizedBox(height: 7),
          Text(value, style: AppText.displayNumber(size: 24, color: color)),
        ],
      ),
    );
  }
}

class _IssueRow extends ConsumerWidget {
  const _IssueRow({required this.issue, required this.canResolve});

  final LearningIssue issue;
  final bool canResolve;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InkWell(
      onTap: () => _showDetail(context, ref),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF8F8FC),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              issue.resolved ? Icons.check_circle_rounded : Icons.flag_rounded,
              color: issue.resolved
                  ? const Color(0xFF2CC7B0)
                  : const Color(0xFFFFA450),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${issue.studentName} · ${issue.subject} · ${issue.title}', style: AppText.body16),
                  const SizedBox(height: 4),
                  Text(issue.suggestion, style: AppText.body13),
                  const SizedBox(height: 4),
                  Text(
                    '${issue.teacherName} · ${issue.sourceTitle} · 复查 ${issue.reviewAt.isEmpty ? '待安排' : issue.reviewAt}',
                    style: AppText.caption12,
                  ),
                ],
              ),
            ),
            AppStatusTag(
              label: issue.resolved ? '已解决' : '待解决',
              tone: issue.resolved ? AppTone.success : AppTone.warning,
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }

  Future<void> _showDetail(BuildContext context, WidgetRef ref) async {
    await showAppDialog<void>(
      context: context,
      builder: (_) => _IssueDetailDialog(
        issue: issue,
        canResolve: canResolve && !issue.resolved,
      ),
    );
    ref.invalidate(learningIssueSummaryProvider);
  }
}

class _IssueDetailDialog extends ConsumerStatefulWidget {
  const _IssueDetailDialog({required this.issue, required this.canResolve});

  final LearningIssue issue;
  final bool canResolve;

  @override
  ConsumerState<_IssueDetailDialog> createState() => _IssueDetailDialogState();
}

class _IssueDetailDialogState extends ConsumerState<_IssueDetailDialog> {
  final _note = TextEditingController();
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final issue = widget.issue;
    return AppDialog(
      title: '${issue.studentName} · ${issue.title}',
      message: '${issue.teacherName} · ${issue.sourceTitle}',
      width: 600,
      fillActions: false,
      actions: [
        AppButton(
          label: '关闭',
          variant: AppButtonVariant.secondary,
          onTap: _saving ? null : () => Navigator.of(context).pop(),
        ),
        if (widget.canResolve)
          AppButton(
            label: '标记为已解决',
            loading: _saving,
            onTap: _resolve,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _DetailLine(label: '表现', value: issue.observation),
          const SizedBox(height: AppSpace.s12),
          _DetailLine(label: '学习建议', value: issue.suggestion),
          const SizedBox(height: AppSpace.s12),
          _DetailLine(label: '来源', value: issue.sourceTitle),
          if (issue.resolved) ...[
            const SizedBox(height: AppSpace.s12),
            _DetailLine(label: '解决说明', value: issue.resolutionNote),
            if (issue.resolvedAt.isNotEmpty)
              Text('解决时间：${issue.resolvedAt}', style: AppText.caption12),
          ] else if (widget.canResolve) ...[
            const SizedBox(height: AppSpace.s16),
            AppInputField(
              controller: _note,
              label: '解决说明（可选）',
              hint: '记录复查后看到的变化',
              multiline: true,
              minLines: 2,
              maxLines: 4,
              errorText: _error.isEmpty ? null : _error,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _resolve() async {
    setState(() {
      _saving = true;
      _error = '';
    });
    final error = await ref.read(learningIssueMutationProvider).resolve(
          widget.issue.id,
          _note.text.trim(),
        );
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
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.caption12),
          const SizedBox(height: 4),
          Text(value.isEmpty ? '未填写' : value, style: AppText.body14),
        ],
      );
}
