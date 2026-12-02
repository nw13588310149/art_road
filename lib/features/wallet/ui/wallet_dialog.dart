import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../state/wallet_controller.dart';
import 'widgets/wallet_balance_card.dart';
import 'widgets/wallet_dialog_parts.dart';
import 'widgets/wallet_ledger_list.dart';
import 'widgets/wallet_notice.dart';
import 'widgets/wallet_prices_section.dart';
import 'widgets/wallet_redeem_section.dart';

/// 打开居中的「我的算力」，版式和今日这类数据页一样：最上面一张头图（当前算力，
/// 右边白卡里是兑换码），下面一排数字卡是消耗说明，再下面一张白卡是最近记录。
///
/// [insufficient] 是提问因为算力不足被退回时接口给的那句话。带着它打开时，顶部说明
/// 为什么弹出来，兑换到账后给「继续提问」。[questionKept] 表示问题还留在输入框里。
Future<void> showWalletDialog(
  BuildContext context, {
  String? insufficient,
  bool questionKept = false,
}) {
  return showAppDialog<void>(
    context: context,
    builder: (_) =>
        WalletDialog(insufficient: insufficient, questionKept: questionKept),
  );
}

class WalletDialog extends ConsumerStatefulWidget {
  const WalletDialog({
    this.insufficient,
    this.questionKept = false,
    super.key,
  });

  final String? insufficient;
  final bool questionKept;

  /// 弹窗最大的宽和高；屏幕放不下时跟着缩小。
  static const double maxWidth = 880;
  static const double maxHeight = 720;

  @override
  ConsumerState<WalletDialog> createState() => _WalletDialogState();
}

class _WalletDialogState extends ConsumerState<WalletDialog> {
  /// 比这窄时改成单栏，整块一起滚动。
  static const double _wideWidth = 720;

  /// 比这矮时（键盘弹出来以后）只留页头和头图：算力和兑换码。
  static const double _bodyHeight = 460;

  static const _padding = EdgeInsets.fromLTRB(
    AppSpace.s16,
    AppSpace.s8,
    AppSpace.s16,
    AppSpace.s16,
  );

  final _codeController = TextEditingController();
  String? _redeemError;

  /// 上一次兑换到账的算力，写在输入框下面；开始填下一个兑换码时清掉。
  int? _lastGranted;

  /// 这次打开以后一共到账的算力，标在余额旁边。
  int _grantedTotal = 0;

