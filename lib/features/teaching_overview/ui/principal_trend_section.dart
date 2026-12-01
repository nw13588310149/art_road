import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/art/art_tokens.dart';
import '../../../core/ui/ui.dart';
import '../../study_center/data/study_logic.dart';
import '../../study_center/ui/student/student_line_chart.dart';
import '../data/teaching_overview_repository.dart';

/// 全校学情的「教学趋势」：近 7 天一个指标一条线，线用中性灰，只有最新一点用品牌紫，
/// 每个点标数，纵轴从 0 起。分区标题右边切指标，图标按钮切到数据表。
class PrincipalTrendSection extends StatefulWidget {
  const PrincipalTrendSection({
    required this.metric,
    required this.onMetricChanged,
    required this.trend,
    required this.onRetry,
    super.key,
  });

  final String metric;
  final ValueChanged<String> onMetricChanged;
  final AsyncValue<Object?> trend;
  final VoidCallback onRetry;

  static const metrics = <(String, String)>[
    ('submissions', '作品提交量'),
    ('timely', '点评及时率'),
    ('attendance', '学生出勤率'),
  ];

  @override
  State<PrincipalTrendSection> createState() => _PrincipalTrendSectionState();
}

class _PrincipalTrendSectionState extends State<PrincipalTrendSection> {
  bool _table = false;

  static const _chartHeight = 220.0;

  bool get _percent => widget.metric != 'submissions';

  String get _label => PrincipalTrendSection.metrics
      .firstWhere(
        (m) => m.$1 == widget.metric,
        orElse: () => PrincipalTrendSection.metrics.first,
      )
      .$2;

  String _value(double value) {
    final text = formatScore(value);
    return _percent ? '$text%' : text;
  }

  static String _day(TeachingRow row) {
    final date = teachingText(row['date']);
    return date.length >= 10 ? date.substring(5, 10) : date;
  }

  @override
  Widget build(BuildContext context) {
    final rows = teachingRows(widget.trend.asData?.value);
    final valued = [
      for (final row in rows)
        if (row['value'] is num) row,
    ];
    final spoken = [
      for (final row in rows)
        '${_day(row)} ${row['value'] is num ? _value((row['value'] as num).toDouble()) : '暂无数据'}',
    ].join('；');

    final Widget body;
    if (widget.trend.isLoading && rows.isEmpty) {
      body = const AppSkeleton(height: _chartHeight);
    } else if (widget.trend.hasError) {
      body = SizedBox(
        height: _chartHeight,
        child: AppErrorState(title: '趋势加载失败', onRetry: widget.onRetry),
      );
    } else if (valued.isEmpty) {
      body = SizedBox(
        height: _chartHeight,
        child: Center(child: Text('暂无趋势数据', style: AppText.body13)),
      );
    } else if (_table) {
      body = AppDataTable(
        semanticLabel: '$_label · 近 7 天',
        columns: [
          const AppTableColumn('日期', flex: 3),
          AppTableColumn(_label, flex: 3, numeric: true),
        ],
        rows: [
          for (final (index, row) in rows.indexed)
            AppTableRow([
              teachingText(row['date']),
              row['value'] is num
                  ? _value((row['value'] as num).toDouble())
                  : '—',
            ], emphasis: index == rows.length - 1),
        ],
      );
    } else {
      final high = valued
          .map((row) => (row['value'] as num).toDouble())
          .fold<double>(1, (m, v) => v > m ? v : m);
      final axis = _percent
          ? niceAxis(0, 100, floor: 0, ceiling: 100)
          : niceAxis(0, high, integer: true, floor: 0);
      body = SizedBox(
        height: _chartHeight,
        child: StudyLineChart(
          points: [
            for (final row in valued)
              StudyLinePoint(
                label: _day(row),
                value: (row['value'] as num).toDouble(),
                valueText: _value((row['value'] as num).toDouble()),
              ),
          ],
          axis: axis,
          semanticLabel: '$_label，近 7 天：$spoken',
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSectionTitle(
          title: '教学趋势',
          note: '近 7 天',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppViewTabs<String>(
                dense: true,
                items: [
                  for (final (value, label) in PrincipalTrendSection.metrics)
                    AppViewTab(value: value, label: label),
                ],
                value: widget.metric,
                onChanged: widget.onMetricChanged,
              ),
              const SizedBox(width: AppSpace.s8),
              Transform.translate(
                offset: const Offset(AppSpace.s12, 0),
                child: AppIconAction(
                  icon: _table
                      ? Icons.show_chart_rounded
                      : Icons.table_rows_outlined,
                  size: 18,
                  semanticLabel: _table ? '教学趋势：看图表' : '教学趋势：看数据表',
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
