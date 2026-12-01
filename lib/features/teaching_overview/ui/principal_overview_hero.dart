import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../today/ui/today_style.dart';
import '../data/teaching_overview_repository.dart';

/// 头图里「先处理」卡片上的一件事。
class PrincipalFocus {
  const PrincipalFocus({
    required this.tag,
    required this.title,
    required this.reason,
    required this.actionLabel,
    required this.onAct,
    required this.icon,
    required this.tint,
    this.urgent = false,
  });

  final String tag;
  final String title;
  final String reason;
  final String actionLabel;
  final VoidCallback onAct;
  final IconData icon;
  final TodayTint tint;

  /// 有超时要处理：标签用红色。
  final bool urgent;
}

/// 全校学情的头图，和「今日工作」同一套样子：品牌紫渐变底，左边日期、校区、一句话，
/// 中间今日到校的进度环，右边一张白卡片写着现在最该处理的事。
class PrincipalOverviewHero extends StatelessWidget {
  const PrincipalOverviewHero({
    required this.dateLabel,
    required this.line,
    required this.note,
    required this.campuses,
    required this.campus,
    required this.onCampus,
    required this.present,
    required this.expected,
    required this.focus,
    required this.onRefresh,
    required this.secondaryLabel,
    required this.onSecondary,
    this.refreshing = false,
    super.key,
  });

  final String dateLabel;
  final String line;

  /// 作品数据的同步口径。
  final String note;

  /// 校区 id 与名称；空 id 是全部校区。
  final List<(String, String)> campuses;
  final String campus;
  final ValueChanged<String> onCampus;
  final num? present;
  final num? expected;
  final PrincipalFocus focus;
  final VoidCallback onRefresh;
  final bool refreshing;
  final String secondaryLabel;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: TodayPalette.heroGradient,
        borderRadius: AppRadius.br16,
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: ExcludeSemantics(child: CustomPaint(painter: _HeroGlow())),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.s20),
            child: LayoutBuilder(
              builder: (context, box) {
                final narrow = box.maxWidth < 780;
                return Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              _Pill(
                                icon: Icons.calendar_today_outlined,
                                label: dateLabel,
                              ),
                              const SizedBox(width: AppSpace.s8),
                              _GlassIconButton(
                                icon: Icons.refresh_rounded,
                                label: '刷新教学数据',
                                enabled: !refreshing,
                                onTap: onRefresh,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.s12),
                          Text(
                            '全校学情',
                            maxLines: 1,
                            style: AppText.title24.copyWith(
                              color: AppColors.onBrand,
                            ),
                          ),
                          const SizedBox(height: AppSpace.s4),
                          Text(
                            line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body14.copyWith(
                              color: AppColors.onBrand.withValues(alpha: 0.86),
                            ),
                          ),
                          const SizedBox(height: AppSpace.s12),
                          _CampusPicker(
                            campuses: campuses,
                            campus: campus,
                            onChanged: onCampus,
                          ),
                          if (note.isNotEmpty) ...[
                            const SizedBox(height: AppSpace.s8),
                            Text(
                              note,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.caption12.copyWith(
                                color: AppColors.onBrand.withValues(
                                  alpha: 0.72,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.s16),
                    _AttendanceRing(
                      present: present,
                      expected: expected,
                      size: narrow ? 104 : 120,
                    ),
                    SizedBox(width: narrow ? AppSpace.s16 : AppSpace.s24),
                    SizedBox(
                      width: narrow ? 264 : 316,
                      child: _FocusCard(
                        focus: focus,
                        secondaryLabel: secondaryLabel,
                        onSecondary: onSecondary,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroGlow extends CustomPainter {
  const _HeroGlow();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(
        Offset(size.width * 0.46, -size.height * 0.2),
        150,
        Paint()..color = const Color(0x1AFFFFFF),
      )
      ..drawCircle(
        Offset(size.width * 0.08, size.height * 1.25),
        120,
        Paint()..color = const Color(0x14FFFFFF),
      )
      ..drawCircle(
        Offset(size.width * 0.98, size.height * 1.1),
        170,
        Paint()..color = const Color(0x12FFFFFF),
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, this.trailing});

  final IconData icon;
  final String label;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: const BoxDecoration(
        color: Color(0x29FFFFFF),
        borderRadius: AppRadius.brPill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.onBrand),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption12Strong.copyWith(color: AppColors.onBrand),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 2),
            Icon(trailing, size: 16, color: AppColors.onBrand),
          ],
        ],
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: AppPressable(
        enabled: enabled,
        semanticLabel: label,
        onTap: onTap,
        child: Container(
          width: 28,
          height: 28,
          decoration: const BoxDecoration(
            color: Color(0x29FFFFFF),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16, color: AppColors.onBrand),
        ),
      ),
    );
  }
}

/// 校区选择：渐变底上的胶囊，点开是菜单。校区多（线上有几十个）时也不占地方。
class _CampusPicker extends StatelessWidget {
  const _CampusPicker({
    required this.campuses,
    required this.campus,
    required this.onChanged,
  });

  final List<(String, String)> campuses;
  final String campus;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final name = campuses
        .firstWhere((c) => c.$1 == campus, orElse: () => ('', '全部校区'))
        .$2;
    return PopupMenuButton<String>(
      tooltip: '选择校区',
      initialValue: campus,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      constraints: const BoxConstraints(minWidth: 160, maxHeight: 360),
      itemBuilder: (context) => [
        for (final (id, label) in campuses)
          PopupMenuItem<String>(
            value: id,
            child: Text(
              label,
              style: id == campus
                  ? AppText.body14Strong.copyWith(color: AppColors.brand)
                  : AppText.body14,
            ),
          ),
      ],
      child: _Pill(
        icon: Icons.apartment_rounded,
        label: name,
        trailing: Icons.expand_more_rounded,
      ),
    );
  }
}

