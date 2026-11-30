import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/wallet_models.dart';
import '../state/wallet_controller.dart';

/// 打开右侧「我的算力」钱包抽屉。
Future<void> showWalletDrawer(BuildContext context) {
  return showAppDrawer<void>(
    context: context,
    builder: (_) => const WalletDrawer(),
  );
}

class WalletDrawer extends ConsumerStatefulWidget {
  const WalletDrawer({super.key});

  @override
  ConsumerState<WalletDrawer> createState() => _WalletDrawerState();
}

class _WalletDrawerState extends ConsumerState<WalletDrawer> {
  final _codeController = TextEditingController();
  String? _redeemError;

  @override
  void initState() {
    super.initState();
    _codeController.addListener(_handleCodeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(ref.read(walletControllerProvider.notifier).ensureDrawerFresh());
    });
  }

  @override
  void dispose() {
    _codeController.removeListener(_handleCodeChanged);
    _codeController.dispose();
    super.dispose();
  }

  void _handleCodeChanged() {
    if (!mounted) {
      return;
    }
    setState(() {
      if (_redeemError != null) {
        _redeemError = null;
      }
    });
  }

  Future<void> _submitRedeem() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _redeemError = null);

    final result = await ref
        .read(walletControllerProvider.notifier)
        .redeem(code);
    if (!mounted) {
      return;
    }
    if (result.error != null) {
      setState(() => _redeemError = result.error);
      return;
    }
    final granted = result.granted;
    if (granted != null) {
      _codeController.clear();
      AppToast.showSuccess(context, '兑换成功，到账 $granted 算力');
    }
  }

  Future<void> _loadMore() async {
    final error = await ref
        .read(walletControllerProvider.notifier)
        .loadMoreLedger();
    if (error != null && mounted) {
      AppToast.showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletControllerProvider);
    return AppDrawer(
      title: '我的算力',
      child: _buildBody(state),
    );
  }

  Widget _buildBody(WalletState state) {
    final overview = state.overview;
    if (overview == null) {
      if (state.loading) {
        return const _WalletDrawerSkeleton();
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s32),
        child: AppErrorState(
          title: '算力信息加载失败',
          description: state.errorMessage.isEmpty
              ? '请检查网络后重试'
              : state.errorMessage,
          onRetry: () =>
              ref.read(walletControllerProvider.notifier).loadOverview(),
        ),
      );
    }

    final balance = state.balance ?? overview.balance;
    final canSubmit = _codeController.text.trim().isNotEmpty && !state.redeeming;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BalanceSection(balance: balance),
        const _SectionDivider(),
        _RedeemSection(
          controller: _codeController,
          errorText: _redeemError,
          redeeming: state.redeeming,
          canSubmit: canSubmit,
          onSubmit: _submitRedeem,
        ),
        const _SectionDivider(),
        _PriceSection(prices: overview.prices, notes: overview.notes),
        const _SectionDivider(),
        _LedgerSection(
          entries: state.entries,
          hasMore: state.hasMoreLedger,
          loadingMore: state.loadingMore,
          onLoadMore: _loadMore,
        ),
      ],
    );
  }
}

class _BalanceSection extends StatelessWidget {
  const _BalanceSection({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('当前算力', style: AppText.caption12),
        const SizedBox(height: AppSpace.s4),
        Text(
          '$balance',
          style: AppText.displayNumber(size: 32, color: AppColors.brand),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          '小美同学每次回答会消耗算力，回复没有生成成功会自动退回。',
          style: AppText.body13,
        ),
      ],
    );
  }
}

class _RedeemSection extends StatelessWidget {
  const _RedeemSection({
    required this.controller,
    required this.errorText,
    required this.redeeming,
    required this.canSubmit,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final String? errorText;
  final bool redeeming;
  final bool canSubmit;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppInputField(
                controller: controller,
                hint: '输入兑换码',
                errorText: errorText,
                readOnly: redeeming,
                textInputAction: TextInputAction.done,
                inputFormatters: <TextInputFormatter>[
                  const _UpperCaseTextFormatter(),
                  LengthLimitingTextInputFormatter(32),
                ],
                onSubmitted: (_) {
                  if (canSubmit) {
                    onSubmit();
                  }
                },
              ),
            ),
            const SizedBox(width: AppSpace.s8),
            AppButton(
              label: '兑换',
              size: AppButtonSize.sm,
              loading: redeeming,
              enabled: canSubmit,
              onTap: canSubmit ? onSubmit : null,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        Text('兑换码由画室或美育集客服发放', style: AppText.caption12),
      ],
    );
  }
}

