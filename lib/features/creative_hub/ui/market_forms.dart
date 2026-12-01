import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ui/ui.dart';
import '../data/creative_models.dart';
import '../state/market_controller.dart';
import 'market/market_parts.dart';

class MarketFormField {
  const MarketFormField(
    this.key,
    this.label, {
    this.initial = '',
    this.lines = 1,
    this.max = 500,
  });
  final String key, label, initial;
  final int lines, max;
}

Future<bool> showMarketForm(
  BuildContext context, {
  required String title,
  required String explanation,
  required List<MarketFormField> fields,
  required Future<MarketResult<dynamic>> Function(CreativeJson) save,
  String confirmLabel = '提交',
}) async =>
    await showAppDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MarketForm(
        title: title,
        explanation: explanation,
        fields: fields,
        save: save,
        confirmLabel: confirmLabel,
      ),
    ) ??
    false;

class _MarketForm extends StatefulWidget {
  const _MarketForm({
    required this.title,
    required this.explanation,
    required this.fields,
    required this.save,
    required this.confirmLabel,
  });
  final String title, explanation, confirmLabel;
  final List<MarketFormField> fields;
  final Future<MarketResult<dynamic>> Function(CreativeJson) save;
  @override
  State<_MarketForm> createState() => _MarketFormState();
}

class _MarketFormState extends State<_MarketForm> {
  late final _inputs = {
    for (final f in widget.fields)
      f.key: TextEditingController(text: f.initial),
  };
  bool _busy = false;
  String _error = '';
  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_inputs.values.any((c) => c.text.trim().isEmpty)) {
      setState(() => _error = '请填写完整后提交');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    final result = await widget.save({
      for (final e in _inputs.entries) e.key: e.value.text.trim(),
    });
    if (!mounted) return;
    if (result.success) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _busy = false;
        _error = result.error;
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AppDialog(
      plain: true,
      title: widget.title,
      message: widget.explanation,
      width: 520,
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          onTap: _busy ? null : () => Navigator.pop(context, false),
        ),
        AppButton(
          label: widget.confirmLabel,
          loading: _busy,
          onTap: _busy ? null : _save,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          for (final f in widget.fields)
            AppInputField(
              controller: _inputs[f.key],
              label: f.label,
              hint: f.label,
              multiline: f.lines > 1,
              minLines: f.lines,
              maxLines: f.lines,
              maxLength: f.max,
            ),
          if (_error.isNotEmpty)
            AppNotice(message: _error, tone: AppTone.danger),
        ],
      ),
    ),
  );
}

Future<bool> editMarketAddress(
  BuildContext context,
  WidgetRef ref, [
  MarketAddress? address,
]) => showMarketForm(
  context,
  title: address == null ? '新增收货地址' : '编辑收货地址',
  explanation: '请填写可接收作品的联系人和完整地址。已创建订单中的地址不会随此处更改。',
  confirmLabel: '保存地址',
  fields: [
    MarketFormField('name', '收货人', initial: address?.name ?? '', max: 30),
    MarketFormField('phone', '联系电话', initial: address?.phone ?? '', max: 11),
    MarketFormField(
      'detail',
      '省市区及详细地址',
      initial: address?.detail ?? '',
      lines: 3,
      max: 200,
    ),
  ],
  save: (body) => ref.read(commerceProvider.notifier).saveAddress({
    ...body,
    if (address != null) 'id': address.id,
    'default': address?.isDefault ?? true,
  }),
);

/// 确认订单：作品和价格在最上面，实物先选收货地址，再是条款、金额和确认勾选；
/// 唯一的主按钮「创建订单」在底部右侧。
class MarketCheckout extends ConsumerStatefulWidget {
  const MarketCheckout({required this.listing, super.key});
  final MarketListing listing;
  @override
  ConsumerState<MarketCheckout> createState() => _MarketCheckoutState();
}

