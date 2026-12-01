import 'package:flutter/material.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/ui/ui.dart';
import '../../admissions/data/admissions_models.dart';
import '../../learning_issues/data/learning_issue_models.dart';
import '../data/teaching_overview_repository.dart';

/// 分区之间：留 24，画一条细线，再留 24。
class PrincipalSectionGap extends StatelessWidget {
  const PrincipalSectionGap({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
      child: AppRule(),
    );
  }
}

/// 一个关键数字：名称、24 号数字、一句说明，整块点开对应的报表。
class PrincipalMetric {
  const PrincipalMetric({
    required this.label,
    required this.value,
    required this.caption,
    required this.onTap,
  });

  final String label;
  final String value;
  final String caption;
  final VoidCallback onTap;
}

/// 三个关键数字并排，中间竖线隔开。
class PrincipalMetrics extends StatelessWidget {
  const PrincipalMetrics({required this.items, super.key});

  final List<PrincipalMetric> items;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const AppRule.vertical(gap: AppSpace.s32 + 1),
            Expanded(child: _MetricBlock(item: items[i])),
          ],
        ],
      ),
    );
  }
}

class _MetricBlock extends StatelessWidget {
  const _MetricBlock({required this.item});

  final PrincipalMetric item;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: item.onTap,
      semanticLabel: '${item.label} ${item.value}，${item.caption}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(item.label, style: AppText.caption12),
          const SizedBox(height: AppSpace.s4),
          Text(item.value, maxLines: 1, style: AppText.number(size: 24)),
          const SizedBox(height: AppSpace.s4),
          Text(
            item.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12,
          ),
        ],
      ),
    );
  }
}

/// 近期作品：三张，按原比例完整显示在中性灰底上，名称和「学生 · 科目」写在图下。
class PrincipalRecentWorks extends StatelessWidget {
  const PrincipalRecentWorks({
    required this.works,
    required this.wide,
    required this.onOpen,
    super.key,
  });

  final List<TeachingRow> works;
  final bool wide;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final gap = AppPageBody.tileGap(wide);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: '近期作品',
          trailing: Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: AppPlainButton(label: '查看作品档案', onTap: () => onOpen('')),
          ),
        ),
        const SizedBox(height: AppSpace.s12),
        if (works.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
            child: Text('当前校区暂无作品', style: AppText.body13),
          )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) SizedBox(width: gap),
                Expanded(
                  child: i < works.length
                      ? _WorkTile(work: works[i], onOpen: onOpen)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

class _WorkTile extends StatelessWidget {
  const _WorkTile({required this.work, required this.onOpen});

  final TeachingRow work;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final subject = teachingText(work['subject']);
    final subjectLabel = ArtSubject.tryParse(subject)?.label ?? subject;
    return AppImageTile(
      image: AppImageTile.frame(
        aspectRatio: 4 / 3,
        child: ColoredBox(
          color: AppColors.canvas,
          child: AppImage(
            src: teachingText(work['coverUrl']),
            fit: BoxFit.contain,
          ),
        ),
      ),
      title: teachingText(work['title']),
      meta: [
        teachingText(work['studentName']),
        subjectLabel,
      ].where((part) => part.isNotEmpty).join(' · '),
      onTap: () => onOpen(teachingText(work['id'])),
    );
  }
}

/// 教学报表入口：每行一份报表，名称和一句说明，右边一个当前数字，整行点开看明细。
class PrincipalReportList extends StatelessWidget {
  const PrincipalReportList({
    required this.data,
    required this.admissions,
    required this.learningIssues,
    required this.onOpen,
    required this.onAdmissions,
    required this.onLearningIssues,
    super.key,
  });

  final TeachingRow data;
  final AdmissionsOverview? admissions;
  final LearningIssueSummary? learningIssues;
  final Future<void> Function(TeachingReport report, [String parameter]) onOpen;
  final VoidCallback onAdmissions;
  final VoidCallback onLearningIssues;

