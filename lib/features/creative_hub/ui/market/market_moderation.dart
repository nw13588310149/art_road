import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';
import '../market_forms.dart';
import 'market_parts.dart';

/// 集市审核（校长、管理员）：待审核作品和举报、争议各一组，待处理的在前；
/// 一件一行，整行打开右侧抽屉看完整说明，在抽屉底部处理。两组都空时只说一句。
List<Widget> marketModerationSlivers() => const [_ModerationBody()];

Future<bool> _review(
  BuildContext context,
  WidgetRef ref,
  String id,
  bool approve, {
  bool caseReview = false,
}) async {
  final done = await showMarketForm(
    context,
    title: caseReview ? '处理平台申请' : '作品审核',
    explanation: caseReview
        ? (approve
              ? '支持申请：举报作品将下架，订单争议将完成模拟退款。'
              : '不支持申请：保留当前作品或订单状态，并将处理理由记录在案。')
        : (approve ? '确认作品说明、权属和交易信息完整后，作品将公开展示。' : '说明需要补充或修改的内容，作者可修改后再次提交。'),
    confirmLabel: caseReview
        ? '确认处理'
        : approve
        ? '通过审核'
        : '退回修改',
    fields: const [MarketFormField('note', '处理依据（至少 5 字）', lines: 4)],
    save: (body) => caseReview
        ? ref
              .read(commerceProvider.notifier)
              .resolveCase(id, uphold: approve, note: '${body['note']}')
        : ref
              .read(commerceProvider.notifier)
              .moderate(id, approve: approve, note: '${body['note']}'),
  );
  if (done) ref.invalidate(marketModerationProvider);
  return done;
}

class _ModerationBody extends ConsumerWidget {
  const _ModerationBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(marketModerationProvider);
    return async.when(
      loading: () => SliverList.list(
        children: [
          for (var i = 0; i < 3; i++) ...[
            const AppRule(),
            const MarketRowSkeleton(),
          ],
        ],
      ),
      error: (e, _) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 48),
          child: AppErrorState(
            title: '审核队列加载失败',
            description: '$e'.replaceFirst('Bad state: ', ''),
            onRetry: () => ref.invalidate(marketModerationProvider),
          ),
        ),
      ),
      data: (data) {
        final open = [
          for (final c in data.cases.reversed)
            if (c['status'] == 'open') c,
        ];
        final closed = [
          for (final c in data.cases.reversed)
            if (c['status'] != 'open') c,
        ];
        if (data.listings.isEmpty && data.cases.isEmpty) {
          return const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 48),
              child: AppEmptyState(
                title: '当前没有要处理的事',
                description: '有作品提交审核、有人举报作品或申请平台介入时，会出现在这里。',
              ),
            ),
          );
        }
        return SliverList.list(
          children: [
            const SizedBox(height: AppSpace.s8),
            AppSectionTitle(
              title: '待审核作品',
              note: data.listings.isEmpty
                  ? '当前没有待审核作品'
                  : '${data.listings.length} 件 · 点一件查看说明后处理',
            ),
            const SizedBox(height: AppSpace.s8),
            for (final w in data.listings) ...[
              const AppRule(),
              MarketRow(
                cover: w.cover,
                title: w.title,
                lines: [
                  [
                    w.author,
                    marketSubjectLabel(w.subject),
                    w.kind.label,
                  ].join(' · '),
                ],
                value: w.priceLabel,
                onTap: () => showAppDrawer<void>(
                  context: context,
                  builder: (_) => _ListingReviewDrawer(listing: w),
                ),
              ),
            ],
            if (data.listings.isNotEmpty) const AppRule(),
            const SizedBox(height: AppSpace.s32),
            AppSectionTitle(
              title: '举报与争议',
              note: open.isEmpty ? '当前没有待处理的举报或交易争议' : '${open.length} 件待处理',
            ),
            const SizedBox(height: AppSpace.s8),
            for (final c in [...open, ...closed]) ...[
              const AppRule(),
              _CaseRow(caseData: c),
            ],
            if (data.cases.isNotEmpty) const AppRule(),
          ],
        );
      },
    );
  }
}

String _caseKind(CreativeJson c) => c['kind'] == 'dispute' ? '交易争议' : '作品举报';

class _CaseRow extends StatelessWidget {
  const _CaseRow({required this.caseData});
  final CreativeJson caseData;

  @override
  Widget build(BuildContext context) {
    final c = caseData;
    final open = c['status'] == 'open';
    final listing = MarketListing.fromJson(creativeMap(c['listing']));
    return MarketRow(
      cover: listing.cover,
      title: '${_caseKind(c)} · ${c['title']}',
      lines: [
        '申请人 ${c['reporter']} · ${c['reason']}',
        '${c['time']} · ${c['orderId'] ?? c['listingId']}',
      ],
      note: open ? '待处理' : '已处理 · ${c['note'] ?? ''}',
      noteColor: open ? AppColors.warning : AppColors.textTertiary,
      onTap: () => showAppDrawer<void>(
        context: context,
        builder: (_) => _CaseDrawer(caseData: c),
      ),
    );
  }
}

