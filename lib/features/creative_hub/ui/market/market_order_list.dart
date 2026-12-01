import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';
import 'market_parts.dart';

const _statuses = {
  '': '全部',
  'pending_payment': '待付款',
  'awaiting_shipment': '待发货',
  'shipped': '待收货',
  'after': '售后',
  'completed': '已完成',
};

bool _matches(MarketOrder o, String status, String keyword) =>
    (status.isEmpty ||
        (status == 'after' ? o.status.afterSale : o.status.key == status)) &&
    '${o.id} ${o.listing.title} ${o.buyerName}'.contains(keyword.trim());

/// 买入或卖出的订单：状态筛选和搜索一行，一单一行（缩略图、作品名、
/// 状态和对方、单号和时间，右边金额），整行打开订单。一单都没有时只留空状态。
class MarketOrderList extends ConsumerStatefulWidget {
  const MarketOrderList({
    required this.seller,
    required this.onSelect,
    required this.wide,
    this.onBrowse,
    super.key,
  });
  final bool seller, wide;
  final ValueChanged<String> onSelect;

  /// 一单都没有时空状态里的「去逛集市」。
  final VoidCallback? onBrowse;

  @override
  ConsumerState<MarketOrderList> createState() => _MarketOrderListState();
}

class _MarketOrderListState extends ConsumerState<MarketOrderList> {
  String _status = '', _keyword = '';

  @override
  Widget build(BuildContext context) {
    final loading = ref.watch(
      commerceProvider.select((s) => s.loading && !s.loaded),
    );
    final all = ref.watch(marketOrdersProvider(widget.seller));
    if (loading) {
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
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 48),
          child: widget.seller
              ? const AppEmptyState(
                  title: '还没有卖出的订单',
                  description: '有人购买你发布的作品后，订单会出现在这里，发货和售后也在这里处理。',
                )
              : AppEmptyState(
                  title: '还没有订单',
                  description: '在集市里购买的作品会记录在这里，付款、收货和售后都从订单进入。',
                  actionLabel: widget.onBrowse == null ? null : '去逛集市',
                  onAction: widget.onBrowse,
                ),
        ),
      );
    }
    final rows = [
      for (final o in all)
        if (_matches(o, _status, _keyword)) o,
    ];
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s16),
            child: Row(
              children: [
                Expanded(
                  child: AppFilterBar<String>(
                    items: [
                      for (final e in _statuses.entries)
                        AppFilterItem(value: e.key, label: e.value),
                    ],
                    value: _status,
                    onChanged: (v) => setState(() => _status = v),
                  ),
                ),
                const SizedBox(width: AppSpace.s16),
                SizedBox(
                  width: widget.wide ? 260 : 220,
                  child: AppSearchField(
                    hint: widget.seller ? '搜索作品、买家、单号' : '搜索作品、单号',
                    onChanged: (v) => setState(() => _keyword = v),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 40),
              child: _keyword.trim().isNotEmpty
                  ? AppEmptyState(
                      title: '没有找到与「${_keyword.trim()}」相关的订单',
                      description: '换个作品名或单号再搜。',
                    )
                  : AppEmptyState(
                      title: '没有${_statuses[_status]}的订单',
                      description: '换个状态看看。',
                      actionLabel: '查看全部订单',
                      onAction: () => setState(() => _status = ''),
                    ),
            ),
          )
        else ...[
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) {
              final o = rows[i];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppRule(),
                  MarketRow(
                    cover: o.listing.cover,
                    title: o.listing.title,
                    lines: [
                      [
                        o.status.label,
                        o.listing.kind.label,
                        widget.seller ? '买家 ${o.buyerName}' : o.listing.author,
                      ].join(' · '),
                      '${o.id} · ${o.time}',
                    ],
                    value: marketMoney(o.totalCents),
                    onTap: () => widget.onSelect(o.id),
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
