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
    final total = expected;
    final ratio = total == null || total <= 0
        ? 0.0
        : ((present ?? 0) / total).clamp(0.0, 1.0).toDouble();
    final presentText = present == null ? '—' : '${present!.round()}';
    final totalText = total == null ? '—' : '${total.round()}';

    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                AppDataHeroPill(
                  icon: Icons.calendar_today_outlined,
                  label: dateLabel,
                ),
                const SizedBox(width: AppSpace.s8),
                AppDataGlassIconButton(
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
              style: AppText.title24.copyWith(color: AppColors.onBrand),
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
                  color: AppColors.onBrand.withValues(alpha: 0.72),
                ),
              ),
            ],
          ],
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: '到校',
          primary: presentText,
          secondary: ' / $totalText',
          ratio: ratio,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel: '今日到校，已签到 $presentText 人，应到 $totalText 人',
        ),
        focus: (_) => AppDataFocusCard(
          tag: focus.tag,
          urgent: focus.urgent,
          icon: focus.icon,
          tint: focus.tint,
          title: focus.title,
          reason: focus.reason,
          primaryLabel: focus.actionLabel,
          onPrimary: focus.onAct,
          secondaryLabel: secondaryLabel,
          onSecondary: onSecondary,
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
      child: AppDataHeroPill(
        icon: Icons.apartment_rounded,
        label: name,
        trailing: Icons.expand_more_rounded,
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

  AppDataTile toAppDataTile() => AppDataTile(
    label: label,
    value: value,
    unit: unit,
    caption: caption,
    icon: icon,
    tint: tint,
    ratio: ratio,
    trend: trend,
    onTap: onTap,
  );
}

/// 四张数字卡一排，和「今日工作」的数字卡同样的样子。
class PrincipalTiles extends StatelessWidget {
  const PrincipalTiles({required this.items, super.key});

  final List<PrincipalTile> items;

  @override
  Widget build(BuildContext context) {
    return AppDataTiles(items: [for (final item in items) item.toAppDataTile()]);
  }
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
                          AppDataIconChip(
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
