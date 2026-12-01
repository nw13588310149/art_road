import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/image_gallery_viewer.dart';
import '../data/creative_models.dart';
import '../data/market_delivery_service.dart';
import '../data/market_repository.dart';
import '../state/market_controller.dart';
import 'creative_pdf_reader.dart';
import 'market/market_parts.dart';
import 'market_forms.dart';

/// 订单页头上的一个操作。[primary] 的那个是这一屏唯一的主按钮，放在最右。
typedef _OrderAction = ({String label, bool primary, VoidCallback onTap});

/// 一笔订单：页头是作品名、单号和这一步能做的事（唯一的主按钮放最右）；
/// 主栏先写现在到哪一步、要做什么，再是本次交易的作品、金额和收货信息；
/// 侧栏是平台处理、售后记录和订单进展。
class MarketOrderPage extends ConsumerWidget {
  const MarketOrderPage({
    required this.orderId,
    required this.onBack,
    super.key,
  });
  final String orderId;
  final VoidCallback onBack;
  Future<void> _confirm(
    BuildContext context,
    WidgetRef ref,
    MarketOrder order,
    String action,
    String title,
    String message, {
    bool danger = false,
  }) async {
    if (!await showAppConfirm(
          context: context,
          title: title,
          message: message,
          confirmLabel: title,
          danger: danger,
        ) ||
        !context.mounted) {
      return;
    }
    final result = await ref
        .read(commerceProvider.notifier)
        .orderAction(order.id, action);
    if (context.mounted) {
      if (result.success) {
        AppToast.showSuccess(context, '订单已更新');
      } else {
        AppToast.showError(context, result.error);
      }
    }
  }

  Future<void> _form(
    BuildContext context,
    WidgetRef ref,
    MarketOrder o,
    String action,
    String title,
    String explanation,
    List<MarketFormField> fields, {
    CreativeJson extra = const {},
  }) async {
    await showMarketForm(
      context,
      title: title,
      explanation: explanation,
      fields: fields,
      save: (body) =>
          ref.read(commerceProvider.notifier).orderAction(o.id, action, {
            ...body,
            ...extra,
            if (action == 'review')
              'rating': int.tryParse('${body['rating']}') ?? 0,
          }),
    );
  }

