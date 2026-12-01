import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/app_providers.dart';
import '../../../../core/ui/ui.dart';
import '../../../../core/widgets/image_gallery_viewer.dart';
import '../../../gallery/ui/widgets/gallery_images.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';
import '../market_forms.dart';
import 'market_listing_actions.dart';
import 'market_parts.dart';

/// 集市里一件作品：画布加面板。页头是作品名、分享、收藏和这一屏唯一的主按钮
/// （购买、继续付款、查看已购订单，自己的作品是提交审核）；面板从上到下是出处、
/// 价格、交易条款、创作说明和购买者评价。
class MarketListingDetail extends ConsumerWidget {
  const MarketListingDetail({
    required this.listing,
    required this.onBack,
    required this.onCheckout,
    required this.onOpenOrder,
    required this.onEdit,
    required this.onShare,
    super.key,
  });
  final MarketListing listing;
  final VoidCallback onBack;
  final ValueChanged<MarketListing> onCheckout, onEdit, onShare;
  final ValueChanged<String> onOpenOrder;

  Future<void> _favorite(BuildContext context, WidgetRef ref) async {
    final result = await ref
        .read(commerceProvider.notifier)
        .favorite(listing.id);
    if (context.mounted && !result.success) {
      AppToast.showError(context, result.error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = listing;
    final state = ref.watch(commerceProvider);
    MarketOrder? mineOrder(MarketOrderStatus status) => state.orders
        .where((o) => o.buyer && o.listing.id == w.id && o.status == status)
        .firstOrNull;
    final pending = mineOrder(MarketOrderStatus.pendingPayment);
    final purchased = mineOrder(MarketOrderStatus.completed);
    final published = w.status == MarketPublication.published;
    final commerce = ref.watch(inAppCommerceEnabledProvider);
    final manage = w.mine && commerce ? MarketListingAction.of(w) : const [];

    Widget? primary;
    if (!commerce) {
      primary = null;
    } else if (w.mine) {
      if (manage.contains(MarketListingAction.submit)) {
        primary = AppButton(
          label: '提交审核',
          onTap: state.busy
              ? null
              : () => runMarketListingAction(
                  context,
                  ref,
                  w,
                  MarketListingAction.submit,
                  onEdit: onEdit,
                ),
        );
      }
    } else if (pending != null) {
      primary = AppButton(label: '继续付款', onTap: () => onOpenOrder(pending.id));
    } else if (w.kind == MarketKind.digital && purchased != null) {
      primary = AppButton(
        label: '查看已购订单',
        onTap: () => onOpenOrder(purchased.id),
      );
    } else if (w.forSale) {
      primary = AppButton(
        label: w.kind == MarketKind.physical
            ? w.stock > 0
                  ? '购买实物作品'
                  : '暂时售罄'
            : '购买使用许可',
        onTap: w.purchasable && !state.busy ? () => onCheckout(w) : null,
      );
    }

    return AppPageBody(
      scrollable: false,
      builder: (context, wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTitleBar(
            title: w.title,
            onBack: onBack,
            actions: [
              if (published)
                AppPlainButton(
                  label: '分享',
                  icon: Icons.ios_share_rounded,
                  semanticLabel: '分享作品链接',
                  onTap: () => onShare(w),
                ),
              if (published)
                AppPlainButton(
                  label: w.favorite ? '已收藏' : '收藏',
                  icon: w.favorite
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: w.favorite ? AppColors.brand : AppColors.ink,
                  onTap: state.busy ? null : () => _favorite(context, ref),
                ),
              for (final a in manage)
                if (a != MarketListingAction.submit)
                  AppPlainButton(
                    label: a.label,
                    color: a == MarketListingAction.edit
                        ? AppColors.ink
                        : AppColors.textSecondary,
                    onTap: state.busy
                        ? null
                        : () => runMarketListingAction(
                            context,
                            ref,
                            w,
                            a,
                            onEdit: onEdit,
                          ),
                  ),
              if (primary != null) ...[
                const SizedBox(width: AppSpace.s8),
                primary,
              ],
            ],
          ),
          const SizedBox(height: AppSpace.s16),
          Expanded(
            child: AppCanvasLayout(
              wide: wide,
              hint: '双指缩放 · 双击放大',
              canvasActions: [
                AppIconAction(
                  icon: Icons.fullscreen_rounded,
                  semanticLabel: '全屏查看',
                  onTap: w.cover.isEmpty
                      ? null
                      : () => showImageGallery(
                          context,
                          images: [w.cover],
                          titles: [w.title],
                        ),
                ),
              ],
              canvas: Padding(
                padding: const EdgeInsets.all(AppSpace.s16),
                child: GalleryZoomImage(src: w.cover),
              ),
              panel: _MarketDetailPanel(listing: w),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketDetailPanel extends ConsumerWidget {
  const _MarketDetailPanel({required this.listing});
  final MarketListing listing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = listing;
    final published = w.status == MarketPublication.published;
    final commerce = ref.watch(inAppCommerceEnabledProvider);
    final source = [
      marketSubjectLabel(w.subject),
      if (commerce) w.kind.label,
      w.author,
      if (!published) w.status.label,
    ].join(' · ');
    final terms = switch (w.kind) {
      MarketKind.digital => (
        w.license.label,
        w.terms,
        '付款后交付 ${w.deliveryCount} 份文件 · 非独占授权',
      ),
      MarketKind.physical => ('作品规格', w.specification, '购买实物不包含著作权转让或商业使用授权。'),
      MarketKind.showcase => ('仅展示', '用于创作交流，作者保留作品相关权利。', ''),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(source, style: AppText.body13),
        const SizedBox(height: AppSpace.s12),
        if (!commerce) ...[
          MarketTextBlock(title: '创作说明', body: w.description),
          if (w.rightsNote.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text('作者权属说明：${w.rightsNote}', style: AppText.body13),
          ],
        ] else ...[
          if (w.forSale) ...[
            Text(
              marketPriceText(w),
              style: w.kind == MarketKind.physical && w.stock <= 0
                  ? AppText.title24
                  : AppText.displayNumber(size: 24),
            ),
            const SizedBox(height: AppSpace.s4),
            if (w.kind == MarketKind.physical)
              Text(
                '库存 ${w.stock} 件 · 运费 ${marketMoney(w.shippingCents)}\n'
                '付款后 ${w.dispatchDays} 天内发货',
                style: AppText.body13,
              ),
            Text(marketDemoNote, style: AppText.body13),
          ] else
            Text('不出售，只用于创作交流', style: AppText.body14),
          const MarketGap(),
          MarketTextBlock(title: terms.$1, body: terms.$2, caption: terms.$3),
          const MarketGap(),
          MarketTextBlock(title: '创作说明', body: w.description),
          if (w.rightsNote.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text('作者权属说明：${w.rightsNote}', style: AppText.body13),
          ],
          if (w.mine && w.reviewNote.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              '审核反馈：${w.reviewNote}',
              style: AppText.body13.copyWith(color: AppColors.warning),
            ),
          ],
          const MarketGap(),
          AppSectionTitle(
            title: '购买者评价',
            note: w.reviews.isEmpty ? '' : '${w.reviews.length} 条',
          ),
          const SizedBox(height: AppSpace.s8),
          if (w.reviews.isEmpty)
            Text('还没有购买者评价', style: AppText.body13)
          else
            for (final (i, r) in w.reviews.indexed) ...[
              if (i > 0) const AppRule(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r['name']} · ${r['rating']} / 5',
                      style: AppText.body14Strong,
                    ),
                    const SizedBox(height: AppSpace.s4),
                    Text('${r['content']}', style: AppText.body14),
                    const SizedBox(height: AppSpace.s4),
                    Text('${r['time']}', style: AppText.caption12),
                  ],
                ),
              ),
            ],
        ],
        if (!w.mine && published) ...[
          const SizedBox(height: AppSpace.s16),
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.translate(
              offset: const Offset(-AppSpace.s12, 0),
              child: AppPlainButton(
                label: '举报作品或权属问题',
                color: AppColors.textSecondary,
                onTap: () => showMarketForm(
                  context,
                  title: '举报作品',
                  explanation: '请说明涉及的内容、权属或交易问题，平台审核后处理。',
                  fields: const [
                    MarketFormField('reason', '举报说明（至少 5 字）', lines: 4),
                  ],
                  save: (body) => ref
                      .read(commerceProvider.notifier)
                      .report(w.id, '${body['reason']}'),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpace.s24),
      ],
    );
  }
}
