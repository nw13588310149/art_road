import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import 'report_parts.dart';
import 'teaching_student_class_drawer.dart';

/// 班级学情 / 本组学情：上面是各班最近一次模考的均分表，点一行选班；下面是这个班的
/// 均分走势（主栏）和分项观察（侧栏）。
class TeachingClassesView extends StatefulWidget {
  const TeachingClassesView({
    required this.classes,
    required this.request,
    required this.wide,
    super.key,
  });

  final List<TeachingClassStat> classes;
  final TeachingRequest request;
  final bool wide;

  @override
  State<TeachingClassesView> createState() => _TeachingClassesViewState();
}

class _TeachingClassesViewState extends State<TeachingClassesView> {
  String _selected = '';

  @override
  Widget build(BuildContext context) {
    final classes = widget.classes;
    if (classes.isEmpty) {
      return const AppCard(
        child: SizedBox(
          height: 280,
          child: AppEmptyState(
            icon: Icons.groups_outlined,
            title: '暂无班级成绩',
            description: '模考出分后会按班级列出均分',
          ),
        ),
      );
    }
    final current =
        classes.where((c) => c.id == _selected).firstOrNull ?? classes.first;
    String examOf(TeachingClassStat item) => item.latest == null
        ? '暂无模考'
        : '${item.latest!.name} · ${reportShortDate(item.latest!.date)}';
    final exams = {for (final item in classes) examOf(item)};
    final sameExam = exams.length == 1 ? exams.first : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSectionTitle(
                title: '各班成绩',
                note: [
                  if (classes.length > 1) '${classes.length} 个班',
                  sameExam ?? '最近一次模考均分',
                  if (classes.length > 1) '点一行看这个班',
                ].join(' · '),
              ),
              const SizedBox(height: AppSpace.s8),
              AppDataTable(
                semanticLabel: '各班最近一次模考均分',
                columns: [
                  const AppTableColumn('班级', flex: 3),
                  if (sameExam == null) const AppTableColumn('最近模考', flex: 3),
                  const AppTableColumn('均分', flex: 2, numeric: true),
                  const AppTableColumn('较上次', flex: 2, numeric: true),
                ],
                rows: [
                  for (final item in classes)
                    AppTableRow(
                      [
                        _ClassName(stat: item, selected: item.id == current.id),
                        if (sameExam == null) examOf(item),
                        reportNumber(item.latest?.mean),
                        reportChange(item.change),
                      ],
                      emphasis: item.id == current.id,
                      onTap: classes.length > 1
                          ? () => setState(() => _selected = item.id)
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        ReportColumns(
          wide: widget.wide,
          main: ReportLineSection(
            title: '${current.name} · 均分走势',
            note: current.exams.isEmpty ? '' : '${current.exams.length} 次模考',
            nameLabel: '考试',
            columnLabel: '均分',
            trailing: current.hasStudents
                ? AppPlainButton(
                    label: '查看班级学生',
                    semanticLabel: '查看${current.name}的学生',
                    onTap: () => showTeachingClassStudents(
                      context,
                      request: widget.request,
                      stat: current,
                    ),
                  )
                : null,
            points: [
              for (final exam in current.exams)
                (
                  label: reportShortDate(exam.date),
                  detail: '${exam.name} · ${reportShortDate(exam.date)}',
                  value: exam.mean,
                ),
            ],
          ),
          side: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppSectionTitle(title: '分项观察', note: '近期作品 · 5 级评价'),
              if (current.dimensions.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s12),
                  child: Text('暂无分项样本', style: AppText.body13),
                ),
              for (final (index, group) in current.dimensions.indexed) ...[
                if (index > 0) const AppRule(),
                ReportDimensionGroup(group: group),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ClassName extends StatelessWidget {
  const _ClassName({required this.stat, required this.selected});

  final TeachingClassStat stat;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          stat.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: selected ? AppText.body14Strong : AppText.body14,
        ),
        Text(
          [
            stat.campus,
            if (stat.hasStudents) '${stat.studentCount} 人',
          ].where((part) => part.isNotEmpty).join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.caption12,
        ),
      ],
    );
  }
}
