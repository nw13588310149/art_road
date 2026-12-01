import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/today_models.dart';
import '../today_select.dart';
import '../today_style.dart';

/// 侧栏里的图表：一张一节，中间用细线隔开，不包卡片。
///
/// 「近 7 天完成」是回顾，排在和今天直接相关的图后面。每张图各自订阅自己的内容，
/// 一张图的数变了只重建那一张。
class TodayCharts extends ConsumerWidget {
  const TodayCharts({required this.onOpen, super.key});

  final ValueChanged<TodayAction> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids =
        ref
            .watch(
              todayBoardSlice(
                (board) => [
                  for (final chart in board.charts)
                    if (chart.id != 'week') chart.id,
                  for (final chart in board.charts)
                    if (chart.id == 'week') chart.id,
                ],
                (a, b) => a.join('|') == b.join('|'),
              ),
            )
            ?.value ??
        const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final id in ids)
          TodayChartView(key: ValueKey(id), id: id, onOpen: onOpen),
      ],
    );
  }
}

/// 一张图：标题和口径、结论数字、图（可切到数据表）、一句结论和一个去处。
///
/// 柱状图和折线图可以切到数据表；每张图都有给读屏用的文字版。图表不做动画。
class TodayChartView extends ConsumerStatefulWidget {
  const TodayChartView({required this.id, required this.onOpen, super.key});

  final String id;
  final ValueChanged<TodayAction> onOpen;

  @override
  ConsumerState<TodayChartView> createState() => _TodayChartViewState();
}

class _TodayChartViewState extends ConsumerState<TodayChartView> {
  bool _table = false;

  @override
  Widget build(BuildContext context) {
    final chart = ref
        .watch(
          todayBoardSlice<TodayChart?>(
            (board) => board.chart(widget.id),
            (a, b) => a == null || b == null ? a == b : sameTodayChart(a, b),
          ),
        )
        ?.value;
    if (chart == null) return const SizedBox.shrink();
    final action = chart.action;
    final plotted = chart is TodayColumnsChart || chart is TodayLineChart;
    final Widget body;
    if (chart.isEmpty) {
      body = Text(
        chart.empty.isEmpty ? '暂时没有数据' : chart.empty,
        style: AppText.body13,
      );
    } else if (_table && plotted) {
      body = _DataTable(lines: chart.table);
    } else {
      body = switch (chart) {
        TodayMetersChart() => _Meters(chart: chart),
        TodayColumnsChart() => _described(chart, _Columns(chart: chart)),
        TodayLineChart() => _described(chart, _Line(chart: chart)),
        TodayPartsChart() => _described(chart, _Parts(chart: chart)),
        TodayRoomsChart() => _described(chart, _Rooms(chart: chart)),
        TodayCompareChart() => _described(chart, _Compare(chart: chart)),
      };
    }
    final headline = chart.headline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpace.s24),
        const AppRule(),
        const SizedBox(height: AppSpace.s16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpace.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        chart.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.title16,
                      ),
                    ),
                    if (chart.subtitle.isNotEmpty)
                      Text(
                        chart.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption12,
                      ),
                  ],
                ),
              ),
            ),
            if (plotted && !chart.isEmpty)
              Transform.translate(
                offset: const Offset(AppSpace.s12, -AppSpace.s8),
                child: AppIconAction(
                  icon: _table
                      ? Icons.bar_chart_rounded
                      : Icons.table_rows_outlined,
                  size: 18,
                  semanticLabel: _table
                      ? '${chart.title}：看图表'
                      : '${chart.title}：看数据表',
                  onTap: () => setState(() => _table = !_table),
                ),
              ),
          ],
        ),
        if (headline != null && !chart.isEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          _Headline(headline: headline),
        ],
        const SizedBox(height: AppSpace.s12),
        body,
        if (chart.caption.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          Text(chart.caption, style: AppText.caption12),
        ],
        if (action != null)
          Transform.translate(
            offset: const Offset(-AppSpace.s12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AppPlainButton(
                label: action.label,
                icon: action.type == 'practiceLog' ? Icons.add_rounded : null,
                onTap: () => widget.onOpen(action),
              ),
            ),
          ),
      ],
    );
  }

  /// 图形本身对读屏是一整块，读出每一项的文字版。
  Widget _described(TodayChart chart, Widget plot) => Semantics(
    container: true,
    label: '${chart.title}：${chart.table.join('；')}',
    child: ExcludeSemantics(child: plot),
  );
}

/// 图上方的结论数字：20 号，一屏 32 号的大数字留给今日进度。
class _Headline extends StatelessWidget {
  const _Headline({required this.headline});

