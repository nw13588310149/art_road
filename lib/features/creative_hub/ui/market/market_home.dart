import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/app_providers.dart';
import '../../../../core/theme/app_font.dart';
import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';
import 'market_browse.dart';

/// 集市入口（发现作品）：页头直接放在外壳底色上；有待付款或待发货的订单时，页头下面
/// 是一条提醒；作品网格和它的筛选放在一张白卡里。整页一起滚动。
///
/// 没有应用内交易时（iOS 上架版）不出现订单提醒，白卡里也没有价格和交易方式。
class MarketHome extends ConsumerWidget {
  const MarketHome({
    required this.header,
    required this.search,
    required this.onOpen,
    required this.onOpenOrder,
    required this.onOpenOrders,
    super.key,
  });

  /// 页头（名称、视图页签、刷新和「发布作品」），和其它视图是同一个。
  final Widget header;
  final TextEditingController search;
  final ValueChanged<MarketListing> onOpen;
  final ValueChanged<String> onOpenOrder;

  /// 打开订单列表：[seller] 为 true 是工作台里卖出的订单，否则是我的订单。
  final void Function({required bool seller}) onOpenOrders;

  static const double _gap = AppSpace.s16;

  /// 作品以外占去的高度：页头 44、间距 16、白卡内距 16 × 2、筛选两行、页面底部 16。
  static const double _chrome =
      AppTitleBar.height +
      _gap * 2 +
      AppSpace.card * 2 +
      marketBrowseControlsHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final commerce = ref.watch(inAppCommerceEnabledProvider);
    return ColoredBox(
      color: AppColors.page,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = AppPageBody.isWide(box.maxWidth);
          return CustomScrollView(
            physics: const ClampingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: header),
              const SliverToBoxAdapter(child: SizedBox(height: _gap)),
              if (commerce)
                SliverToBoxAdapter(
                  child: _OrderReminders(
                    onOpenOrder: onOpenOrder,
                    onOpenOrders: onOpenOrders,
                  ),
                ),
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
                      minBodyHeight: box.maxHeight.isFinite
                          ? (box.maxHeight - _chrome).clamp(0, double.infinity)
                          : 0,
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
}

/// 要我处理的订单：买入的待付款、卖出的待发货，各一条提醒；没有就不占位置。
/// 只有一笔时「去处理」直接打开那笔订单，多笔时打开对应的订单列表。
class _OrderReminders extends ConsumerWidget {
  const _OrderReminders({
    required this.onOpenOrder,
    required this.onOpenOrders,
  });

  final ValueChanged<String> onOpenOrder;
  final void Function({required bool seller}) onOpenOrders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pay = [
      for (final o in ref.watch(marketOrdersProvider(false)))
        if (o.status == MarketOrderStatus.pendingPayment) o,
    ];
    final ship = [
      for (final o in ref.watch(marketOrdersProvider(true)))
        if (o.status == MarketOrderStatus.awaitingShipment) o,
    ];
    if (pay.isEmpty && ship.isEmpty) return const SizedBox.shrink();
    // 整条都能点；「去处理」和说明同一行高，提示条保持一行的高度。
    const tone = AppTone.warning;
    Widget notice(String message, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s8),
      child: AppPressable(
        onTap: onTap,
        semanticLabel: '$message，去处理',
        child: ExcludeSemantics(
          child: AppNotice(
            tone: tone,
            message: message,
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '去处理',
                  style: AppText.body13.copyWith(
                    color: tone.foreground,
                    fontWeight: AppFont.w600,
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: tone.foreground,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      // 最后一条下面已有 8，再补 8 凑成和白卡之间的 16。
      padding: const EdgeInsets.only(bottom: AppSpace.s8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pay.length == 1)
            notice(
              '「${pay.first.listing.title}」待付款 '
              '${marketMoney(pay.first.totalCents)}，超时未付款会自动取消',
              () => onOpenOrder(pay.first.id),
            )
          else if (pay.isNotEmpty)
            notice(
              '有 ${pay.length} 笔订单待付款，超时未付款会自动取消',
              () => onOpenOrders(seller: false),
            ),
          if (ship.length == 1)
            notice(
              ship.first.buyerName.isEmpty
                  ? '「${ship.first.listing.title}」买家已付款，请按时发货'
                  : '「${ship.first.listing.title}」${ship.first.buyerName} '
                        '已付款，请按时发货',
              () => onOpenOrder(ship.first.id),
            )
          else if (ship.isNotEmpty)
            notice(
              '有 ${ship.length} 笔卖出的订单待发货，请按时发货',
              () => onOpenOrders(seller: true),
            ),
        ],
      ),
    );
  }
}
