import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';

/// 发布者对自己一件作品能做的事，按状态给出：草稿、需修改、已下架可以编辑、
/// 提交审核和归档；审核中可以撤回；已上架可以下架。
enum MarketListingAction {
  edit('编辑'),
  submit('提交审核'),
  withdraw('下架'),
  recall('撤回审核'),
  archive('归档');

  const MarketListingAction(this.label);
  final String label;

  static List<MarketListingAction> of(MarketListing w) => [
    if (w.editable) ...[edit, submit],
    if (w.status == MarketPublication.pending) recall,
    if (w.status == MarketPublication.published) withdraw,
    if (w.editable) archive,
  ];
}

/// 执行一项：编辑交给 [onEdit]，其余先确认再调接口。
Future<void> runMarketListingAction(
  BuildContext context,
  WidgetRef ref,
  MarketListing w,
  MarketListingAction action, {
  required ValueChanged<MarketListing> onEdit,
}) async {
  if (action == MarketListingAction.edit) {
    onEdit(w);
    return;
  }
  final submit = action == MarketListingAction.submit;
  final title = switch (action) {
    MarketListingAction.submit => '提交审核',
    MarketListingAction.recall => '撤回审核',
    MarketListingAction.archive => '归档作品',
    _ => '下架作品',
  };
  if (!await showAppConfirm(
        context: context,
        title: title,
        message: submit ? '提交后等待平台审核，通过后公开展示。' : '作品将不再公开展示，已有订单和交付记录仍然保留。',
        danger: !submit,
        confirmLabel: title,
      ) ||
      !context.mounted) {
    return;
  }
  final result = await ref.read(commerceProvider.notifier).listingAction(
    w.id,
    switch (action) {
      MarketListingAction.submit => 'submit',
      MarketListingAction.archive => 'remove',
      _ => 'withdraw',
    },
  );
  if (context.mounted && !result.success) {
    AppToast.showError(context, result.error);
  }
}

/// 行尾的「更多」：把这件作品能做的事收进一个菜单。
class MarketListingMenu extends ConsumerWidget {
  const MarketListingMenu({
    required this.listing,
    required this.onEdit,
    super.key,
  });
  final MarketListing listing;
  final ValueChanged<MarketListing> onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = MarketListingAction.of(listing);
    final busy = ref.watch(commerceProvider.select((s) => s.busy));
    return Builder(
      builder: (anchor) => AppIconAction(
        icon: Icons.more_horiz_rounded,
        semanticLabel: '管理${listing.title}',
        onTap: actions.isEmpty || busy
            ? null
            : () async {
                final picked = await showAppMenu<MarketListingAction>(
                  context: anchor,
                  items: [
                    for (final a in actions)
                      AppMenuItem(
                        value: a,
                        label: a.label,
                        danger:
                            a == MarketListingAction.withdraw ||
                            a == MarketListingAction.archive,
                      ),
                  ],
                );
                if (picked != null && context.mounted) {
                  await runMarketListingAction(
                    context,
                    ref,
                    listing,
                    picked,
                    onEdit: onEdit,
                  );
                }
              },
      ),
    );
  }
}
