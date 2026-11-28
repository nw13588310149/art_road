import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../state/learning_issue_controller.dart';

/// 从作品点评或月考讲评里，给当前这位学生提出一个可追踪的学习问题。
/// 保存成功返回 true。
Future<bool> showLearningIssueCreateDrawer(
  BuildContext context, {
  required String studentId,
  required String studentName,
  required String subject,
  required String sourceType,
  required String sourceId,
  required String sourceTitle,
}) async {
  final created = await showAppDrawer<bool>(
    context: context,
    builder: (_) => _LearningIssueCreateDrawer(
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

/// 复查时间的几种常用说法，相对今天算出日期。
const _reviewChoices = <(String, int)>[
  ('一周后', 7),
  ('两周后', 14),
  ('一个月后', 30),
];

class _LearningIssueCreateDrawer extends ConsumerStatefulWidget {
  const _LearningIssueCreateDrawer({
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
  ConsumerState<_LearningIssueCreateDrawer> createState() =>
      _LearningIssueCreateDrawerState();
}

class _LearningIssueCreateDrawerState
    extends ConsumerState<_LearningIssueCreateDrawer> {
  final _title = TextEditingController();
  final _observation = TextEditingController();
  final _suggestion = TextEditingController();
  int _reviewDays = 7;
  bool _saving = false;
  final _errors = <String, String>{};

  @override
  void initState() {
    super.initState();
    for (final field in [_title, _observation, _suggestion]) {
      field.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final field in [_title, _observation, _suggestion]) {
      field.dispose();
    }
    super.dispose();
  }

  bool get _dirty => [
    _title,
    _observation,
    _suggestion,
  ].any((field) => field.text.trim().isNotEmpty);

  String get _reviewAt {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day + _reviewDays);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${day.year}-${two(day.month)}-${two(day.day)}';
  }

  Future<void> _leave() async {
    final leave = await showAppConfirm(
      context: context,
      title: '放弃这个问题？',
      message: '已经填写的内容不会保存。',
      confirmLabel: '放弃',
      cancelLabel: '继续填写',
      danger: true,
    );
    if (leave && mounted) {
      for (final field in [_title, _observation, _suggestion]) {
        field.clear();
      }
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _save() async {
    final errors = <String, String>{
      if (_title.text.trim().isEmpty) 'title': '请写一句话说明问题',
      if (_suggestion.text.trim().isEmpty) 'suggestion': '请写下学习建议',
    };
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) return;
    setState(() => _saving = true);
    final error = await ref
        .read(learningIssueMutationProvider)
        .create(
          studentId: widget.studentId,
          subject: widget.subject,
          title: _title.text.trim(),
          observation: _observation.text.trim(),
          suggestion: _suggestion.text.trim(),
          sourceType: widget.sourceType,
          sourceId: widget.sourceId,
          sourceTitle: widget.sourceTitle,
          reviewAt: _reviewAt,
        );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _errors['form'] = error;
      });
      return;
    }
    ref.invalidate(learningIssueSummaryProvider);
    for (final field in [_title, _observation, _suggestion]) {
      field.clear();
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final source = widget.sourceType == 'artwork'
        ? '作品《${widget.sourceTitle}》'
        : widget.sourceTitle;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppDrawer(
        title: '提出学生问题',
        subtitle: [
          widget.studentName,
          widget.subject,
          source,
        ].where((t) => t.isNotEmpty).join(' · '),
        width: AppSize.drawerWide,
        actions: [
          AppPlainButton(
            label: '取消',
            onTap: _saving ? null : () => Navigator.of(context).maybePop(),
          ),
          AppButton(label: '保存问题', loading: _saving, onTap: _save),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.studentName}会在「今日学习」和问题列表里看到。复查时问题解决了，再把它标记为已解决。',
              style: AppText.body13,
            ),
            const SizedBox(height: AppSpace.s20),
            AppInputField(
              controller: _title,
              label: '问题',
              required: true,
              hint: '一句话说明，例如：明暗交界线不够稳定',
              maxLength: 40,
              errorText: _errors['title'],
            ),
            const SizedBox(height: AppSpace.s12),
            AppInputField(
              controller: _observation,
              label: '观察到的表现',
              hint: '在这份作品或试卷里具体看到了什么',
              multiline: true,
              minLines: 2,
              maxLines: 4,
              maxLength: 240,
            ),
            const SizedBox(height: AppSpace.s12),
            AppInputField(
              controller: _suggestion,
              label: '学习建议',
              required: true,
              hint: '例如：学习优秀课件《把明暗交界线画进体积里》，完成两张练习后再复查',
              multiline: true,
              minLines: 3,
              maxLines: 5,
              maxLength: 300,
              errorText: _errors['suggestion'],
            ),
            const SizedBox(height: AppSpace.s12),
            const AppFieldLabel('复查时间'),
            AppFilterBar<int>(
              items: [
                for (final (label, days) in _reviewChoices)
                  AppFilterItem(value: days, label: label),
              ],
              value: _reviewDays,
              onChanged: (value) => setState(() => _reviewDays = value),
            ),
            if (_errors['form'] case final error?)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s12),
                child: Text(
                  error,
                  style: AppText.body13.copyWith(color: AppColors.danger),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