  @override
  void initState() {
    super.initState();
    _codeController.addListener(_handleCodeChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(ref.read(walletControllerProvider.notifier).refreshOnOpen());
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
    final typing = _codeController.text.isNotEmpty;
    if (_redeemError == null && !(typing && _lastGranted != null)) {
      return;
    }
    setState(() {
      _redeemError = null;
      if (typing) {
        _lastGranted = null;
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
      setState(() {
        _lastGranted = granted;
        _grantedTotal += granted;
      });
    }
  }

  Future<void> _paste() async {
    String text = '';
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      text = data?.text?.trim() ?? '';
    } catch (_) {
      // 读不到剪贴板（没有授权等）时按没有内容处理。
    }
    if (!mounted) {
      return;
    }
    if (text.isEmpty) {
      AppToast.showInfo(context, '剪贴板里没有可粘贴的兑换码');
      return;
    }
    final upper = text.toUpperCase();
    final code = upper.length > WalletCodeField.maxLength
        ? upper.substring(0, WalletCodeField.maxLength)
        : upper;
    _codeController.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
  }

  Future<void> _loadMore() async {
    final state = ref.read(walletControllerProvider);
    if (!state.hasMoreLedger || state.loadingMore) {
      return;
    }
    final error = await ref
        .read(walletControllerProvider.notifier)
        .loadMoreLedger();
    if (error != null && mounted) {
      AppToast.showError(context, error);
    }
  }

  void _close() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(walletControllerProvider);
    final insets = MediaQuery.viewInsetsOf(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.s24,
        AppSpace.s24,
        AppSpace.s24,
        AppSpace.s24 + insets.bottom,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: WalletDialog.maxWidth,
            maxHeight: WalletDialog.maxHeight,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              clipBehavior: Clip.antiAlias,
              // 和数据页一样铺外壳的底色，白卡和头图浮在上面。
              decoration: const BoxDecoration(
                color: AppColors.page,
                borderRadius: AppRadius.br24,
                boxShadow: AppShadow.overlay,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth < _wideWidth) {
                    return SizedBox(
                      width: constraints.maxWidth,
                      child: _oneColumn(state),
                    );
                  }
                  if (constraints.maxHeight < _bodyHeight) {
                    return SizedBox(
                      width: constraints.maxWidth,
                      child: _compact(state),
                    );
                  }
                  return SizedBox(
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                    child: _full(state),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// iPad 横屏的常态：页头、头图不动，记录在自己的白卡里滚动。
  Widget _full(WalletState state) {
    return Padding(
      padding: _padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [..._top(state), Expanded(child: _lower(state))],
      ),
    );
  }

  /// 键盘弹出来以后：只留页头和头图，按内容取高。
  Widget _compact(WalletState state) {
    return SingleChildScrollView(
      padding: _padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: _top(state, gapBelow: false),
      ),
    );
  }

  /// 页头、因为算力不足打开时的那一条说明、头图。
  List<Widget> _top(
    WalletState state, {
    bool stacked = false,
    bool gapBelow = true,
  }) {
    return [
      WalletDialogHeader(onClose: _close),
      const SizedBox(height: AppSpace.s4),
      ..._notice(),
      WalletHero(
        balance: state.balance ?? state.overview?.balance,
        granted: _grantedTotal,
        stacked: stacked,
        redeem: _redeem(state),
      ),
      if (gapBelow) const SizedBox(height: AppSpace.s16),
    ];
  }

  /// 头图以下：加载、出错，或者消耗说明加记录。
  Widget _lower(WalletState state) {
    final overview = state.overview;
    if (overview == null) {
      return state.loading
          ? const WalletBodySkeleton()
          : WalletCard(child: _error(state));
    }
    final total = state.ledgerTotal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (overview.prices.isNotEmpty || overview.notes.isNotEmpty) ...[
          WalletPricesSection(
            balance: state.balance ?? overview.balance,
            prices: overview.prices,
            notes: overview.notes,
          ),
          const SizedBox(height: AppSpace.s12),
        ],
        Expanded(
          child: WalletCard(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.s16,
              AppSpace.s16,
              AppSpace.s16,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSectionTitle(
                  title: '最近记录',
                  note: total == null || total == 0 ? '' : '共 $total 条',
                ),
                const SizedBox(height: AppSpace.s4),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _handleLedgerScroll,
                    child: CustomScrollView(
                      slivers: [
                        _ledger(state),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: AppSpace.s16),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 屏幕很窄时（不是 iPad 横屏的常态）：头图上下排，数字卡一排两张，整块一起滚动。
  Widget _oneColumn(WalletState state) {
    final overview = state.overview;
    return NotificationListener<ScrollNotification>(
      onNotification: _handleLedgerScroll,
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: _padding.copyWith(bottom: 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ..._top(state, stacked: true),
                  if (overview == null)
                    SizedBox(
                      height: 320,
                      child: state.loading
                          ? const WalletBodySkeleton()
                          : WalletCard(child: _error(state)),
                    )
                  else if (overview.prices.isNotEmpty ||
                      overview.notes.isNotEmpty) ...[
                    WalletPricesSection(
                      balance: state.balance ?? overview.balance,
                      prices: overview.prices,
                      notes: overview.notes,
                      wide: false,
                    ),
                    const SizedBox(height: AppSpace.s12),
                  ],
                ],
              ),
            ),
          ),
          if (overview != null)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s16),
              sliver: DecoratedSliver(
                decoration: WalletCard.decoration,
                sliver: SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.s16,
                    AppSpace.s16,
                    AppSpace.s16,
                    AppSpace.s8,
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: AppSpace.s4),
                          child: AppSectionTitle(title: '最近记录'),
                        ),
                      ),
                      _ledger(state, fillWhenEmpty: false),
                    ],
                  ),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpace.s16)),
        ],
      ),
    );
  }

  /// 因为算力不足弹出来时的那一条说明；到账以后换成「继续提问」。
  List<Widget> _notice() {
    final reason = widget.insufficient;
    if (reason == null) {
      return const [];
    }
    if (_grantedTotal > 0) {
      // 兑换结果和下一步写在同一条里，输入框下面不再重复一遍。一行放得下，所以说得短。
      // 这一条上下各带 4 的点击区域，下面的留白相应少 4，两种状态下面的内容不跳动。
      return [
        Transform.translate(
          offset: const Offset(0, -WalletNotice.hitInset),
          child: WalletNotice(
            tone: AppTone.success,
            message:
                '兑换成功，到账 $_grantedTotal 算力，'
                '${widget.questionKept ? '问题还在输入框里。' : '可以回去再问一次。'}',
            actionLabel: '继续提问',
            onTap: _close,
          ),
        ),
        const SizedBox(height: AppSpace.s12 - WalletNotice.hitInset * 2),
      ];
    }
    final lead = reason.trim().replaceFirst(RegExp(r'[。.！!，,；;\s]+$'), '');
    return [
      AppNotice(
        tone: AppTone.warning,
        icon: Icons.error_outline_rounded,
        message:
            '${lead.isEmpty ? '算力不足' : lead}。'
            '${widget.questionKept ? '问题还留在输入框里，兑换后可以接着问。' : '兑换后可以再问一次。'}',
      ),
      const SizedBox(height: AppSpace.s12),
    ];
  }

  Widget _redeem(WalletState state) => WalletRedeemSection(
    controller: _codeController,
    redeeming: state.redeeming,
    errorText: _redeemError,
    // 因为算力不足打开时，到账的结果写在顶部那一条里。
    granted: widget.insufficient == null ? _lastGranted : null,
    onSubmit: _submitRedeem,
    onPaste: _paste,
  );

  Widget _ledger(WalletState state, {bool fillWhenEmpty = true}) =>
      WalletLedgerSliver(
        entries: state.entries,
        hasMore: state.hasMoreLedger,
        loadingMore: state.loadingMore,
        pageSize: state.ledgerPageSize,
        onLoadMore: _loadMore,
        fillWhenEmpty: fillWhenEmpty,
      );

  Widget _error(WalletState state) => AppErrorState(
    title: '算力信息加载失败',
    description: state.errorMessage.isEmpty ? '请检查网络后重试' : state.errorMessage,
    onRetry: () => ref.read(walletControllerProvider.notifier).loadOverview(),
  );

  /// 记录滚到快见底时接着取下一页；「查看更多」留给内容不满一屏、滚不动的时候。
  bool _handleLedgerScroll(ScrollNotification notification) {
    if (notification.metrics.axis == Axis.vertical &&
        notification.metrics.extentAfter < 96) {
      scheduleMicrotask(() {
        if (mounted) {
          unawaited(_loadMore());
        }
      });
    }
    return false;
  }
}
