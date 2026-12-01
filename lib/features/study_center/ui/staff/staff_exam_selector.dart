import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/study_logic.dart';
import '../../data/study_models.dart';

/// 考试选择：按钮写出当前考试，点开是全部考试的菜单（新 → 旧），
/// 当前项打对勾；阅卷中的考试写明并且不能选。
///
/// [heroStyle] 为 true 时画成渐变头图上的胶囊。
class StaffExamSelector extends StatelessWidget {
  const StaffExamSelector({
    required this.exams,
    required this.selectedId,
    required this.onSelected,
    this.heroStyle = false,
    super.key,
  });

  /// 新 → 旧。
  final List<TeacherExam> exams;
  final String selectedId;
  final ValueChanged<String> onSelected;
  final bool heroStyle;

  @override
  Widget build(BuildContext context) {
    final current = exams.where((e) => e.examId == selectedId).firstOrNull;
    final label = current?.examName ?? '选择考试';
    return Builder(
      builder: (anchor) {
        Future<void> pick() async {
          final picked = await showAppMenu<String>(
            context: anchor,
            width: 260,
            selected: selectedId,
            items: [
              for (final exam in exams)
                AppMenuItem(
                  value: exam.examId,
                  label: exam.isPublished
                      ? '${exam.examName} · ${studyShortDate(exam.examTime)}'
                      : '${exam.examName}（阅卷中）',
                  enabled: exam.isPublished,
                ),
            ],
          );
          if (picked != null) onSelected(picked);
        }

        if (!heroStyle) {
          return AppPlainButton(
            label: label,
            icon: Icons.unfold_more_rounded,
            semanticLabel: '选择考试，当前$label，共 ${exams.length} 场',
            onTap: pick,
          );
        }

        return Tooltip(
          message: '选择考试',
          child: AppPressable(
            semanticLabel: '选择考试，当前$label，共 ${exams.length} 场',
            onTap: pick,
            child: AppDataHeroPill(
              icon: Icons.event_note_outlined,
              label: label,
              trailing: Icons.expand_more_rounded,
            ),
          ),
        );
      },
    );
  }
}
