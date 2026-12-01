import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/app_providers.dart';
import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';
import '../creative_widgets.dart';
import 'market_browse.dart';
import 'market_parts.dart';
import 'market_stats.dart';

/// 集市入口（发现作品），与「今日工作」同一套数据页版式：渐变头图（视图与科目胶囊、
/// 环、焦点卡）、四张数字卡，作品网格放在一张白卡里。
///
/// 没有应用内交易时（iOS 上架版）头图和数字卡只放浏览类内容：作品数、收藏和各科，
/// 不出现价格、订单、发布和交易方式。
class MarketHome extends ConsumerWidget {
  const MarketHome({
    required this.views,
    required this.view,
    required this.onView,
    required this.search,
    required this.onOpen,
    required this.onOpenOrder,
    required this.onPublish,
    super.key,
  });

  /// 页面视图（发现作品 / 我的订单 / 创作者工作台 / 集市审核）；只有一个时不显示。
  final List<AppDataHeroTab<String>> views;
  final String view;
  final ValueChanged<String> onView;
  final TextEditingController search;
  final ValueChanged<MarketListing> onOpen;
  final ValueChanged<String> onOpenOrder;
  final VoidCallback onPublish;

  static const double _gap = AppSpace.s16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(commerceProvider);
    final commerce = ref.watch(inAppCommerceEnabledProvider);
    final stats = MarketStats.of(state);
    return ColoredBox(
      color: AppColors.page,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = AppPageBody.isWide(box.maxWidth);
          return CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _MarketHero(
                  stats: stats,
                  commerce: commerce,
                  views: views,
                  view: view,
                  onView: onView,
                  onOpen: onOpen,
                  onOpenOrder: onOpenOrder,
                  onPublish: onPublish,
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: _gap)),
              SliverToBoxAdapter(
                child: AppDataTiles(
                  items: commerce ? _commerceTiles(stats) : _browseTiles(stats),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: _gap)),
              DecoratedSliver(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: AppColors.lineSoft),
                ),
                sliver: SliverPadding(
                  padding: const EdgeInsets.all(AppSpace.card),
                  sliver: SliverMainAxisGroup(
                    slivers: marketBrowseSlivers(
                      wide: wide,
                      search: search,
                      onOpen: onOpen,
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: _gap)),
            ],
          );
        },
      ),
    );
  }

  /// 数字卡只给数：收藏、订单、发布各有入口（卡标题行的「收藏」、头图的视图胶囊），
  /// 这里不再重复一个入口。
  List<AppDataTile> _commerceTiles(MarketStats stats) {
    final loaded = stats.loaded;
    String count(int value) => loaded ? '$value' : '–';
    return [
      AppDataTile(
        label: '在售作品',
        value: count(stats.forSale),
        unit: '件',
        caption: loaded ? '数字授权 ${stats.digital} · 实物 ${stats.physical}' : '',
        icon: Icons.sell_outlined,
        tint: AppDataTint.purple,
      ),
      AppDataTile(
        label: '我的收藏',
        value: count(stats.favorites),
        unit: '件',
        caption: '点书签收藏的作品',
        icon: Icons.bookmark_border_rounded,
        tint: AppDataTint.pink,
      ),
      AppDataTile(
        label: '我的订单',
        value: count(stats.buyerOrders),
        unit: '单',
        caption: stats.pendingPayment.isNotEmpty
            ? '待付款 ${stats.pendingPayment.length} 单'
            : '付款、收货和售后都在这里',
        icon: Icons.receipt_long_outlined,
        tint: AppDataTint.amber,
      ),
      AppDataTile(
        label: '我的发布',
        value: count(stats.mine),
        unit: '件',
        caption: stats.minePending > 0
            ? '审核中 ${stats.minePending} 件'
            : '已上架 ${stats.minePublished} 件',
        icon: Icons.brush_outlined,
        tint: AppDataTint.teal,
      ),
    ];
  }

  List<AppDataTile> _browseTiles(MarketStats stats) {
    final loaded = stats.loaded;
    String count(int value) => loaded ? '$value' : '–';
    AppDataTile subject(String name, IconData icon, AppDataTint tint) =>
        AppDataTile(
          label: '$name作品',
          value: count(stats.bySubject[name] ?? 0),
          unit: '件',
          caption: _authorsOf(stats, name),
          icon: icon,
          tint: tint,
        );
    return [
      AppDataTile(
        label: '全部作品',
        value: count(stats.published),
        unit: '件',
        caption: loaded ? '来自 ${stats.authors} 位作者' : '',
        icon: Icons.collections_outlined,
        tint: AppDataTint.purple,
      ),
      subject('素描', Icons.edit_outlined, AppDataTint.blue),
      subject('色彩', Icons.palette_outlined, AppDataTint.amber),
      subject('速写', Icons.gesture_outlined, AppDataTint.teal),
    ];
  }

  static String _authorsOf(MarketStats stats, String subject) {
    final names = stats.authorsBySubject[subject] ?? const <String>{};
    if (names.isEmpty) return '';
    final shown = names.take(2).join('、');
    return names.length > 2 ? '$shown 等 ${names.length} 位' : shown;
  }
}

