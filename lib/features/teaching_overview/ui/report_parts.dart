import 'package:flutter/material.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/art/art_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../artworks/data/artwork_models.dart';
import '../../study_center/data/study_logic.dart';
import '../../study_center/ui/student/student_line_chart.dart';
import '../data/teaching_report_models.dart';

/// 分区之间：留 24，画一条细线，再留 24。
class ReportSectionGap extends StatelessWidget {
  const ReportSectionGap({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
      child: AppRule(),
    );
  }
}

/// 主栏加侧栏；主栏不足 480 时上下排。
class ReportColumns extends StatelessWidget {
  const ReportColumns({
    required this.wide,
    required this.main,
    required this.side,
    super.key,
  });

  final bool wide;
  final Widget main;
  final Widget side;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final gap = AppPageBody.columnGap(wide);
        final sideWidth = AppPageBody.sideWidth(wide);
        if (box.maxWidth - gap - sideWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [main, const ReportSectionGap(), side],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: main),
            SizedBox(width: gap),
            SizedBox(width: sideWidth, child: side),
          ],
        );
      },
    );
  }
}

/// 一个并排的数：名称、数字（带单位）、一句说明。[warn] 为 true 时名称前一个琥珀色
/// 圆点、数字用琥珀色，表示有超时要处理。
class ReportMetric {
  const ReportMetric({
    required this.label,
    required this.value,
    this.unit = '',
    this.caption = '',
    this.warn = false,
    this.onTap,
  });

  final String label;
  final String value;
  final String unit;
  final String caption;
  final bool warn;

  /// 点这个数筛出对应的明细（点评链里的超时数）。
  final VoidCallback? onTap;
}

/// 几个数并排，中间竖线隔开。报表首屏的概况，数字不带颜色（超时除外）。
class ReportMetricStrip extends StatelessWidget {
  const ReportMetricStrip({required this.items, this.size = 24, super.key});

  final List<ReportMetric> items;

  /// 数字字号：三个以内用 24，更多时用 20。
  final double size;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) AppRule.vertical(gap: size > 20 ? AppSpace.s32 + 1 : 25),
            Expanded(
              child: _MetricBlock(item: items[i], size: size),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricBlock extends StatelessWidget {
  const _MetricBlock({required this.item, required this.size});

  final ReportMetric item;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = item.warn ? AppColors.warning : AppColors.ink;
    final label = [
      item.label,
      '${item.value}${item.unit}',
      if (item.caption.isNotEmpty) item.caption,
    ].join('，');
    final block = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (item.warn) ...[
              const ReportDot(color: AppColors.warning),
              const SizedBox(width: AppSpace.s4),
            ],
            Flexible(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption12,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s4),
        Text.rich(
          TextSpan(
            text: item.value,
            children: [
              if (item.unit.isNotEmpty)
                TextSpan(text: ' ${item.unit}', style: AppText.caption12),
            ],
          ),
          maxLines: 1,
          style: AppText.number(size: size, color: color),
        ),
        if (item.caption.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            item.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12,
          ),
        ],
      ],
    );
    final onTap = item.onTap;
    if (onTap != null) {
      return AppPressable(onTap: onTap, semanticLabel: label, child: block);
    }
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: block,
    );
  }
}

