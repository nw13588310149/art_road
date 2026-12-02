import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';

/// 老师、组长的「作品点评」队列和组长「复核池」的渐变头图：
/// 左边一排胶囊、标题和一句摘要，中间一个环，右边一张焦点卡。
///
/// 作品档案、校长的全部作品和优秀作品墙不用头图，页头是 `AppTitleBar`。
class ArtworkDataHero extends StatelessWidget {
  const ArtworkDataHero({
    required this.title,
    required this.line,
    required this.ring,
    required this.focus,
    this.pills = const [],
    super.key,
  });

  final String title;
  final String line;

  /// 标题上方的胶囊和玻璃钮（返回、刷新、入口）。
  final List<Widget> pills;
  final Widget Function(bool narrow) ring;
  final Widget Function(bool narrow) focus;

  @override
  Widget build(BuildContext context) {
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pills.isNotEmpty) ...[
              Wrap(
                spacing: AppSpace.s8,
                runSpacing: AppSpace.s8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: pills,
              ),
              const SizedBox(height: AppSpace.s12),
            ],
            Semantics(
              header: true,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.title24.copyWith(color: AppColors.onBrand),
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
          ],
        ),
        ring: ring,
        focus: focus,
      ),
    );
  }
}

/// 头图里可点的玻璃胶囊：点评标签这类入口。
class ArtworkHeroLink extends StatelessWidget {
  const ArtworkHeroLink({
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticLabel,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      semanticLabel: semanticLabel ?? label,
      child: AppDataHeroPill(
        icon: icon,
        label: label,
        trailing: Icons.chevron_right_rounded,
      ),
    );
  }
}

/// 头图里的环：中间写百分比，没有样本时写「—」。
Widget artworkPercentRing({
  required bool narrow,
  required String caption,
  required int part,
  required int total,
  required String semanticLabel,
}) {
  final ratio = total <= 0 ? 0.0 : (part / total).clamp(0.0, 1.0).toDouble();
  return AppDataHeroRing(
    caption: caption,
    primary: total <= 0 ? '—' : '${(ratio * 100).round()}',
    secondary: total <= 0 ? '' : '%',
    ratio: ratio,
    size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
    semanticLabel: semanticLabel,
  );
}

/// 数据页的白卡片：主栏加侧栏，主栏不足 480 时上下排。
///
/// 主栏会一页页加长时（分页加载），上下排要把侧栏放在上面（[sideFirstWhenStacked]）。
class ArtworkCardColumns extends StatelessWidget {
  const ArtworkCardColumns({
    required this.main,
    required this.side,
    this.sideFirstWhenStacked = false,
    super.key,
  });

  final Widget main;
  final Widget side;
  final bool sideFirstWhenStacked;

  static const double gap = AppSpace.s16;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final sideWidth = box.maxWidth >= 900 ? 320.0 : 288.0;
        final mainCard = AppCard(child: main);
        final sideCard = AppCard(child: side);
        if (box.maxWidth - gap - sideWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: sideFirstWhenStacked
                ? [sideCard, const SizedBox(height: gap), mainCard]
                : [mainCard, const SizedBox(height: gap), sideCard],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: mainCard),
            const SizedBox(width: gap),
            SizedBox(width: sideWidth, child: sideCard),
          ],
        );
      },
    );
  }
}

/// 白卡片顶上一行：左边页签，右边搜索；放不下时搜索换到下一行。
class ArtworkListHeader extends StatelessWidget {
  const ArtworkListHeader({required this.tabs, this.search, super.key});

  final Widget tabs;
  final Widget? search;

  static const double _searchMaxWidth = 240;
  static const double _oneRowWidth = 520;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final field = search;
        if (field == null || box.maxWidth >= _oneRowWidth) {
          return Row(
            children: [
              tabs,
              if (field != null) ...[
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _searchMaxWidth,
                      ),
                      child: field,
                    ),
                  ),
                ),
              ],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: tabs),
            const SizedBox(height: AppSpace.s8),
            field,
          ],
        );
      },
    );
  }
}

/// 首次加载占位：头图加一排数字卡；没有头图的页面（[hero] 为 false）只占数字卡。
class ArtworkDataSkeleton extends StatelessWidget {
  const ArtworkDataSkeleton({this.tiles = 4, this.hero = true, super.key});

  final int tiles;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hero) ...[
          const AppSkeleton(height: 168, radius: AppRadius.card),
          const SizedBox(height: AppSpace.s16),
        ],
        Row(
          children: [
            for (var i = 0; i < tiles; i++) ...[
              if (i > 0) const SizedBox(width: AppSpace.s12),
              const Expanded(
                child: AppSkeleton(height: 104, radius: AppRadius.card),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// 数据页的滚动外层：铺外壳底色，下拉刷新，内容块之间留 16。
class ArtworkDataScroll extends StatelessWidget {
  const ArtworkDataScroll({
    required this.children,
    required this.onRefresh,
    this.controller,
    super.key,
  });

  final List<Widget> children;
  final Future<void> Function() onRefresh;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return AppDataPageScaffold(
      controller: controller,
      onRefresh: onRefresh,
      children: [...children, const SizedBox.shrink()],
    );
  }
}