class _PriceSection extends StatelessWidget {
  const _PriceSection({required this.prices, required this.notes});

  final List<WalletPriceItem> prices;
  final List<String> notes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '消耗说明'),
        if (prices.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s12),
          for (var i = 0; i < prices.length; i++) ...[
            if (i > 0) const AppRule(),
            _PriceRow(item: prices[i]),
          ],
        ],
        if (notes.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s12),
          for (var i = 0; i < notes.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.s4),
            Text(notes[i], style: AppText.caption12),
          ],
        ],
      ],
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.item});

  final WalletPriceItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body14Strong,
                ),
                if (item.desc.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption12,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${item.cost}',
                  style: AppText.number(size: 14, color: AppColors.ink),
                ),
                TextSpan(
                  text: ' 算力 / 次',
                  style: AppText.body14.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LedgerSection extends StatelessWidget {
  const _LedgerSection({
    required this.entries,
    required this.hasMore,
    required this.loadingMore,
    required this.onLoadMore,
  });

  final List<WalletLedgerEntry> entries;
  final bool hasMore;
  final bool loadingMore;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '最近记录'),
        const SizedBox(height: AppSpace.s12),
        if (entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
            child: AppEmptyState(
              icon: Icons.receipt_long_outlined,
              title: '还没有记录',
            ),
          )
        else ...[
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const AppRule(),
            _LedgerRow(entry: entries[i]),
          ],
          if (hasMore) ...[
            const SizedBox(height: AppSpace.s16),
            Center(
              child: AppButton(
                label: '查看更多',
                variant: AppButtonVariant.quiet,
                size: AppButtonSize.sm,
                loading: loadingMore,
                onTap: onLoadMore,
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  const _LedgerRow({required this.entry});

  final WalletLedgerEntry entry;

  @override
  Widget build(BuildContext context) {
    final positive = entry.delta > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title.isEmpty ? '算力变动' : entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body14Strong,
                ),
                if (entry.createTime.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.createTime,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.number(
                      size: 12,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                entry.formattedDelta,
                style: AppText.number(
                  size: 14,
                  color: positive ? AppColors.success : AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '余额 ', style: AppText.caption12),
                    TextSpan(
                      text: '${entry.balance}',
                      style: AppText.number(
                        size: 12,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppSpace.s20),
      child: AppRule(),
    );
  }
}

class _WalletDrawerSkeleton extends StatelessWidget {
  const _WalletDrawerSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSkeleton(width: 56, height: 12),
        SizedBox(height: AppSpace.s8),
        AppSkeleton(width: 96, height: 36, radius: AppRadius.control),
        SizedBox(height: AppSpace.s12),
        AppSkeletonText(lines: 2, lineHeight: 13),
        _SectionDivider(),
        Row(
          children: [
            Expanded(
              child: AppSkeleton(
                height: AppSize.control,
                radius: AppRadius.control,
              ),
            ),
            SizedBox(width: AppSpace.s8),
            AppSkeleton(width: 68, height: AppSize.buttonSm, radius: 12),
          ],
        ),
        SizedBox(height: AppSpace.s8),
        AppSkeleton(width: 168, height: 12),
        _SectionDivider(),
        AppSkeleton(width: 72, height: 18),
        SizedBox(height: AppSpace.s16),
        AppSkeletonText(lines: 4, lineHeight: 16),
        _SectionDivider(),
        AppSkeleton(width: 72, height: 18),
        SizedBox(height: AppSpace.s16),
        AppSkeletonText(lines: 4, lineHeight: 16),
      ],
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  const _UpperCaseTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final upper = newValue.text.toUpperCase();
    if (upper == newValue.text) {
      return newValue;
    }
    return newValue.copyWith(text: upper);
  }
}