  final TodayHeadline headline;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: AppSpace.s8,
      runSpacing: AppSpace.s4,
      children: [
        Text.rich(
          TextSpan(
            text: headline.value,
            style: AppText.number(size: 20),
            children: [
              if (headline.unit.isNotEmpty)
                TextSpan(
                  text: headline.unit == '%' ? '%' : ' ${headline.unit}',
                  style: AppText.caption12,
                ),
            ],
          ),
        ),
        if (headline.label.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(headline.label, style: AppText.caption12),
          ),
        if (headline.delta.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: TodayStatusDot(
              color: headline.deltaGood ? TodayPalette.good : TodayPalette.bad,
              label: headline.delta,
            ),
          ),
      ],
    );
  }
}

/// 数据表：每行一条，和图上的数完全一样。
class _DataTable extends StatelessWidget {
  const _DataTable({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < lines.length; i++) ...[
          if (i > 0) const AppRule(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              lines[i],
              style: AppText.body13.copyWith(color: AppColors.ink),
            ),
          ),
        ],
      ],
    );
  }
}

String _trim(double value) =>
    value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(1);

/// 取一个好读的刻度间隔：1、2、5 乘以 10 的幂。
double _niceStep(double raw) {
  if (raw <= 0) return 1;
  final magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  final ratio = raw / magnitude;
  final nice = ratio <= 1 ? 1 : (ratio <= 2 ? 2 : (ratio <= 5 ? 5 : 10));
  return nice * magnitude;
}

const _noTitles = AxisTitles(sideTitles: SideTitles(showTitles: false));

final _baseline = FlBorderData(
  show: true,
  border: Border(bottom: BorderSide(color: AppColors.line)),
);

TextStyle _valueStyle(bool emphasis) => AppText.number(
  size: 12,
  color: emphasis ? AppColors.ink : AppColors.textSecondary,
);

Widget _axisLabel(String text, {bool emphasis = false}) => Padding(
  padding: const EdgeInsets.only(top: 6),
  child: Text(
    text,
    maxLines: 1,
    style: emphasis
        ? AppText.caption12Strong.copyWith(color: AppColors.ink)
        : AppText.caption12,
  ),
);

// ───────────────────────── 进度条列表 ─────────────────────────

class _Meters extends StatelessWidget {
  const _Meters({required this.chart});

  final TodayMetersChart chart;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < chart.rows.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.s12),
          _MeterRow(row: chart.rows[i]),
        ],
      ],
    );
  }
}

class _MeterRow extends StatelessWidget {
  const _MeterRow({required this.row});

  final TodayMeterRow row;