class _MarketCheckoutState extends ConsumerState<MarketCheckout> {
  String? _addressId;
  bool _accepted = false;
  String _error = '';
  Future<void> _submit(MarketAddress? address) async {
    if (!_accepted) {
      setState(() => _error = '请阅读并确认交易说明');
      return;
    }
    if (widget.listing.kind == MarketKind.physical && address == null) {
      setState(() => _error = '请先添加并选择收货地址');
      return;
    }
    final result = await ref
        .read(commerceProvider.notifier)
        .checkout(widget.listing, address: address);
    if (!mounted) return;
    if (result.success) {
      Navigator.pop(context, result.value);
    } else {
      setState(() => _error = result.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(commerceProvider);
    final w = widget.listing;
    final address =
        state.addresses.where((a) => a.id == _addressId).firstOrNull ??
        state.addresses.where((a) => a.isDefault).firstOrNull ??
        state.addresses.firstOrNull;
    return PopScope(
      canPop: !state.busy,
      child: AppDrawer(
        title: '确认订单',
        subtitle: marketDemoNote,
        width: AppSize.drawerWide,
        onClose: state.busy ? () {} : () => Navigator.pop(context),
        actions: [
          AppButton(
            label: '创建订单 · ${marketMoney(w.totalCents)}',
            loading: state.busy,
            onTap: state.busy ? null : () => _submit(address),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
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
                        '${w.author} · ${w.kind.label}',
                        style: AppText.body13,
                      ),
                    ],
                  ),
                ),
                Text(w.priceLabel, style: AppText.number(size: 20)),
              ],
            ),
            if (w.kind == MarketKind.physical) ...[
              const MarketGap(),
              AppSectionTitle(
                title: '收货地址',
                trailing: Transform.translate(
                  offset: const Offset(AppSpace.s12, 0),
                  child: AppPlainButton(
                    label: '新增收货地址',
                    icon: Icons.add_rounded,
                    onTap: () => editMarketAddress(context, ref),
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.s8),
              if (state.addresses.isEmpty)
                Text('还没有收货地址，先新增一个。', style: AppText.body13),
              for (final a in state.addresses) ...[
                const AppRule(),
                _AddressChoice(
                  address: a,
                  selected: a.id == address?.id,
                  onTap: () => setState(() => _addressId = a.id),
                  onEdit: () => editMarketAddress(context, ref, a),
                ),
              ],
              if (state.addresses.isNotEmpty) const AppRule(),
              const MarketGap(),
              MarketTextBlock(
                title: '作品规格',
                body: w.specification,
                caption:
                    '付款后 ${w.dispatchDays} 天内发货；运费 ${marketMoney(w.shippingCents)}。'
                    '实物购买不包含著作权或商业使用权。收到作品后请核对状态，再确认收货。',
              ),
            ] else ...[
              const MarketGap(),
              MarketTextBlock(
                title: w.license.label,
                body: w.terms,
                caption:
                    '付款后交付 ${w.deliveryCount} 份数字文件；授权非独占。发生交付或权属问题，可从订单申请售后。',
              ),
            ],
            const MarketGap(),
            MarketAmountLine(label: '作品金额', value: w.priceLabel),
            if (w.kind == MarketKind.physical)
              MarketAmountLine(
                label: '运费',
                value: marketMoney(w.shippingCents),
              ),
            const AppRule(),
            MarketAmountLine(
              label: '合计',
              value: marketMoney(w.totalCents),
              strong: true,
            ),
            const SizedBox(height: AppSpace.s8),
            Text(
              '订单创建后保留 30 分钟。支付前可取消；超时将释放实物库存。价格、授权条款和收货地址将保存在本次订单中。',
              style: AppText.caption12,
            ),
            const SizedBox(height: AppSpace.s16),
            AppCheckbox(
              label: '我已阅读并同意以上交易说明',
              value: _accepted,
              onChanged: state.busy
                  ? null
                  : (v) => setState(() {
                      _accepted = v;
                      _error = '';
                    }),
            ),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s12),
              AppNotice(message: _error, tone: AppTone.danger),
            ],
          ],
        ),
      ),
    );
  }
}

