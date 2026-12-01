import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../data/teaching_report_models.dart';
import '../state/teaching_overview_controller.dart';
import '../state/teaching_student_query.dart';
import 'report_parts.dart';

/// 学生的学情与作品：右侧抽屉，成绩走势、作品与目标、分项观察、近期作品。
Future<void> showTeachingStudentDrawer(
  BuildContext context,
  TeachingStudent student,
) {
  final navigator = Navigator.of(context);
  return showAppDrawer<void>(
    context: context,
    builder: (_) => _StudentDrawer(
      student: student,
      onOpenWork: (id) => navigator.pushNamed(
        RoutePaths.artworks,
        arguments: {'artworkId': id},
      ),
    ),
  );
}

/// 记录教学跟进：右侧抽屉，选处理状态、写这次的跟进内容，下面是历史记录。
Future<void> showTeachingFollowUpDrawer(
  BuildContext context,
  TeachingStudentScope scope,
  TeachingStudent student,
) {
  return showAppDrawer<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _FollowUpDrawer(scope: scope, student: student),
  );
}

class _StudentDrawer extends StatelessWidget {
  const _StudentDrawer({required this.student, required this.onOpenWork});

  final TeachingStudent student;
  final ValueChanged<String> onOpenWork;

  @override
  Widget build(BuildContext context) {
    final exams = student.exams;
    final gap = student.goalGap;
    return AppDrawer(
      title: student.name,
      subtitle: [
        student.className,
        student.campus,
      ].where((part) => part.isNotEmpty).join(' · '),
      width: AppSize.drawerWide,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportLineSection(
            title: '模考总分',
            note: exams.isEmpty ? '' : '最近 ${exams.length} 次',
            nameLabel: '考试',
            columnLabel: '总分',
            height: 200,
            points: [
              for (final exam in exams)
                (
                  label: reportShortDate(exam.date),
                  detail: [
                    exam.name,
                    reportShortDate(exam.date),
                    if (exam.rank != null) '总排名第 ${exam.rank} 名',
                  ].join(' · '),
                  value: exam.mean,
                ),
            ],
          ),
          const ReportSectionGap(),
          const AppSectionTitle(title: '作品与目标'),
          const SizedBox(height: AppSpace.s4),
          AppStatRow(
            label: '已提交作品',
            caption: student.latestWork.isEmpty
                ? '还没有提交作品'
                : '最近一次 ${reportShortTime(student.latestWork)}',
            value: '${student.workCount}',
            unit: '份',
          ),
          if (student.goalTarget != null) ...[
            const AppRule(),
            AppStatRow(
              label: '目标综合分',
              caption: gap == null
                  ? '暂无综合分预估'
                  : '目标与预估相差 ${reportChange(gap)} 分',
              value: reportNumber(student.goalTarget),
              unit: '分',
            ),
          ],
          const ReportSectionGap(),
          const AppSectionTitle(title: '分项观察', note: '5 级评价，同一作品多位老师取均值'),
          if (student.dimensions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s8),
              child: Text('暂无有效分项样本，任课老师完成分项点评后显示。', style: AppText.body13),
            ),
          for (final (index, group) in student.dimensions.indexed) ...[
            if (index > 0) const AppRule(),
            ReportDimensionGroup(group: group, detailed: true),
          ],
          if (student.works.isNotEmpty) ...[
            const ReportSectionGap(),
            const AppSectionTitle(title: '近期作品', note: '点一行查看作品和点评'),
            const SizedBox(height: AppSpace.s4),
            const AppRule(),
            for (final work in student.works)
              ReportWorkRow(work: work, onTap: () => onOpenWork(work.id)),
          ],
        ],
      ),
    );
  }
}

class _FollowUpDrawer extends ConsumerStatefulWidget {
  const _FollowUpDrawer({required this.scope, required this.student});

  final TeachingStudentScope scope;
  final TeachingStudent student;

  @override
  ConsumerState<_FollowUpDrawer> createState() => _FollowUpDrawerState();
}

class _FollowUpDrawerState extends ConsumerState<_FollowUpDrawer> {
  final _note = TextEditingController();
  String _status = 'following';
  String _error = '';
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final error = await ref
        .read(teachingOverviewProvider(widget.scope.request).notifier)
        .followUp(widget.student.id, _status, _note.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final student = widget.student;
    final history = student.history;
    return PopScope(
      canPop: !_busy,
      child: AppDrawer(
        title: '记录跟进',
        subtitle: [
          student.name,
          student.className,
        ].where((part) => part.isNotEmpty).join(' · '),
        width: AppSize.drawerWide,
        onClose: _busy ? () {} : () => Navigator.pop(context),
        actions: [
          AppPlainButton(
            label: '取消',
            onTap: _busy ? null : () => Navigator.pop(context),
          ),
          AppButton(
            label: '保存跟进记录',
            loading: _busy,
            onTap: _busy ? null : _save,
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '记录已采取的沟通、练习安排与下次复查要点。处理状态用于协作，不会修改学生分数或自动清除关注信号。',
              style: AppText.body13,
            ),
            const SizedBox(height: AppSpace.s20),
            const AppFieldLabel('处理状态'),
            AppFilterBar<String>(
              items: [
                for (final entry in teachingFollowStatuses.entries)
                  AppFilterItem(value: entry.key, label: entry.value),
              ],
              value: _status,
              onChanged: (value) => setState(() => _status = value),
            ),
            const SizedBox(height: AppSpace.s12),
            AppInputField(
              controller: _note,
              label: '本次跟进内容',
              required: true,
              hint: '沟通结果、练习安排与下次复查要点',
              multiline: true,
              maxLength: 500,
            ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s8),
                child: Text(
                  _error,
                  style: AppText.body13.copyWith(color: AppColors.danger),
                ),
              ),
            const ReportSectionGap(),
            AppSectionTitle(
              title: '历史记录',
              note: history.isEmpty ? '' : '${history.length} 条',
            ),
            const SizedBox(height: AppSpace.s4),
            if (history.isEmpty)
              Text('尚未记录跟进', style: AppText.body13)
            else ...[
              const AppRule(),
              for (final item in history) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [
                          item.owner,
                          teachingFollowStatuses[item.status] ?? '',
                          reportShortTime(item.updatedAt),
                        ].where((part) => part.isNotEmpty).join(' · '),
                        style: AppText.caption12,
                      ),
                      const SizedBox(height: AppSpace.s4),
                      Text(item.note, style: AppText.body14),
                    ],
                  ),
                ),
                const AppRule(),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