  @override
  Widget build(BuildContext context) {
    // 状态色只在写着状态的那一行用，其余的进度条是中性的「量」。
    final status = row.tag.isNotEmpty && TodayPalette.isStatus(row.tone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                row.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.body13.copyWith(color: AppColors.ink),
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            Text(row.text, style: AppText.number(size: 13)),
          ],
        ),
        const SizedBox(height: 6),
        AppProgressBar(
          value: row.ratio,
          height: 6,
          color: status ? TodayPalette.tone(row.tone) : TodayPalette.ink,
          trackColor: TodayPalette.track,
        ),
        if (row.caption.isNotEmpty || row.tag.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s4),
          Row(
            children: [
              if (row.tag.isNotEmpty) ...[
                TodayStatusDot(
                  color: TodayPalette.isStatus(row.tone)
                      ? TodayPalette.tone(row.tone)
                      : TodayPalette.caution,
                  label: row.tag,
                ),
                const SizedBox(width: AppSpace.s8),
              ],
              Expanded(
                child: Text(
                  row.caption,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption12,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ───────────────────────── 柱状图 ─────────────────────────

/// 一组同类数量：中性灰的柱子，今天那一根用品牌紫；每根柱子上直接写数。
class _Columns extends StatelessWidget {
  const _Columns({required this.chart});

  final TodayColumnsChart chart;

  @override
  Widget build(BuildContext context) {
    final items = chart.items;
    var high = 1.0;
    for (final item in items) {
      high = math.max(high, math.max(item.value ?? 0, item.total ?? 0));
    }
    // 柱顶留出写数的地方。
    final top = high * 1.25;
    return SizedBox(
      height: 132,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.s16),
        child: BarChart(
          duration: Duration.zero,
          BarChartData(
            minY: 0,
            maxY: top,
            alignment: BarChartAlignment.spaceAround,
            borderData: _baseline,
            gridData: const FlGridData(show: false),
            titlesData: FlTitlesData(
              topTitles: _noTitles,
              rightTitles: _noTitles,
              leftTitles: _noTitles,
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (index < 0 || index >= items.length) {
                      return const SizedBox.shrink();
                    }
                    return _axisLabel(
                      items[index].label,
                      emphasis: items[index].emphasis,
                    );
                  },
                ),
              ),
            ),
            barTouchData: BarTouchData(
              enabled: false,
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => const Color(0x00000000),
                tooltipPadding: EdgeInsets.zero,
                tooltipMargin: 2,
                getTooltipItem: (group, groupIndex, rod, rodIndex) {
                  final item = items[group.x];
                  final value = item.value;
                  if (value == null) return null;
                  return BarTooltipItem(
                    _trim(value),
                    _valueStyle(item.emphasis),
                  );
                },
              ),
            ),
            barGroups: [
              for (var i = 0; i < items.length; i++)
                BarChartGroupData(
                  x: i,
                  showingTooltipIndicators: items[i].value == null
                      ? const []
                      : const [0],
                  barRods: [
                    BarChartRodData(
                      toY: items[i].value ?? 0,
                      width: 16,
                      color: items[i].emphasis
                          ? TodayPalette.brand
                          : TodayPalette.muted,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(3),
                      ),
                      backDrawRodData: BackgroundBarChartRodData(
                        show: items[i].total != null,
                        toY: items[i].total ?? 0,
                        color: TodayPalette.track,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── 折线图 ─────────────────────────

/// 一个数量随时间的变化：纵轴从 0 起，一条中性灰的线，只有最新一点用品牌紫，
/// 每个点直接标数。
class _Line extends StatelessWidget {
  const _Line({required this.chart});

  final TodayLineChart chart;

  @override
  Widget build(BuildContext context) {
    final points = chart.points;
    final values = [for (final p in points) ?p.value];
    final target = chart.target;
    final high = [...values, ?target].reduce(math.max);
    var top = math.max(1.0, high * 1.25);
    if (chart.unit == '%') top = math.min(110, top);
    top = (top / _niceStep(top / 4)).ceil() * _niceStep(top / 4);

    var last = -1;
    for (var i = 0; i < points.length; i++) {
      if (points[i].value != null) last = i;
    }
    final every = points.length > 7 ? 2 : 1;
    final bar = LineChartBarData(
      spots: [
        for (var i = 0; i < points.length; i++)
          points[i].value == null
              ? FlSpot.nullSpot
              : FlSpot(i.toDouble(), points[i].value!),
      ],
      color: TodayPalette.muted,
      barWidth: 2,
      isStrokeJoinRound: true,
      dotData: FlDotData(
        getDotPainter: (spot, percent, bar, index) => spot.x == last
            ? FlDotCirclePainter(
                radius: 4,
                color: TodayPalette.brand,
                strokeWidth: 0,
                strokeColor: TodayPalette.brand,
              )
            : FlDotCirclePainter(
                radius: 3,
                color: AppColors.surface,
                strokeWidth: 2,
                strokeColor: TodayPalette.muted,
              ),
      ),
    );
    final labelled = [
      for (var i = 0; i < points.length; i++)
        if (points[i].value != null && (points.length - 1 - i) % every == 0) i,
    ];
    final plot = SizedBox(
      height: 140,
      child: Padding(
        padding: const EdgeInsets.only(
          top: AppSpace.s16,
          left: AppSpace.s8,
          right: AppSpace.s8,
        ),
        child: LineChart(
          duration: Duration.zero,
          LineChartData(
            minX: 0,
            maxX: math.max(1, points.length - 1).toDouble(),
            minY: 0,
            maxY: top,
            borderData: _baseline,
            gridData: const FlGridData(show: false),
            clipData: const FlClipData.none(),
            extraLinesData: ExtraLinesData(
              horizontalLines: [
                if (target != null)
                  HorizontalLine(
                    y: target,
                    color: AppColors.textTertiary,
                    strokeWidth: 1,
                    dashArray: const [4, 4],
                  ),
              ],
            ),
            titlesData: FlTitlesData(
              topTitles: _noTitles,
              rightTitles: _noTitles,
              leftTitles: _noTitles,
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  interval: 1,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (value != index ||
                        index < 0 ||
                        index >= points.length ||
                        (points.length - 1 - index) % every != 0) {
                      return const SizedBox.shrink();
                    }
                    return _axisLabel(
                      points[index].label,
                      emphasis: index == last,
                    );
                  },
                ),
              ),
            ),
            showingTooltipIndicators: [
              for (final i in labelled)
                ShowingTooltipIndicators([LineBarSpot(bar, 0, bar.spots[i])]),
            ],
            lineTouchData: LineTouchData(
              enabled: false,
              getTouchedSpotIndicator: (bar, indexes) => [
                for (final _ in indexes)
                  const TouchedSpotIndicatorData(
                    FlLine(color: Color(0x00000000), strokeWidth: 0),
                    FlDotData(show: false),
                  ),
              ],
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => const Color(0x00000000),
                tooltipPadding: EdgeInsets.zero,
                tooltipMargin: 4,
                fitInsideHorizontally: true,
                getTooltipItems: (spots) => [
                  for (final spot in spots)
                    LineTooltipItem(
                      _trim(spot.y),
                      _valueStyle(spot.x.toInt() == last),
                    ),
                ],
              ),
            ),
            lineBarsData: [bar],
          ),
        ),
      ),
    );
    if (target == null || chart.targetLabel.isEmpty) return plot;
    // 目标写在图外，不和点上的数挤在一起。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('虚线是目标：${chart.targetLabel}', style: AppText.caption12),
        plot,
      ],
    );
  }
}

// ───────────────────────── 分段条 ─────────────────────────

class _Parts extends StatelessWidget {
  const _Parts({required this.chart});

  final TodayPartsChart chart;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final part in chart.parts)
        if (part.value > 0) part,
    ];
    final total = chart.total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            const gap = 2.0;
            final width = box.maxWidth - gap * (shown.length - 1);
            return Row(
              children: [
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  () {
                    final part = shown[i];
                    // 太窄的一段至少留 6 宽，看得见；数字只在放得下时写在里面。
                    final w = math.max(6.0, width * part.value / total);
                    return Flexible(
                      flex: (w * 100).round(),
                      child: Container(
                        height: 24,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.only(left: 8),
                        decoration: BoxDecoration(
                          color: TodayPalette.tone(part.tone),
                          borderRadius: AppRadius.br4,
                        ),
                        child: w >= 36
                            ? Text(
                                _trim(part.value),
                                maxLines: 1,
                                style: AppText.number(
                                  size: 13,
                                  color: TodayPalette.onTone(part.tone),
                                ),
                              )
                            : null,
                      ),
                    );
                  }(),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: AppSpace.s12),
        Wrap(
          spacing: AppSpace.s16,
          runSpacing: AppSpace.s8,
          children: [
            for (final part in chart.parts)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: TodayPalette.tone(part.tone),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(part.label, style: AppText.body13),
                  const SizedBox(width: 6),
                  Text(
                    '${_trim(part.value)} ${chart.unit}',
                    style: AppText.number(size: 13),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

// ───────────────────────── 宿舍状态格 ─────────────────────────

/// 每间宿舍一格：白底细描边，状态是格子里的一个圆点，图例写着每种颜色的意思。
class _Rooms extends StatelessWidget {
  const _Rooms({required this.chart});

  final TodayRoomsChart chart;

  static const _states = [
    ('done', '已查完'),
    ('pending', '有人没打卡'),
    ('issue', '有晚归或缺勤'),
  ];

  static Color _dot(String state) => switch (state) {
    'issue' => TodayPalette.bad,
    'pending' => TodayPalette.caution,
    _ => TodayPalette.good,
  };

  @override
  Widget build(BuildContext context) {
    final buildings = <String, List<TodayRoom>>{};
    for (final room in chart.rooms) {
      (buildings[room.building] ??= <TodayRoom>[]).add(room);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final entry in buildings.entries) ...[
          Text(entry.key, style: AppText.caption12Strong),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final room in entry.value)
                Container(
                  width: 52,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.br8,
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: _dot(room.state),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              room.name,
                              style: AppText.caption12Strong.copyWith(
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              '${room.checked}/${room.total}',
                              style: AppText.number(
                                size: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),
        ],
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s4,
          children: [
            for (final state in _states)
              TodayStatusDot(color: _dot(state.$1), label: state.$2),
          ],
        ),
      ],
    );
  }
}

// ───────────────────────── 对比表 ─────────────────────────

class _Compare extends StatelessWidget {
  const _Compare({required this.chart});

  final TodayCompareChart chart;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const SizedBox(width: 64),
            for (final column in chart.columns)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: AppSpace.s8),
                  child: Text(
                    column,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption12,
                  ),
                ),
              ),
          ],
        ),
        for (final row in chart.rows) ...[
          const SizedBox(height: AppSpace.s12),
          Row(
            children: [
              SizedBox(
                width: 64,
                child: Text(
                  row.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body13.copyWith(color: AppColors.ink),
                ),
              ),
              for (final cell in row.cells)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: AppSpace.s8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(cell.text, style: AppText.number(size: 13)),
                        const SizedBox(height: 4),
                        AppProgressBar(
                          value: cell.ratio,
                          height: 4,
                          color: TodayPalette.ink,
                          trackColor: TodayPalette.track,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
