import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/art/art_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../today/ui/today_style.dart';
import '../../data/study_logic.dart';

/// 分数段分布：一个系列，用今日图表的配色，人数最多的一档用品牌紫渐变，
/// 其余用浅紫；柱顶标人数，纵轴从 0 起。可以切到数据表，表里同一档加粗。
class StaffDistributionSection extends StatefulWidget {
  const StaffDistributionSection({
    required this.buckets,
    required this.byGrade,
    required this.subjectLabel,
    super.key,
  });

  final List<ScoreBucket> buckets;
  final bool byGrade;
  final String subjectLabel;

  @override
  State<StaffDistributionSection> createState() =>
      _StaffDistributionSectionState();
}

class _StaffDistributionSectionState extends State<StaffDistributionSection> {
  bool _table = false;

  static const _chartHeight = 220.0;

  @override
  Widget build(BuildContext context) {
    final buckets = widget.buckets;
    final empty = buckets.isEmpty || buckets.every((b) => b.count == 0);
    final title = widget.byGrade ? '档位分布' : '分数段分布';
    final peak = buckets.fold<int>(0, (m, b) => math.max(m, b.count));
    final spoken = [
      for (final bucket in buckets) '${_bucketName(bucket)} ${bucket.count} 人',
    ].join('；');
    final peakNames = [
      for (final bucket in buckets)
        if (peak > 0 && bucket.count == peak) _bucketName(bucket),
    ].join('、');
    final Widget body;
    if (empty) {
      body = const SizedBox(
        height: _chartHeight,
        child: AppEmptyState(
          icon: Icons.bar_chart_rounded,
          title: '暂无分数数据',
          description: '本场考试出分后会按分数段统计人数',
        ),
      );
    } else if (_table) {
      body = AppDataTable(
        semanticLabel: title,
        columns: [
          AppTableColumn(widget.byGrade ? '档位' : '分数段', flex: 3),
          const AppTableColumn('人数', flex: 2, numeric: true),
          const AppTableColumn('占比', flex: 2, numeric: true),
        ],
        rows: [
          for (final bucket in buckets)
            AppTableRow(
              [_bucketName(bucket), '${bucket.count}', '${bucket.percent}%'],
              emphasis: peak > 0 && bucket.count == peak,
            ),
        ],
      );
    } else {
      body = Semantics(
        container: true,
        label: '$title：$spoken。人数最多：$peakNames',
        child: ExcludeSemantics(
          child: SizedBox(
            height: _chartHeight,
            child: CustomPaint(
              size: Size.infinite,
              painter: _DistributionPainter(buckets: buckets, peak: peak),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: title,
          note: widget.byGrade
              ? '按${widget.subjectLabel}档位统计人数'
              : '按${widget.subjectLabel}分段统计人数',
          trailing: empty
              ? null
              : Transform.translate(
                  offset: const Offset(AppSpace.s12, 0),
                  child: AppIconAction(
                    icon: _table
                        ? Icons.bar_chart_rounded
                        : Icons.table_rows_outlined,
                    size: 18,
                    semanticLabel: _table ? '$title：看图表' : '$title：看数据表',
                    onTap: () => setState(() => _table = !_table),
                  ),
                ),
        ),
        const SizedBox(height: AppSpace.s12),
        body,
      ],
    );
  }

  static String _bucketName(ScoreBucket bucket) {
    if (bucket.grade.isEmpty) {
      return '${bucket.rangeLabel.isEmpty ? bucket.label : bucket.rangeLabel} 分';
    }
    return bucket.rangeLabel.isEmpty
        ? bucket.label
        : '${bucket.label}（${bucket.rangeLabel}）';
  }
}

class _DistributionPainter extends CustomPainter {
  _DistributionPainter({required this.buckets, required this.peak});

  final List<ScoreBucket> buckets;

  /// 最多的人数；等于它的柱子画成重点。
  final int peak;

  static const _padLeft = 28.0;
  static const _padRight = 4.0;
  static const _padTop = 22.0;
  static const _labelGap = 6.0;
  static const _lineHeight = 16.0;

  static final _axisStyle = AppText.number(
    size: 12,
    color: AppColors.textTertiary,
  );

  bool get _withRanges => buckets.any(
    (bucket) => bucket.grade.isNotEmpty && bucket.rangeLabel.isNotEmpty,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final padBottom =
        _labelGap + _lineHeight + (_withRanges ? _lineHeight : 0) + 2;
    final plot = Rect.fromLTRB(
      _padLeft,
      _padTop,
      size.width - _padRight,
      size.height - padBottom,
    );
    if (plot.width <= 0 || plot.height <= 0) {
      return;
    }

    final axis = niceAxis(
      0,
      math.max(1, peak).toDouble(),
      integer: true,
      floor: 0,
    );
    final grid = Paint()
      ..color = AppColors.lineSoft
      ..strokeWidth = 1;
    for (final tick in axis.ticks) {
      final y = plot.bottom - axis.fraction(tick) * plot.height;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      _paintText(
        canvas,
        TextSpan(text: formatScore(tick), style: _axisStyle),
        Offset(plot.left - 8, y),
        const Alignment(1, 0),
      );
    }

    final slot = plot.width / buckets.length;
    final barWidth = math.min(40.0, slot * 0.56);
    final radius = Radius.circular(math.min(4.0, barWidth / 4));
    final mutedPaint = Paint()..color = TodayPalette.brandMuted;
    for (var i = 0; i < buckets.length; i++) {
      final bucket = buckets[i];
      final centerX = plot.left + slot * (i + 0.5);
      final height = plot.height * axis.fraction(bucket.count.toDouble());
      if (height > 0) {
        final rect = Rect.fromLTWH(
          centerX - barWidth / 2,
          plot.bottom - height,
          barWidth,
          height,
        );
        canvas.drawRRect(
          RRect.fromRectAndCorners(rect, topLeft: radius, topRight: radius),
          bucket.count == peak
              ? (Paint()
                  ..shader = TodayPalette.barGradient.createShader(rect))
              : mutedPaint,
        );
      }
      _paintText(
        canvas,
        TextSpan(
          children: [
            TextSpan(
              text: '${bucket.count}',
              style: AppText.number(
                size: 12,
                color: bucket.count == 0
                    ? AppColors.textTertiary
                    : AppColors.ink,
              ),
            ),
            TextSpan(text: ' 人', style: AppText.caption12),
          ],
        ),
        Offset(centerX, plot.bottom - height - 4),
        const Alignment(0, 1),
      );
      _paintText(
        canvas,
        TextSpan(
          text: bucket.label,
          style: bucket.grade.isEmpty
              ? _axisStyle.copyWith(color: AppColors.textSecondary)
              : AppText.caption12.copyWith(color: AppColors.textSecondary),
        ),
        Offset(centerX, plot.bottom + _labelGap),
        const Alignment(0, -1),
      );
      if (bucket.grade.isNotEmpty && bucket.rangeLabel.isNotEmpty) {
        _paintText(
          canvas,
          TextSpan(text: bucket.rangeLabel, style: _axisStyle),
          Offset(centerX, plot.bottom + _labelGap + _lineHeight),
          const Alignment(0, -1),
        );
      }
    }
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      Paint()
        ..color = AppColors.line
        ..strokeWidth = 1,
    );
  }

  void _paintText(
    Canvas canvas,
    InlineSpan span,
    Offset anchor,
    Alignment alignment,
  ) {
    final painter = TextPainter(
      text: span,
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    painter.paint(
      canvas,
      Offset(
        anchor.dx - painter.width * (alignment.x + 1) / 2,
        anchor.dy - painter.height * (alignment.y + 1) / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(_DistributionPainter oldDelegate) =>
      !identical(oldDelegate.buckets, buckets) || oldDelegate.peak != peak;
}
