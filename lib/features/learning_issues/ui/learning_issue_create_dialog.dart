import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../state/learning_issue_controller.dart';

/// 从作品点评或试卷讲评工作台提出一个可追踪的学生问题。
Future<bool> showLearningIssueCreateDialog(
  BuildContext context, {
  required String studentId,
  required String studentName,
  required String subject,
  required String sourceType,
  required String sourceId,
  required String sourceTitle,
}) async {
  final created = await showAppDialog<bool>(
    context: context,
    builder: (_) => _LearningIssueCreateDialog(
      studentId: studentId,
      studentName: studentName,
      subject: subject,
      sourceType: sourceType,
      sourceId: sourceId,
      sourceTitle: sourceTitle,
    ),
  );
  return created ?? false;
}

class _LearningIssueCreateDialog extends ConsumerStatefulWidget {
  const _LearningIssueCreateDialog({
    required this.studentId,
    required this.studentName,
    required this.subject,
    required this.sourceType,
    required this.sourceId,
    required this.sourceTitle,
  });

  final String studentId;
  final String studentName;
  final String subject;
  final String sourceType;
  final String sourceId;
  final String sourceTitle;

  @override
  ConsumerState<_LearningIssueCreateDialog> createState() =>
      _LearningIssueCreateDialogState();
}

class _LearningIssueCreateDialogState
    extends ConsumerState<_LearningIssueCreateDialog> {
  final _title = TextEditingController();
  final _observation = TextEditingController();
  final _suggestion = TextEditingController();
  final _reviewAt = TextEditingController();
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _title.dispose();
    _observation.dispose();
    _suggestion.dispose();
    _reviewAt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '提出学生问题',
      message: '${widget.studentName} · ${widget.subject} · ${widget.sourceTitle}',
      width: 640,
      fillActions: false,
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          onTap: _saving ? null : () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: '保存问题',
          loading: _saving,
          onTap: _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppNotice(
            tone: AppTone.neutral,
            icon: Icons.track_changes_outlined,
            message: '把观察到的表现写具体，学生会在「今日学习」和问题列表里看到。复查后可再标记为已解决。',
          ),
          const SizedBox(height: AppSpace.s16),
          AppInputField(
            controller: _title,
            label: '问题标题',
            hint: '例如：明暗交界线不够稳定',
            required: true,
            maxLength: 40,
            errorText: _error.isEmpty ? null : _error,
          ),
          const SizedBox(height: AppSpace.s12),
          AppInputField(
            controller: _observation,
            label: '观察记录',
            hint: '写下在这份作品或试卷中看到的具体表现（可选）',
            multiline: true,
            minLines: 2,
            maxLines: 4,
            maxLength: 240,
          ),
          const SizedBox(height: AppSpace.s12),
          AppInputField(
            controller: _suggestion,
            label: '学习建议',
            hint: '例如：重点学习《石膏头像的明暗交界线》，完成两张练习后再复查',
            required: true,
            multiline: true,
            minLines: 3,
            maxLines: 5,
            maxLength: 300,
          ),
          const SizedBox(height: AppSpace.s12),
          AppInputField(
            controller: _reviewAt,
            label: '计划复查时间（可选）',
            hint: '例如：2026-12-02',
            keyboardType: TextInputType.datetime,
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final suggestion = _suggestion.text.trim();
    if (title.isEmpty || suggestion.isEmpty) {
      setState(() => _error = '请填写问题标题和学习建议');
      return;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    final error = await ref.read(learningIssueMutationProvider).create(
          studentId: widget.studentId,
          subject: widget.subject,
          title: title,
          observation: _observation.text.trim(),
          suggestion: suggestion,
          sourceType: widget.sourceType,
          sourceId: widget.sourceId,
          sourceTitle: widget.sourceTitle,
          reviewAt: _reviewAt.text.trim(),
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
    Navigator.of(context).pop(true);
  }
}