class _ListingReviewDrawer extends ConsumerWidget {
  const _ListingReviewDrawer({required this.listing});
  final MarketListing listing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = listing;
    Future<void> decide(bool approve) async {
      if (await _review(context, ref, w.id, approve) && context.mounted) {
        Navigator.of(context).pop();
      }
    }

    return AppDrawer(
      title: w.title,
      subtitle:
          '${w.author} · ${marketSubjectLabel(w.subject)} · ${w.kind.label} · ${w.priceLabel}',
      width: AppSize.drawerWide,
      actions: [
        AppPlainButton(label: '退回修改', onTap: () => decide(false)),
        const SizedBox(width: AppSpace.s8),
        AppButton(label: '通过审核', onTap: () => decide(true)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 240,
            child: ClipRRect(
              borderRadius: AppImageTile.radius,
              child: ColoredBox(
                color: AppColors.canvas,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.s12),
                  child: AppImage(src: w.cover, fit: BoxFit.contain),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s24),
          MarketTextBlock(title: '创作说明', body: w.description),
          const MarketGap(),
          MarketTextBlock(
            title: w.kind == MarketKind.digital
                ? w.license.label
                : w.kind == MarketKind.physical
                ? '作品规格'
                : '仅展示',
            body: w.kind == MarketKind.digital
                ? w.terms
                : w.kind == MarketKind.physical
                ? w.specification
                : '用于创作交流，作者保留作品相关权利。',
            caption: w.kind == MarketKind.digital
                ? '交付文件 ${w.deliveryCount} 份'
                : w.kind == MarketKind.physical
                ? '库存 ${w.stock} 件'
                : '',
          ),
          if (w.rightsNote.isNotEmpty) ...[
            const MarketGap(),
            MarketTextBlock(title: '权属说明', body: w.rightsNote),
          ],
        ],
      ),
    );
  }
}

class _CaseDrawer extends ConsumerWidget {
  const _CaseDrawer({required this.caseData});
  final CreativeJson caseData;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = caseData;
    final open = c['status'] == 'open';
    final w = MarketListing.fromJson(creativeMap(c['listing']));
    final o = c['order'] is Map
        ? MarketOrder.fromJson(creativeMap(c['order']))
        : null;
    Future<void> decide(bool uphold) async {
      if (await _review(context, ref, '${c['id']}', uphold, caseReview: true) &&
          context.mounted) {
        Navigator.of(context).pop();
      }
    }

    return AppDrawer(
      title: '${_caseKind(c)} · ${w.title}',
      subtitle: '申请人 ${c['reporter']} · ${c['time']}',
      width: AppSize.drawerWide,
      actions: [
        if (open) ...[
          AppPlainButton(label: '不支持申请', onTap: () => decide(false)),
          const SizedBox(width: AppSpace.s8),
          AppButton(label: '支持申请', onTap: () => decide(true)),
        ],
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MarketTextBlock(
            title: open ? '申请说明' : '处理结果',
            body: open ? '${c['reason']}' : '${c['note'] ?? ''}',
            caption: open ? '' : '申请说明：${c['reason']}',
          ),
          const MarketGap(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MarketThumb(src: w.cover, size: 72),
              const SizedBox(width: AppSpace.s16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.title, style: AppText.body14Strong),
                    const SizedBox(height: 2),
                    Text(
                      '${w.author} · ${w.kind.label} · ${w.status.label}',
                      style: AppText.body13,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s12),
          Text(w.description, style: AppText.body14),
          if (w.rightsNote.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text('权属说明：${w.rightsNote}', style: AppText.body13),
          ],
          if (o != null) ...[
            const MarketGap(),
            AppSectionTitle(
              title: '订单 ${o.id}',
              note: '${o.buyerName} · ${o.status.label}',
            ),
            const SizedBox(height: AppSpace.s8),
            MarketAmountLine(label: '订单金额', value: marketMoney(o.totalCents)),
            const SizedBox(height: AppSpace.s8),
            Text(
              o.listing.kind == MarketKind.digital
                  ? o.listing.terms
                  : o.listing.specification,
              style: AppText.body13,
            ),
            if (o.afterSale.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s16),
              MarketTextBlock(
                title: '售后申请',
                body: '${o.afterSale['reason']}',
                caption: '卖家回复：${o.afterSale['decisionNote'] ?? '暂无'}',
              ),
            ],
            if (o.events.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s16),
              const AppSectionTitle(title: '订单进展'),
              const SizedBox(height: AppSpace.s8),
              MarketTimeline(events: o.events),
            ],
          ],
        ],
      ),
    );
  }
}