/// 8 的状态圆点。
class ReportDot extends StatelessWidget {
  const ReportDot({required this.color, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// 圆点加文字的状态，例如「● 点评超时」。
class ReportStatus extends StatelessWidget {
  const ReportStatus({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReportDot(color: color),
        const SizedBox(width: AppSpace.s8),
        Text(
          label,
          maxLines: 1,
          style: AppText.body13.copyWith(
            color: color == AppColors.warning
                ? AppColors.warning
                : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// 列表行尾的浅灰箭头。
class ReportChevron extends StatelessWidget {
  const ReportChevron({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 24,
      child: Align(
        alignment: Alignment.centerRight,
        child: Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: AppColors.textPlaceholder,
        ),
      ),
    );
  }
}

/// 一份作品在点评链上走到哪一步。
({String label, Color color}) artworkChainStatus(ArtworkSummary work) {
  if (work.overdue) return (label: '点评超时', color: AppColors.warning);
  if (work.leadOverdue) return (label: '复核超时', color: AppColors.warning);
  if (work.hasPrincipalComment) {
    return (label: '校长已点评', color: AppColors.success);
  }
  if (work.leadStatus == ArtworkLeadStatus.done) {
    return (label: '组长已点评', color: AppColors.success);
  }
  if (work.reviewed) return (label: '已点评', color: AppColors.success);
  return (label: '待点评', color: AppColors.textPlaceholder);
}

/// 作品一行：小图（原比例放在中性灰底上）、名称、「学生 · 科目 · 点评进度」、状态和箭头，
/// 整行点开作品。
class ReportWorkRow extends StatelessWidget {
  const ReportWorkRow({required this.work, required this.onTap, super.key});

  final ArtworkSummary work;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final status = artworkChainStatus(work);
    final subject = ArtSubject.tryParse(work.subject)?.label ?? work.subject;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPressable(
          onTap: onTap,
          semanticLabel: '${work.title}，${work.studentName}，${status.label}',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
            child: Row(
              children: [
                SizedBox.square(
                  dimension: 56,
                  child: AppImageTile.frame(
                    child: ColoredBox(
                      color: AppColors.canvas,
                      child: AppImage(src: work.coverUrl, fit: BoxFit.contain),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        work.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body14Strong,
                      ),
                      Text(
                        [
                          work.studentName,
                          subject,
                          '${work.reviewedCount}/${work.teacherCount} 位任课老师已点评',
                        ].where((part) => part.isNotEmpty).join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption12,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpace.s16),
                ReportStatus(label: status.label, color: status.color),
                const SizedBox(width: AppSpace.s8),
                const ReportChevron(),
              ],
            ),
          ),
        ),
        const AppRule(),
      ],
    );
  }
}

/// 一条折线加数据表：分区标题右边切换。线用中性灰，只有最新一点标紫，每点标数，
/// 纵轴从 0 起。没有数的点不画，数据表里写「—」。
class ReportLineSection extends StatefulWidget {
  const ReportLineSection({
    required this.title,
    required this.points,
    required this.columnLabel,
    this.nameLabel = '日期',
    this.note = '',
    this.percent = false,
    this.height = 220,
    this.trailing,
    super.key,
  });

  final String title;
  final String note;

  /// 横轴的名称（日期）、数据表里的名称（为空时用横轴的名称）和数值。
  final List<({String label, String detail, double? value})> points;

  /// 数据表里数值那一列和名称那一列的表头。
  final String columnLabel;
  final String nameLabel;
  final bool percent;
  final double height;

  /// 分区标题右边、切换按钮前面的次要操作。
  final Widget? trailing;

  @override
  State<ReportLineSection> createState() => _ReportLineSectionState();
}

class _ReportLineSectionState extends State<ReportLineSection> {
  bool _table = false;

  String _value(double value) {
    final text = formatScore(value);
    return widget.percent ? '$text%' : text;
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.points;
    final valued = [
      for (final point in points)
        if (point.value != null) point,
    ];
    final spoken = [
      for (final point in points)
        '${point.label} ${point.value == null ? '暂无数据' : _value(point.value!)}',
    ].join('；');
    final Widget body;
    if (valued.isEmpty) {
      body = SizedBox(
        height: 120,
        child: Center(child: Text('暂无可展示的数据', style: AppText.body13)),
      );
    } else if (_table) {
      body = AppDataTable(
        semanticLabel: widget.title,
        columns: [
          AppTableColumn(widget.nameLabel, flex: 3),
          AppTableColumn(widget.columnLabel, flex: 2, numeric: true),
        ],
        rows: [
          for (final (index, point) in points.indexed)
            AppTableRow([
              point.detail.isEmpty ? point.label : point.detail,
              point.value == null ? '—' : _value(point.value!),
            ], emphasis: index == points.length - 1),
        ],
      );
    } else {
      final high = valued
          .map((point) => point.value!)
          .fold<double>(1, (m, v) => v > m ? v : m);
      body = SizedBox(
        height: widget.height,
        child: StudyLineChart(
          points: [
            for (final point in valued)
              StudyLinePoint(
                label: point.label,
                value: point.value!,
                valueText: _value(point.value!),
              ),
          ],
          axis: widget.percent
              ? niceAxis(0, 100, floor: 0, ceiling: 100)
              : niceAxis(0, high, floor: 0),
          semanticLabel: '${widget.title}：$spoken',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: widget.title,
          note: widget.note,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ?widget.trailing,
              if (valued.isNotEmpty)
                Transform.translate(
                  offset: const Offset(AppSpace.s12, 0),
                  child: AppIconAction(
                    icon: _table
                        ? Icons.show_chart_rounded
                        : Icons.table_rows_outlined,
                    size: 18,
                    semanticLabel: _table
                        ? '${widget.title}：看图表'
                        : '${widget.title}：看数据表',
                    onTap: () => setState(() => _table = !_table),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        body,
      ],
    );
  }
}

/// 一科的分项观察：科目标签加「构图 3.2 · 造型 3.1」，5 级评价。
class ReportDimensionGroup extends StatelessWidget {
  const ReportDimensionGroup({
    required this.group,
    this.detailed = false,
    super.key,
  });

  final TeachingDimensionGroup group;

  /// 写出样本数和时间范围（学生详情里）。
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final subject = group.subject;
    final known = ArtSubject.tryParse(subject) != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTag.subject(subject, otherNeutral: !known),
          const SizedBox(height: AppSpace.s8),
          if (!group.hasSample)
            Text('暂无有效分项样本，任课老师完成分项点评后显示。', style: AppText.body13)
          else ...[
            Wrap(
              spacing: AppSpace.s16,
              runSpacing: AppSpace.s4,
              children: [
                for (final item in group.items)
                  Text.rich(
                    TextSpan(
                      text: '${item.name} ',
                      style: AppText.body14,
                      children: [
                        TextSpan(
                          text: reportNumber(item.level),
                          style: AppText.number(size: 14),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (detailed) ...[
              const SizedBox(height: AppSpace.s4),
              Text(
                '最近 ${group.sampleCount} 份作品 · ${group.reviewCount} 条任课点评 · '
                '${reportShortDate(group.fromDate)}—${reportShortDate(group.toDate)}',
                style: AppText.caption12,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// 数字：整数不带小数，其余一位小数；缺少时「—」。
String reportNumber(Object? raw) {
  if (raw is! num) return '—';
  return raw.toStringAsFixed(raw % 1 == 0 ? 0 : 1);
}

/// 带单位的数：百分号紧跟，其余空一格。
String reportValue(Object? raw, String unit) {
  if (raw is! num) return '—';
  final text = reportNumber(raw);
  if (unit.isEmpty) return text;
  return unit == '%' ? '$text%' : '$text $unit';
}

/// 升降：正数带「+」。
String reportChange(Object? raw) =>
    raw is num && raw > 0 ? '+${reportNumber(raw)}' : reportNumber(raw);

/// `2026-11-30` → `11-30`。
String reportShortDate(String date) =>
    date.length >= 10 ? date.substring(5, 10) : date;

/// `2026-11-30 12:27:41` → `11-30 12:27`。
String reportShortTime(String time) =>
    time.length >= 16 ? time.substring(5, 16) : time;