/// 今日到校：已签到 / 应到，环是到校的比例。
class _AttendanceRing extends StatelessWidget {
  const _AttendanceRing({
    required this.present,
    required this.expected,
    required this.size,
  });

  final num? present;
  final num? expected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final total = expected;
    final ratio = total == null || total <= 0
        ? 0.0
        : ((present ?? 0) / total).clamp(0.0, 1.0).toDouble();
    final presentText = present == null ? '—' : '${present!.round()}';
    final totalText = total == null ? '—' : '${total.round()}';
    return Semantics(
      container: true,
      label: '今日到校，已签到 $presentText 人，应到 $totalText 人',
      child: ExcludeSemantics(
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(ratio),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '到校',
                  style: AppText.caption12.copyWith(
                    color: AppColors.onBrand.withValues(alpha: 0.8),
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: presentText,
                        style: AppText.displayNumber(
                          size: 32,
                          color: AppColors.onBrand,
                        ),
                      ),
                      TextSpan(
                        text: ' / $totalText',
                        style: AppText.number(
                          size: 14,
                          color: AppColors.onBrand.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.ratio);

  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = const Color(0x38FFFFFF),
    );
    if (ratio <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * ratio,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = AppColors.onBrand,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.ratio != ratio;
}

class _FocusCard extends StatelessWidget {
  const _FocusCard({
    required this.focus,
    required this.secondaryLabel,
    required this.onSecondary,
  });

  final PrincipalFocus focus;
  final String secondaryLabel;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.s16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.br16,
        boxShadow: [
          BoxShadow(
            color: Color(0x33251A8C),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AppTag(
                label: focus.tag,
                tone: focus.urgent ? AppTone.danger : AppTone.brand,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),
          Row(
            children: [
              TodayIconChip(icon: focus.icon, tint: focus.tint, size: 44),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      focus.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.title16,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      focus.reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body13.copyWith(
                        color: focus.urgent ? AppColors.danger : null,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: focus.actionLabel,
                  size: AppButtonSize.sm,
                  expand: true,
                  onTap: focus.onAct,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              AppButton(
                label: secondaryLabel,
                size: AppButtonSize.sm,
                variant: AppButtonVariant.secondary,
                onTap: onSecondary,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 头图下面的一张数字卡。
class PrincipalTile {
  const PrincipalTile({
    required this.label,
    required this.value,
    required this.caption,
    required this.icon,
    required this.tint,
    required this.onTap,
    this.unit = '',
    this.ratio,
    this.trend = const [],
  });

  final String label;
  final String value;
  final String unit;
  final String caption;
  final IconData icon;
  final TodayTint tint;
  final VoidCallback onTap;

  /// 有比例时数字旁边画进度环。
  final double? ratio;

  /// 有近几天的数时画一排小柱子（优先于进度环）。
  final List<double> trend;
}

/// 四张数字卡一排，和「今日工作」的数字卡同样的样子。
class PrincipalTiles extends StatelessWidget {
  const PrincipalTiles({required this.items, super.key});

  final List<PrincipalTile> items;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: AppSpace.s12),
            Expanded(child: _Tile(item: items[i])),
          ],
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.item});

  final PrincipalTile item;

  @override
  Widget build(BuildContext context) {
    final ratio = item.ratio;
    final Widget? visual = item.trend.length >= 2
        ? _Spark(values: item.trend, color: item.tint.color)
        : (ratio == null ? null : _MiniRing(ratio: ratio, tint: item.tint));
    final label = [
      item.label,
      '${item.value} ${item.unit}'.trim(),
      item.caption,
    ].where((t) => t.isNotEmpty).join('，');
    return AppPressable(
      onTap: item.onTap,
      semanticLabel: label,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.br16,
            border: Border.all(color: AppColors.lineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  TodayIconChip(icon: item.icon, tint: item.tint, size: 32),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body13,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: AppColors.textPlaceholder,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s8),
              SizedBox(
                height: 40,
                child: Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: item.value,
                              style: AppText.displayNumber(size: 32),
                            ),
                            if (item.unit.isNotEmpty)
                              TextSpan(
                                text: item.unit == '%'
                                    ? item.unit
                                    : ' ${item.unit}',
                                style: AppText.body13,
                              ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (visual != null) ...[
                      const SizedBox(width: AppSpace.s8),
                      visual,
                    ],
                  ],
                ),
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
          ),
        ),
      ),
    );
  }
}

class _MiniRing extends StatelessWidget {
  const _MiniRing({required this.ratio, required this.tint});

  final double ratio;
  final TodayTint tint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 38,
      height: 38,
      child: CustomPaint(
        painter: _MiniRingPainter(ratio: ratio, color: tint.color),
        child: ratio >= 1
            ? Icon(Icons.check_rounded, size: 18, color: tint.color)
            : null,
      ),
    );
  }
}