  List<_OrderAction> _actions(
    BuildContext context,
    WidgetRef ref,
    MarketOrder o,
    bool seller,
  ) {
    final w = o.listing;
    final returnAddress =
        w.kind == MarketKind.physical &&
        o.afterSale['previousStatus'] != 'awaiting_shipment';
    return [
      if (o.buyer && o.status == MarketOrderStatus.pendingPayment) ...[
        (
          label: '取消订单',
          primary: false,
          onTap: () => _confirm(
            context,
            ref,
            o,
            'cancel',
            '取消订单',
            '取消后将释放预留库存，之后可重新下单。',
            danger: true,
          ),
        ),
        (
          label: '模拟支付 ${marketMoney(o.totalCents)}',
          primary: true,
          onTap: () => _confirm(
            context,
            ref,
            o,
            'pay',
            '确认模拟支付',
            '本次不会扣除真实款项。${w.kind == MarketKind.digital ? '完成后可查看数字交付文件和许可凭证。' : '完成后等待卖家发货。'}',
          ),
        ),
      ],
      if (o.canRefund)
        (
          label: '申请售后',
          primary: false,
          onTap: () => _form(
            context,
            ref,
            o,
            'refund',
            '申请售后',
            '说明交付、作品状态或权属问题。卖家会处理申请，已发货实物可能需要寄回。',
            const [MarketFormField('reason', '问题说明（至少 5 字）', lines: 4)],
          ),
        ),
      if (o.canReview)
        (
          label: '评价作品',
          primary: false,
          onTap: () => _form(
            context,
            ref,
            o,
            'review',
            '评价作品',
            '评价将展示在作品详情中，请根据本次体验填写。',
            const [
              MarketFormField('rating', '评分（1—5 整数）', initial: '5', max: 1),
              MarketFormField('content', '评价内容（至少 5 字）', lines: 3),
            ],
          ),
        ),
      if (o.canDispute)
        (
          label: '申请平台介入',
          primary: false,
          onTap: () => _form(
            context,
            ref,
            o,
            'dispute',
            '申请平台介入',
            '平台将结合订单和双方说明处理。已提交的申请无需重复提交。',
            const [MarketFormField('reason', '补充说明（至少 5 字）', lines: 4)],
          ),
        ),
      if (o.canDeliver)
        (
          label: '查看交付文件',
          primary: true,
          onTap: () => showAppDrawer(
            context: context,
            builder: (_) => MarketDeliveryDrawer(orderId: o.id),
          ),
        ),
      if (o.buyer && o.status == MarketOrderStatus.shipped)
        (
          label: '确认收货',
          primary: true,
          onTap: () => _confirm(
            context,
            ref,
            o,
            'receive',
            '确认收货',
            '请确认已收到作品，并核对数量和外观。确认后订单完成，仍可申请售后。',
          ),
        ),
      if (seller && o.status == MarketOrderStatus.awaitingShipment)
        (
          label: '填写发货信息',
          primary: true,
          onTap: () => _form(
            context,
            ref,
            o,
            'ship',
            '作品发货',
            '请核对订单里的收货地址，填写真实寄件信息。演示订单不会生成物流任务。',
            const [
              MarketFormField('carrier', '快递公司', max: 30),
              MarketFormField('tracking', '物流单号', max: 40),
            ],
          ),
        ),
      if (seller && o.status == MarketOrderStatus.refundRequested) ...[
        (
          label: '拒绝申请',
          primary: false,
          onTap: () => _form(
            context,
            ref,
            o,
            'refund-decision',
            '拒绝售后申请',
            '请说明依据，买家可继续申请平台介入。',
            const [MarketFormField('note', '拒绝原因（至少 5 字）', lines: 4)],
            extra: {'approve': false},
          ),
        ),
        (
          label: '同意售后',
          primary: true,
          onTap: () => _form(
            context,
            ref,
            o,
            'refund-decision',
            '同意售后',
            returnAddress
                ? '填写可接收退货的完整地址，签收退货后完成模拟退款。'
                : '同意后将完成模拟退款，数字文件访问权限随之结束。',
            [
              const MarketFormField('note', '处理说明（至少 5 字）', lines: 3),
              if (returnAddress)
                const MarketFormField(
                  'returnAddress',
                  '退货地址、联系人和电话',
                  lines: 3,
                  max: 300,
                ),
            ],
            extra: {'approve': true},
          ),
        ),
      ],
      if (o.buyer && o.status == MarketOrderStatus.returnRequired)
        (
          label: '填写退货物流',
          primary: true,
          onTap: () => _form(
            context,
            ref,
            o,
            'return',
            '寄回作品',
            '请按售后记录中的地址寄回并保留凭证。',
            const [
              MarketFormField('carrier', '快递公司', max: 30),
              MarketFormField('tracking', '退货单号', max: 40),
            ],
          ),
        ),
      if (seller && o.status == MarketOrderStatus.returnShipped)
        (
          label: '确认退货并退款',
          primary: true,
          onTap: () => _confirm(
            context,
            ref,
            o,
            'return-received',
            '确认退货并退款',
            '请确认已收到退回作品。完成后将模拟退款，作品下架待您检查后重新发布。',
            danger: true,
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(commerceProvider);
    final o = state.orders.where((o) => o.id == orderId).firstOrNull;
    if (o == null) {
      return AppPageBody(
        builder: (context, wide) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTitleBar(title: '订单', onBack: onBack),
            const SizedBox(height: 48),
            AppErrorState(
              title: '未找到订单',
              description: '请刷新订单列表后重试。',
              onRetry: onBack,
            ),
          ],
        ),
      );
    }
    final seller = o.seller && !o.buyer;
    final actions = _actions(context, ref, o, seller);
    final plain = [
      for (final a in actions)
        if (!a.primary) a,
    ];
    final primary = actions.where((a) => a.primary).firstOrNull;
    return AppPageBody(
      builder: (context, wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTitleBar(
            title: o.listing.title,
            caption: '${seller ? '卖出' : '买入'} · ${o.id}',
            onBack: onBack,
            actions: [
              AppIconAction(
                icon: Icons.refresh_rounded,
                semanticLabel: '刷新订单',
                onTap: state.busy
                    ? null
                    : ref.read(commerceProvider.notifier).load,
              ),
              for (final a in plain)
                AppPlainButton(
                  label: a.label,
                  onTap: state.busy ? null : a.onTap,
                ),
              if (primary != null) ...[
                const SizedBox(width: AppSpace.s8),
                AppButton(
                  label: primary.label,
                  onTap: state.busy ? null : primary.onTap,
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.s20),
          if (state.error.isNotEmpty) ...[
            AppNotice(message: state.error, tone: AppTone.warning),
            const SizedBox(height: AppSpace.s16),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _OrderMain(order: o, seller: seller),
              ),
              SizedBox(width: AppPageBody.columnGap(wide)),
              SizedBox(
                width: AppPageBody.sideWidth(wide),
                child: _OrderSide(order: o),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _guidance(MarketOrder o, bool seller) => switch (o.status) {
  MarketOrderStatus.pendingPayment => '等待买家付款，保留至 ${o.expiresAt}。逾期自动关闭并释放库存。',
  MarketOrderStatus.awaitingShipment =>
    seller ? '买家已完成模拟支付，请核对收货地址并在约定时间内发货。' : '已完成模拟支付，等待卖家发货。',
  MarketOrderStatus.shipped => '作品已寄出，请按物流单号查询运输进展。收到并核对后由买家确认收货。',
  MarketOrderStatus.completed =>
    o.listing.kind == MarketKind.digital
        ? '数字文件与许可凭证已交付。请按订单中的授权范围使用。'
        : '买家已确认收货，本次交易完成。',
  MarketOrderStatus.refundRequested => '售后申请已提交，等待卖家处理。',
  MarketOrderStatus.returnRequired => '卖家已同意退货，请按售后地址寄回作品。',
  MarketOrderStatus.returnShipped => '作品已寄回，等待卖家签收并完成模拟退款。',
  MarketOrderStatus.refunded =>
    o.listing.kind == MarketKind.digital
        ? '模拟退款已完成，未发生真实资金转移。数字授权访问已结束。'
        : '模拟退款已完成，未发生真实资金转移。本次实物交易已结束。',
  MarketOrderStatus.cancelled || MarketOrderStatus.expired => '订单已关闭，预留库存已释放。',
  _ => '请刷新查看订单进展。',
};

class _OrderMain extends StatelessWidget {
  const _OrderMain({required this.order, required this.seller});
  final MarketOrder order;
  final bool seller;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final w = o.listing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(o.status.label, style: AppText.title24),
        const SizedBox(height: AppSpace.s8),
        Text(_guidance(o, seller), style: AppText.body14),
        const SizedBox(height: AppSpace.s4),
        Text(marketDemoNote, style: AppText.body13),
        const MarketGap(),
        const AppSectionTitle(title: '本次交易的作品'),
        const SizedBox(height: AppSpace.s12),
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
                    [
                      w.author,
                      marketSubjectLabel(w.subject),
                      w.kind.label,
                    ].join(' · '),
                    style: AppText.body13,
                  ),
                  if (seller) ...[
                    const SizedBox(height: 2),
                    Text('买家 ${o.buyerName}', style: AppText.body13),
                  ],
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        if (w.kind == MarketKind.digital) ...[
          Text(w.license.label, style: AppText.body14Strong),
          Text(w.terms, style: AppText.body14),
        ] else ...[
          Text(w.specification, style: AppText.body14),
          Text('实物购买不包含著作权转让。', style: AppText.body13),
        ],
        const SizedBox(height: AppSpace.s16),
        MarketAmountLine(label: '作品金额', value: w.priceLabel),
        if (w.kind == MarketKind.physical)
          MarketAmountLine(label: '运费', value: marketMoney(o.shippingCents)),
        const AppRule(),
        MarketAmountLine(
          label: '订单合计',
          value: marketMoney(o.totalCents),
          strong: true,
        ),
        const SizedBox(height: AppSpace.s4),
        Text('下单时的作品、价格和条款已保留，后续发布内容的修改不影响此订单。', style: AppText.caption12),
        if (o.address != null) ...[
          const MarketGap(),
          MarketTextBlock(
            title: '收货信息',
            body:
                '${o.address!.name} · ${o.address!.phone}\n${o.address!.detail}',
            caption: o.shipment.isEmpty
                ? ''
                : '发货物流：${o.shipment['carrier']} · ${o.shipment['tracking']}',
          ),
        ],
        if (o.review.isNotEmpty) ...[
          const MarketGap(),
          MarketTextBlock(
            title: '我的评价 · ${o.review['rating']} / 5',
            body: '${o.review['content']}',
          ),
        ],
      ],
    );
  }
}

class _OrderSide extends StatelessWidget {
  const _OrderSide({required this.order});
  final MarketOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final sections = <Widget>[
      if (o.dispute.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSectionTitle(
              title: o.dispute['status'] == 'open' ? '平台处理中' : '平台处理结果',
            ),
            const SizedBox(height: AppSpace.s8),
            Text(
              o.dispute['status'] == 'open'
                  ? '已收到介入申请，处理结果将在本订单中展示。'
                  : '${o.dispute['upheld'] == true ? '支持申请' : '不支持申请'} · ${o.dispute['operator']}',
              style: AppText.body14Strong,
            ),
            if (o.dispute['note'] != null)
              Text('${o.dispute['note']}', style: AppText.body14),
            Text('${o.dispute['time']}', style: AppText.caption12),
          ],
        ),
      if (o.afterSale.isNotEmpty)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppSectionTitle(title: '售后记录'),
            const SizedBox(height: AppSpace.s8),
            Text('${o.afterSale['reason'] ?? ''}', style: AppText.body14),
            if (creativeText(o.afterSale['decisionNote']).isNotEmpty)
              Text(
                '卖家说明：${o.afterSale['decisionNote']}',
                style: AppText.body13,
              ),
            if (creativeText(o.afterSale['returnAddress']).isNotEmpty)
              Text(
                '寄回地址：${o.afterSale['returnAddress']}',
                style: AppText.body14Strong,
              ),
            if (creativeText(o.afterSale['tracking']).isNotEmpty)
              Text(
                '退货物流：${o.afterSale['carrier']} · ${o.afterSale['tracking']}',
                style: AppText.body13,
              ),
          ],
        ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppSectionTitle(title: '订单进展'),
          const SizedBox(height: AppSpace.s4),
          MarketTimeline(events: o.events),
        ],
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in sections.indexed) ...[
          if (i > 0) const MarketGap(),
          s,
        ],
      ],
    );
  }
}

