import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';
import 'market_listing_actions.dart';
import 'market_order_list.dart';
import 'market_parts.dart';

/// 创作者工作台：「我的发布 / 卖出的订单」小切换在最上面；我的发布按状态筛选，
/// 一件一行（缩略图、名称、状态和交易方式、审核反馈，右边价格），整行打开作品，
/// 编辑、提交审核、下架这些收进行尾的「更多」，作品页头上也有。
List<Widget> marketSellerSlivers({
  required String tab,
  required ValueChanged<String> onTab,
  required bool wide,
  required ValueChanged<MarketListing> onDetail,
  required ValueChanged<MarketListing> onEdit,
  required ValueChanged<String> onOrder,
}) => [
  SliverToBoxAdapter(
    child: _SellerTabs(tab: tab, onTab: onTab),
  ),
  if (tab == 'orders')
    MarketOrderList(seller: true, wide: wide, onSelect: onOrder)
  else
    _SellerListings(onDetail: onDetail, onEdit: onEdit),
];

class _SellerTabs extends ConsumerWidget {
  const _SellerTabs({required this.tab, required this.onTab});
  final String tab;
  final ValueChanged<String> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final listings = ref.watch(
      commerceProvider.select(
        (s) => s.listings
            .where((l) => l.mine && l.status != MarketPublication.archived)
            .length,
      ),
    );
    final sold = ref.watch(marketOrdersProvider(true)).length;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4, bottom: AppSpace.s8),
      child: AppViewTabs<String>(
        dense: true,
        items: [
          AppViewTab(value: 'listings', label: '我的发布', count: listings),
          AppViewTab(value: 'orders', label: '卖出的订单', count: sold),
        ],
        value: tab,
        onChanged: onTab,
      ),
    );
  }
}

class _SellerListings extends ConsumerStatefulWidget {
  const _SellerListings({required this.onDetail, required this.onEdit});
  final ValueChanged<MarketListing> onDetail, onEdit;

  @override
  ConsumerState<_SellerListings> createState() => _SellerListingsState();
}

class _SellerListingsState extends ConsumerState<_SellerListings> {
  String _status = '';

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(commerceProvider);
    final all = state.listings.where((l) => l.mine).toList();
    if (state.loading && !state.loaded) {
      return SliverList.list(
        children: [
          for (var i = 0; i < 3; i++) ...[
            const AppRule(),
            const MarketRowSkeleton(),
          ],
        ],
      );
    }
    if (all.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.only(top: 48),
          child: AppEmptyState(
            title: '还没有发布过作品',
            description: '点右上角「发布作品」，草稿、审核状态和上架的作品都会在这里管理。',
          ),
        ),
      );
    }
    final rows = [
      for (final l in all)
        if (_status.isEmpty
            ? l.status != MarketPublication.archived
            : l.status.key == _status)
          l,
    ];
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s16),
            child: AppFilterBar<String>(
              items: [
                const AppFilterItem(value: '', label: '全部在管'),
                for (final s in MarketPublication.values)
                  AppFilterItem(value: s.key, label: s.label),
              ],
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
          ),
        ),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 40),
              child: AppEmptyState(
                title: '没有${MarketPublication.parse(_status).label}的作品',
                description: '换个状态看看。',
                actionLabel: '查看全部在管作品',
                onAction: () => setState(() => _status = ''),
              ),
            ),
          )
        else ...[
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final w = rows[i];
              final rejected = w.status == MarketPublication.rejected;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppRule(),
                  MarketRow(
                    cover: w.cover,
                    title: w.title,
                    lines: [
                      [
                        w.status.label,
                        w.kind.label,
                        marketSubjectLabel(w.subject),
                        if (w.kind == MarketKind.physical) '库存 ${w.stock}',
                      ].join(' · '),
                    ],
                    note: w.reviewNote.isEmpty ? null : '审核反馈：${w.reviewNote}',
                    noteColor: rejected
                        ? AppColors.warning
                        : AppColors.textSecondary,
                    value: w.priceLabel,
                    onTap: () => widget.onDetail(w),
                    action: MarketListingAction.of(w).isEmpty
                        ? null
                        : MarketListingMenu(listing: w, onEdit: widget.onEdit),
                  ),
                ],
              );
            },
          ),
          const SliverToBoxAdapter(child: AppRule()),
        ],
      ],
    );
  }
}
