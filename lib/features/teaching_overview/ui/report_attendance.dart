import 'package:flutter/material.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/ui/ui.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import 'report_parts.dart';

/// 今日到校与在岗的两个数：学生已签到 / 应到，老师已签课 / 有课老师。
class AttendanceSummary extends StatelessWidget {
  const AttendanceSummary({required this.attendance, super.key});

  final TeachingAttendance attendance;

  @override
  Widget build(BuildContext context) {
    final a = attendance;
    return ReportMetricStrip(
      items: [
        ReportMetric(
          label: '学生到校',
          value: '${a.studentPresent} / ${a.studentExpected}',
          caption: '已签到 / 应到',
        ),
        ReportMetric(
          label: '老师在岗',
          value: '${a.teacherPresent} / ${a.teacherExpected}',
          caption: '已签课 / 有课老师',
        ),
      ],
    );
  }
}

/// 今天有课、还没签课的老师，一行一位，点一行打开老师档案。
class AbsentTeacherList extends StatelessWidget {
  const AbsentTeacherList({
    required this.teachers,
    required this.onOpen,
    super.key,
  });

  final List<TeachingRow> teachers;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: '未签课老师',
          note: teachers.isEmpty ? '0 人' : '${teachers.length} 人 · 点一行查看老师档案',
        ),
        const SizedBox(height: AppSpace.s4),
        if (teachers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
            child: Text('今天有课的老师都已签课', style: AppText.body13),
          )
        else ...[
          const AppRule(),
          for (final teacher in teachers) ...[
            AppPressable(
              onTap: () => onOpen(teachingText(teacher['id'])),
              semanticLabel: '查看${teachingText(teacher['name'])}的老师档案',
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                  child: Row(
                    children: [
                      AppAvatar(name: teachingText(teacher['name']), size: 32),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              teachingText(teacher['name']),
                              style: AppText.body14Strong,
                            ),
                            Text(
                              [
                                ArtSubject.tryParse(
                                      teachingText(teacher['subject']),
                                    )?.label ??
                                    teachingText(teacher['subject']),
                                teachingText(teacher['campus']),
                              ].where((part) => part.isNotEmpty).join(' · '),
                              style: AppText.caption12,
                            ),
                          ],
                        ),
                      ),
                      const ReportChevron(),
                    ],
                  ),
                ),
              ),
            ),
            const AppRule(),
          ],
        ],
      ],
    );
  }
}