class MarketDeliveryDrawer extends ConsumerStatefulWidget {
  const MarketDeliveryDrawer({required this.orderId, super.key});
  final String orderId;
  @override
  ConsumerState<MarketDeliveryDrawer> createState() =>
      _MarketDeliveryDrawerState();
}

class _MarketDeliveryDrawerState extends ConsumerState<MarketDeliveryDrawer> {
  bool _busy = false;
  String _error = '';
  Future<void> _save([int? index]) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final result = await MarketDeliveryService(
        ref.read(marketRepositoryProvider),
      ).save(widget.orderId, fileIndex: index);
      if (mounted) AppToast.showSuccess(context, result);
    } catch (e) {
      if (mounted) {
        setState(() => _error = '$e'.replaceFirst('Bad state: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _preview(CreativeJson file, String title) {
    final url = creativeText(file['url']);
    if (file['kind'] != 'pdf') {
      showImageGallery(context, images: [url], titles: [title]);
      return;
    }
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (context, _, _) => ColoredBox(
          color: AppColors.surface,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 64,
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.s24),
                  alignment: Alignment.center,
                  child: AppTitleBar(
                    title: title,
                    onBack: () => Navigator.of(context).pop(),
                  ),
                ),
                const AppRule(),
                Expanded(
                  child: CreativePdfReader(
                    url: url,
                    backgroundColor: AppColors.canvasDark,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(marketDeliveryProvider(widget.orderId));
    return AppDrawer(
      title: '数字文件与许可凭证',
      width: AppSize.drawerWide,
      actions: [
        AppPlainButton(
          label: '保存许可凭证',
          onTap: _busy || data.valueOrNull == null ? null : _save,
        ),
      ],
      child: data.when(
        loading: () => const Center(child: AppLoadingIndicator()),
        error: (e, _) => AppErrorState(
          title: '暂时无法获取交付',
          description: '$e'.replaceFirst('Bad state: ', ''),
          onRetry: () => ref.invalidate(marketDeliveryProvider(widget.orderId)),
        ),
        data: (d) {
          final files = creativeRows(d['files']);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${d['title']}', style: AppText.title16),
              const SizedBox(height: 2),
              Text('许可编号 ${d['licenseNumber']}', style: AppText.caption12),
              const SizedBox(height: AppSpace.s12),
              Text('${d['terms']}', style: AppText.body14),
              const MarketGap(),
              AppSectionTitle(title: '交付文件', note: '${files.length} 份'),
              const SizedBox(height: AppSpace.s8),
              for (var i = 0; i < files.length; i++) ...[
                const AppRule(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                  child: Row(
                    children: [
                      if (files[i]['kind'] != 'pdf')
                        MarketThumb(
                          src: creativeText(files[i]['url']),
                          size: 72,
                        )
                      else
                        const SizedBox.square(
                          dimension: 72,
                          child: ColoredBox(
                            color: AppColors.canvas,
                            child: Center(child: Text('PDF')),
                          ),
                        ),
                      const SizedBox(width: AppSpace.s16),
                      Expanded(
                        child: Text(
                          '文件 ${i + 1} · ${files[i]['kind'] == 'pdf' ? 'PDF' : '图片'}',
                          style: AppText.body14Strong,
                        ),
                      ),
                      AppPlainButton(
                        label: '预览文件 ${i + 1}',
                        semanticLabel: '预览文件 ${i + 1}',
                        onTap: () =>
                            _preview(files[i], '${d['title']} · ${i + 1}'),
                      ),
                      Transform.translate(
                        offset: const Offset(AppSpace.s12, 0),
                        child: AppPlainButton(
                          label: '保存文件 ${i + 1}',
                          onTap: _busy ? null : () => _save(i),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const AppRule(),
              if (_error.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s16),
                AppNotice(message: _error, tone: AppTone.danger),
              ],
            ],
          );
        },
      ),
    );
  }
}