/// 结算时选一个收货地址：一行一个，左边圆点表示选中（墨色），右边编辑。
class _AddressChoice extends StatelessWidget {
  const _AddressChoice({
    required this.address,
    required this.selected,
    required this.onTap,
    required this.onEdit,
  });
  final MarketAddress address;
  final bool selected;
  final VoidCallback onTap, onEdit;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: AppPressable(
          onTap: onTap,
          selected: selected,
          semanticLabel: '${address.name} ${address.phone} ${address.detail}',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 20,
                    color: selected ? AppColors.ink : AppColors.textTertiary,
                  ),
                ),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${address.name} · ${address.phone}',
                        style: AppText.body14Strong,
                      ),
                      Text(address.detail, style: AppText.body13),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      Transform.translate(
        offset: const Offset(AppSpace.s12, 0),
        child: AppIconAction(
          icon: Icons.edit_outlined,
          semanticLabel: '编辑${address.name}的地址',
          onTap: onEdit,
        ),
      ),
    ],
  );
}

/// 收货地址簿：一行一个地址，默认地址写在说明里；设为默认、编辑、删除收进行尾的「更多」。
class MarketAddressBook extends ConsumerWidget {
  const MarketAddressBook({super.key});

  Future<void> _act(
    BuildContext context,
    WidgetRef ref,
    MarketAddress a,
    String action,
  ) async {
    if (action == 'edit') {
      await editMarketAddress(context, ref, a);
      return;
    }
    final notifier = ref.read(commerceProvider.notifier);
    if (action == 'remove') {
      if (!await showAppConfirm(
            context: context,
            title: '删除收货地址',
            message: '删除后需重新填写，已有订单中的收货信息会保留。',
            danger: true,
            confirmLabel: '删除地址',
          ) ||
          !context.mounted) {
        return;
      }
    }
    final result = action == 'remove'
        ? await notifier.removeAddress(a.id)
        : await notifier.saveAddress({
            'id': a.id,
            'name': a.name,
            'phone': a.phone,
            'detail': a.detail,
            'default': true,
          });
    if (context.mounted && !result.success) {
      AppToast.showError(context, result.error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(commerceProvider);
    return AppDrawer(
      title: '收货地址',
      subtitle: '地址修改不会影响已有订单',
      width: AppSize.drawerWide,
      actions: [
        AppButton(
          label: '新增收货地址',
          icon: Icons.add,
          onTap: state.busy ? null : () => editMarketAddress(context, ref),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.addresses.isEmpty)
            const AppEmptyState(
              title: '还没有收货地址',
              description: '购买实物作品前，可在这里保存常用地址。',
            ),
          for (final a in state.addresses) ...[
            const AppRule(),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${a.name} · ${a.phone}',
                          style: AppText.body14Strong,
                        ),
                        Text(a.detail, style: AppText.body13),
                        if (a.isDefault) Text('默认地址', style: AppText.caption12),
                      ],
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(AppSpace.s12, 0),
                    child: Builder(
                      builder: (anchor) => AppIconAction(
                        icon: Icons.more_horiz_rounded,
                        semanticLabel: '管理${a.name}的地址',
                        onTap: state.busy
                            ? null
                            : () async {
                                final picked = await showAppMenu<String>(
                                  context: anchor,
                                  items: [
                                    if (!a.isDefault)
                                      const AppMenuItem(
                                        value: 'default',
                                        label: '设为默认',
                                      ),
                                    const AppMenuItem(
                                      value: 'edit',
                                      label: '编辑地址',
                                    ),
                                    const AppMenuItem(
                                      value: 'remove',
                                      label: '删除地址',
                                      danger: true,
                                    ),
                                  ],
                                );
                                if (picked != null && context.mounted) {
                                  await _act(context, ref, a, picked);
                                }
                              },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (state.addresses.isNotEmpty) const AppRule(),
        ],
      ),
    );
  }
}
