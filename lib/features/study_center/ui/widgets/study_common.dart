import 'package:flutter/material.dart';

import '../../../../core/art/art_subject.dart';
import '../../../../core/ui/ui.dart';

/// 数字（Manrope）+ 单位（中文字体）。
class StudyNumberText extends StatelessWidget {
  const StudyNumberText(
    this.value, {
    this.unit = '',
    this.size = 16,
    this.color = AppColors.ink,
    this.unitColor = AppColors.textTertiary,
    this.decoration,
    super.key,
  });

  final String value;
  final String unit;
  final double size;
  final Color color;
  final Color unitColor;
  final TextDecoration? decoration;

  @override
  Widget build(BuildContext context) {
    final unitStyle = (size >= 20 ? AppText.body13 : AppText.caption12)
        .copyWith(color: unitColor);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: value,
            style: AppText.number(
              size: size,
              color: color,
            ).copyWith(decoration: decoration, decorationColor: color),
          ),
          if (unit.isNotEmpty) TextSpan(text: unit, style: unitStyle),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 名次：「第 7 名 / 38 人参考」。分母是本场实际参考人数（缺考不计），会小于
/// 在读或班级人数，所以默认写明「人参考」。
class StudyRankText extends StatelessWidget {
  const StudyRankText({
    required this.rank,
    this.total,
    this.totalUnit = '人参考',
    this.size = 16,
    this.color = AppColors.ink,
    super.key,
  });

  final int? rank;
  final int? total;
  final String totalUnit;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final value = rank;
    if (value == null) {
      return Text(
        '—',
        style: AppText.number(size: size, color: AppColors.textTertiary),
      );
    }
    final count = total;
    final small = (size >= 20 ? AppText.body13 : AppText.caption12).copyWith(
      color: AppColors.textSecondary,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '第 ', style: small),
          TextSpan(
            text: '$value',
            style: AppText.number(size: size, color: color),
          ),
          TextSpan(text: ' 名', style: small),
          if (count != null && count > 0) ...[
            TextSpan(
              text: ' / $count',
              style: AppText.number(
                size: size >= 20 ? 16 : 13,
                color: AppColors.textTertiary,
              ),
            ),
            TextSpan(text: ' $totalUnit', style: small),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// 档位标签：A 档用品牌色，D 档及以下用提醒色，其余中性。
class StudyGradeTag extends StatelessWidget {
  const StudyGradeTag({required this.grade, super.key});

  final String grade;

  static AppTone toneOf(String grade) => switch (grade.trim().toUpperCase()) {
    'A' => AppTone.brand,
    'B' || 'C' => AppTone.neutral,
    '' => AppTone.neutral,
    _ => AppTone.warning,
  };

  @override
  Widget build(BuildContext context) {
    final value = grade.trim();
    if (value.isEmpty) {
      return const SizedBox.shrink();
    }
    return AppTag(label: '$value 档', tone: toneOf(value));
  }
}

/// 科目色：三科取 [ArtSubject]，其他课程用品牌紫。
Color studySubjectColor(String subjectName) =>
    ArtSubject.tryParse(subjectName)?.accent ?? AppColors.brand;

String studyPercentText(double? rate) =>
    rate == null ? '—' : '${(rate * 100).round()}%';