class _MiniRingPainter extends CustomPainter {
  const _MiniRingPainter({required this.ratio, required this.color});

  final double ratio;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 5.0;
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = color.withValues(alpha: 0.16),
    );
    if (ratio <= 0) return;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * ratio.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _MiniRingPainter oldDelegate) =>
      oldDelegate.ratio != ratio || oldDelegate.color != color;
}

class _Spark extends StatelessWidget {
  const _Spark({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final shown = values.length > 7
        ? values.sublist(values.length - 7)
        : values;
    return SizedBox(
      width: shown.length * 6 + (shown.length - 1) * 3,
      height: 30,
      child: CustomPaint(
        painter: _SparkPainter(values: shown, color: color),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final high = values.fold<double>(0, math.max);
    const width = 6.0;
    const gap = 3.0;
    for (var i = 0; i < values.length; i++) {
      final height = high <= 0
          ? 2.0
          : math.max(2.0, size.height * values[i] / high);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(i * (width + gap), size.height - height, width, height),
          topLeft: const Radius.circular(2),
          topRight: const Radius.circular(2),
        ),
        Paint()
          ..color = i == values.length - 1
              ? color
              : color.withValues(alpha: 0.32),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SparkPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.values != values;
}

/// 「常用管理」：和今日页快捷入口一样的带色图标格子，一行两个。
class PrincipalShortcuts extends StatelessWidget {
  const PrincipalShortcuts({required this.entries, super.key});

  final List<(String, IconData, VoidCallback)> entries;

  static const _tints = [
    TodayTint.purple,
    TodayTint.teal,
    TodayTint.pink,
    TodayTint.blue,
  ];

  @override
  Widget build(BuildContext context) {
    return AppCard(
      title: '常用管理',
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = AppSpace.s8;
          final width = (box.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (var i = 0; i < entries.length; i++)
                SizedBox(
                  width: width,
                  child: AppPressable(
                    onTap: entries[i].$3,
                    semanticLabel: entries[i].$1,
                    child: Container(
                      padding: const EdgeInsets.all(AppSpace.s8),
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceSubtle,
                        borderRadius: AppRadius.br12,
                      ),
                      child: Row(
                        children: [
                          TodayIconChip(
                            icon: entries[i].$2,
                            tint: _tints[i % _tints.length],
                            size: 32,
                          ),
                          const SizedBox(width: AppSpace.s8),
                          Expanded(
                            child: Text(
                              entries[i].$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.body14Strong,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 校区行转成（id, 名称），第一个是全部校区。
List<(String, String)> principalCampusOptions(List<TeachingRow> campuses) => [
  ('', '全部校区'),
  for (final c in campuses) (teachingText(c['id']), teachingText(c['name'])),
];