class _MarketHero extends ConsumerWidget {
  const _MarketHero({
    required this.stats,
    required this.commerce,
    required this.views,
    required this.view,
    required this.onView,
    required this.onOpen,
    required this.onOpenOrder,
    required this.onPublish,
  });

  final MarketStats stats;
  final bool commerce;
  final List<AppDataHeroTab<String>> views;
  final String view;
  final ValueChanged<String> onView;
  final ValueChanged<MarketListing> onOpen;
  final ValueChanged<String> onOpenOrder;
  final VoidCallback onPublish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = stats.state;
    final controller = ref.read(commerceProvider.notifier);
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Flexible(
                  child: commerce
                      ? const AppDataHeroPill(
                          icon: Icons.verified_user_outlined,
                          label: marketDemoNote,
                        )
                      : const AppDataHeroPill(
                          icon: Icons.palette_outlined,
                          label: '同学和老师的作品',
                        ),
                ),
                const SizedBox(width: AppSpace.s8),
                AppDataGlassIconButton(
                  icon: Icons.refresh_rounded,
                  label: '刷新集市',
                  enabled: !state.loading,
                  onTap: controller.load,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Text(
              '集市',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.title24.copyWith(color: AppColors.onBrand),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              commerce
                  ? '发现同学和老师的作品，可购买使用许可或实物，也能发布自己的作品'
                  : '浏览同学和老师发布的作品，收藏喜欢的，随时回来看',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.body14.copyWith(
                color: AppColors.onBrand.withValues(alpha: 0.86),
              ),
            ),
            const SizedBox(height: AppSpace.s12),
            Wrap(
              spacing: AppSpace.s8,
              runSpacing: AppSpace.s8,
              children: [
                if (views.length > 1)
                  AppDataHeroTabs<String>(
                    semanticLabel: '集市视图',
                    items: views,
                    value: view,
                    onChanged: onView,
                  ),
                AppDataHeroTabs<String>(
                  semanticLabel: '科目',
                  items: [
                    const AppDataHeroTab(value: '', label: '全部'),
                    for (final subject in creativeSubjects)
                      AppDataHeroTab(
                        value: subject,
                        label: marketSubjectLabel(subject),
                      ),
                  ],
                  value: state.subject,
                  onChanged: (v) => controller.filter(subject: v),
                ),
              ],
            ),
          ],
        ),
        ring: (narrow) => _ring(narrow),
        focus: (_) => _focus(),
      ),
    );
  }

  Widget _ring(bool narrow) {
    final size = narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize;
    final total = stats.published;
    if (commerce) {
      final rate = total == 0 ? 0 : (stats.forSale * 100 / total).round();
      return AppDataHeroRing(
        caption: '可购买',
        primary: '$rate',
        secondary: '%',
        ratio: rate / 100,
        size: size,
        semanticLabel: '可购买的作品占 $rate%，其余仅展示',
      );
    }
    final saved = stats.favorites;
    return AppDataHeroRing(
      caption: '已收藏',
      primary: '$saved',
      secondary: ' / $total',
      ratio: total == 0 ? 0 : saved / total,
      size: size,
      semanticLabel: '已收藏 $saved 件，共 $total 件作品',
    );
  }

  Widget _focus() {
    if (!stats.loaded) {
      return const AppDataFocusCard(
        empty: true,
        icon: Icons.storefront_outlined,
        tint: AppDataTint.purple,
        title: '正在打开集市',
        reason: '作品加载完成后显示在下面',
      );
    }
    if (commerce) {
      final pay = stats.pendingPayment.firstOrNull;
      if (pay != null) {
        return AppDataImageFocusCard(
          image: MarketThumb(src: pay.listing.cover, size: 64),
          tag: '待付款',
          urgent: true,
          title: pay.listing.title,
          meta: '${marketMoney(pay.totalCents)} · 超时未付款会自动取消',
          actionLabel: '去付款',
          onTap: () => onOpenOrder(pay.id),
        );
      }
      final ship = stats.awaitingShipment.firstOrNull;
      if (ship != null) {
        return AppDataImageFocusCard(
          image: MarketThumb(src: ship.listing.cover, size: 64),
          tag: '待发货',
          urgent: true,
          title: ship.listing.title,
          meta: ship.buyerName.isEmpty
              ? '买家已付款，请按时发货'
              : '${ship.buyerName} 已付款，请按时发货',
          actionLabel: '去发货',
          onTap: () => onOpenOrder(ship.id),
        );
      }
      return AppDataFocusCard(
        tag: '创作者',
        icon: Icons.add_photo_alternate_outlined,
        tint: AppDataTint.purple,
        title: '把你的作品放进集市',
        reason: '审核通过后公开展示',
        primaryLabel: '发布作品',
        onPrimary: onPublish,
      );
    }
    final work = stats.latest(subject: stats.state.subject);
    if (work == null) {
      return const AppDataFocusCard(
        empty: true,
        icon: Icons.image_outlined,
        tint: AppDataTint.purple,
        title: '这一科还没有作品',
        reason: '换个科目看看',
      );
    }
    return AppDataImageFocusCard(
      image: MarketThumb(src: work.cover, size: 64),
      tag: '最新',
      title: work.title,
      meta: '${marketSubjectLabel(work.subject)} · ${work.author}',
      actionLabel: '看这幅',
      onTap: () => onOpen(work),
    );
  }
}