  @override
  Widget build(BuildContext context) {
    final attendance = teachingRow(data['attendance']);
    String ratio(Object? present, Object? expected) =>
        '${principalNumber(present)} / ${principalNumber(expected)}';
    final admission = admissions;
    final issues = learningIssues;
    final overdue = data['overdueReviews'];
    // 模考均分和点评及时率已经是上面的关键数字，这两行不再重复。
    final rows = <(String, String, String, VoidCallback)>[
      ('班级学情', '各校区、各班的月考成绩', '', () => onOpen(TeachingReport.classes)),
      ('老师履职', '点评及时率与课堂签课', '', () => onOpen(TeachingReport.teachers)),
      (
        '招生工作',
        '采单、沟通与成交进展',
        admission == null
            ? '加载中'
            : '${admission.total} 条 · 成交 ${admission.wonCount}',
        onAdmissions,
      ),
      (
        '学生问题',
        '教师提出与复查解决情况',
        issues == null
            ? '加载中'
            : '提出 ${issues.total} · 解决 ${issues.resolvedCount}',
        onLearningIssues,
      ),
      (
        '作品点评链',
        '学生提交、任课老师点评、组长点评到校长查看',
        '超时 ${principalNumber(data['overdueReviews'])} 份',
        () => onOpen(TeachingReport.reviewChain),
      ),
      (
        '需要关注的学生',
        '成绩下滑、缺勤或长时间未交作品',
        '${principalNumber(data['attentionCount'])} 人',
        () => onOpen(TeachingReport.attention),
      ),
    ];
    final today = <(String, String, String, VoidCallback)>[
      (
        '学生到校',
        '已签到 / 应到',
        ratio(attendance['studentPresent'], attendance['studentExpected']),
        () => onOpen(TeachingReport.attendance, 'students'),
      ),
      (
        '老师在岗',
        '已签课 / 有课老师',
        ratio(attendance['teacherPresent'], attendance['teacherExpected']),
        () => onOpen(TeachingReport.attendance, 'teachers'),
      ),
    ];
    Widget list(List<(String, String, String, VoidCallback)> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpace.s4),
        const AppRule(),
        for (final (name, description, value, onTap) in items) ...[
          _ReportRow(
            name: name,
            description: description,
            value: value,
            warn: name == '作品点评链' && overdue is num && overdue > 0,
            onTap: onTap,
          ),
          const AppRule(),
        ],
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '教学报表', note: '点一行查看明细'),
        list(rows),
        const SizedBox(height: AppSpace.s24),
        const AppSectionTitle(title: '今日到校'),
        list(today),
      ],
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.name,
    required this.description,
    required this.value,
    required this.onTap,
    this.warn = false,
  });

  final String name;
  final String description;

  /// 当前的数；为空时这一行只有名称和说明。
  final String value;
  final VoidCallback onTap;

  /// 有超时要处理：数字前一个琥珀色圆点，数字用琥珀色。
  final bool warn;

  static final _numeric = RegExp(r'^[\d.%/ —-]+$');

  @override
  Widget build(BuildContext context) {
    final style = _numeric.hasMatch(value)
        ? AppText.number(size: 14)
        : AppText.body14;
    return AppPressable(
      onTap: onTap,
      semanticLabel: value.isEmpty ? name : '$name $value',
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body14Strong,
                    ),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption12,
                    ),
                  ],
                ),
              ),
              if (value.isNotEmpty) ...[
                const SizedBox(width: AppSpace.s8),
                if (warn) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.warning,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpace.s4),
                ],
                Text(
                  value,
                  maxLines: 1,
                  style: warn
                      ? style.copyWith(color: AppColors.warning)
                      : style,
                ),
              ],
              const SizedBox(width: AppSpace.s4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.textPlaceholder,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 与教学数据相关的管理入口，一行一个。审批与信箱在「今日工作」里。
class PrincipalManagementList extends StatelessWidget {
  const PrincipalManagementList({required this.entries, super.key});

  final List<(String, VoidCallback)> entries;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '常用管理'),
        const SizedBox(height: AppSpace.s4),
        const AppRule(),
        for (final (label, onTap) in entries) ...[
          AppPressable(
            onTap: onTap,
            semanticLabel: label,
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  Expanded(child: Text(label, style: AppText.body14)),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.textPlaceholder,
                  ),
                ],
              ),
            ),
          ),
          const AppRule(),
        ],
      ],
    );
  }
}

String principalDate(Object? value) {
  final parsed = DateTime.tryParse(teachingText(value));
  return parsed == null ? '' : '${parsed.year}年${parsed.month}月${parsed.day}日';
}

String principalNumber(Object? value, {String suffix = ''}) => value is num
    ? '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}$suffix'
    : '—';

String principalChange(Object? value) => value is num && value > 0
    ? '+${principalNumber(value)}'
    : principalNumber(value);
