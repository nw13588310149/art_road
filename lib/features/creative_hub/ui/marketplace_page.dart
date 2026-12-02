import '../../../core/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../../shell/ui/shell_layout.dart';
import '../data/creative_models.dart';
import '../data/market_repository.dart';
import '../state/market_controller.dart';
import 'market/market_detail.dart';
import 'market/market_home.dart';
import 'market/market_moderation.dart';
import 'market/market_order_list.dart';
import 'market/market_seller.dart';
import 'marketplace_editor.dart';
import 'market_forms.dart';
import 'market_order_page.dart';

final _listingProvider = FutureProvider.autoDispose
    .family<MarketListing, String>(
      (ref, id) => ref.watch(marketRepositoryProvider).listing(id),
    );

class MarketplacePage extends ConsumerWidget {
  const MarketplacePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(demoSessionProvider)) return const _DemoMarketplacePage();
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text('作品集市暂未开通，发布与交易功能暂不可用。', textAlign: TextAlign.center),
      ),
    );
  }
}

/// 页头上的几个视图；其余（作品、订单、发布）是从这些视图点进去的下一层。
const _tabViews = {'discover', 'orders', 'seller', 'moderation'};

/// 集市：页头「集市」+ 发现作品 / 我的订单 / 创作者工作台（校长、管理员多集市审核），
/// 唯一的主按钮「发布作品」。四个视图都铺在外壳底色上：页头在同一个位置，下面是白卡
/// （发现作品另有订单提醒）。点进去的作品、订单和发布表单各占整页白色底板，返回回到来处。
class _DemoMarketplacePage extends ConsumerStatefulWidget {
  const _DemoMarketplacePage();
  @override
  ConsumerState<_DemoMarketplacePage> createState() =>
      __DemoMarketplacePageState();
}

class __DemoMarketplacePageState extends ConsumerState<_DemoMarketplacePage> {
  String _view = 'discover', _sellerTab = 'listings', _returnView = 'discover';
  String? _selected, _order;
  MarketListing? _editing;
  bool _initialized = false;
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map && args['listingId'] != null) {
        _selected = '${args['listingId']}';
        _view = 'detail';
      }
    }
  }

  void _back() => setState(() {
    _view = _tabViews.contains(_returnView) ? _returnView : 'discover';
    _returnView = 'discover';
    _selected = null;
    _order = null;
  });
  void _open(MarketListing w) => setState(() {
    if (_tabViews.contains(_view)) _returnView = _view;
    _selected = w.id;
    _view = 'detail';
  });
  void _openOrder(String id) => setState(() {
    if (_tabViews.contains(_view)) {
      _returnView = _view;
    } else if (_view == 'detail') {
      _returnView = 'orders';
    }
    _order = id;
    _view = 'order';
  });
  void _edit([MarketListing? w]) => setState(() {
    // 保存或提交后回到工作台，刚发布的作品和它的审核状态在那里。
    _returnView = 'seller';
    _sellerTab = 'listings';
    _editing = w;
    _view = 'editor';
  });

  Future<void> _checkout(MarketListing w) async {
    final order = await showAppDrawer<MarketOrder>(
      context: context,
      barrierDismissible: false,
      builder: (_) => MarketCheckout(listing: w),
    );
    if (mounted && order != null) _openOrder(order.id);
  }

  Future<void> _share(MarketListing w) async {
    final route = Uri(path: '/market', queryParameters: {'listingId': w.id});
    final uri = Uri.base.replace(fragment: '$route');
    await Clipboard.setData(
      ClipboardData(text: '${w.title} · ${w.author}\n$uri'),
    );
    if (mounted) AppToast.showSuccess(context, '作品链接已复制');
  }

  @override
  Widget build(BuildContext context) {
    final Widget content;
    if (_view == 'editor') {
      content = _surface(MarketplaceEditor(initial: _editing, onClose: _back));
    } else if (_view == 'order' && _order != null) {
      content = _surface(MarketOrderPage(orderId: _order!, onBack: _back));
    } else if (_view == 'detail' && _selected != null) {
      content = _surface(_detail(_selected!));
    } else {
      content = _tabs();
    }
    return PopScope(
      canPop: _tabViews.contains(_view),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _view != 'editor') _back();
      },
      child: content,
    );
  }

  /// 作品、订单、发布表单这些下一层页面用整页白色底板。
  Widget _surface(Widget child) =>
      ShellPageSurface(clipBehavior: Clip.antiAlias, child: child);

  Widget _detail(String id) {
    final cached = ref.watch(
      commerceProvider.select(
        (s) => s.listings.where((l) => l.id == id).firstOrNull,
      ),
    );
    Widget view(MarketListing w) => MarketListingDetail(
      listing: w,
      onBack: _back,
      onCheckout: _checkout,
      onOpenOrder: _openOrder,
      onEdit: _edit,
      onShare: _share,
    );
    if (cached != null) return view(cached);
    return ref
        .watch(_listingProvider(id))
        .when(
          data: view,
          loading: () => AppPageBody(
            scrollable: false,
            builder: (context, wide) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTitleBar(title: '作品', onBack: _back),
                const Expanded(child: Center(child: AppLoadingIndicator())),
              ],
            ),
          ),
          error: (e, _) => AppPageBody(
            builder: (context, wide) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppTitleBar(title: '作品', onBack: _back),
                const SizedBox(height: 48),
                AppErrorState(
                  title: '作品暂时无法查看',
                  description: '$e'.replaceFirst('Bad state: ', ''),
                  onRetry: () => ref.invalidate(_listingProvider(id)),
                ),
              ],
            ),
          ),
        );
  }

  Widget _tabs() {
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final manager = role == 'principal' || role == 'admin';
    // iOS 上架版没有应用内交易：只留发现作品（管理员、校长另有集市审核），不能发布。
    final commerce = ref.watch(inAppCommerceEnabledProvider);
    final view = switch (_view) {
      'moderation' when !manager => 'discover',
      'orders' || 'seller' when !commerce => 'discover',
      _ => _view,
    };
    final tabs = [
      const AppViewTab(value: 'discover', label: '发现作品'),
      if (commerce) ...const [
        AppViewTab(value: 'orders', label: '我的订单'),
        AppViewTab(value: 'seller', label: '创作者工作台'),
      ],
      if (manager) const AppViewTab(value: 'moderation', label: '集市审核'),
    ];
    final header = AppTitleBar(
      title: '集市',
      tabs: tabs.length < 2
          ? null
          : AppViewTabs<String>(
              items: tabs,
              value: view,
              onChanged: (v) => setState(() => _view = v),
            ),
      actions: [
        if (view == 'orders')
          AppPlainButton(
            label: '收货地址',
            icon: Icons.location_on_outlined,
            onTap: () => showAppDrawer<void>(
              context: context,
              builder: (_) => const MarketAddressBook(),
            ),
          )
        else
          AppIconAction(
            icon: Icons.refresh_rounded,
            semanticLabel: switch (view) {
              'moderation' => '刷新审核队列',
              'seller' => '刷新工作台',
              _ => '刷新集市',
            },
            onTap: view == 'moderation'
                ? () => ref.invalidate(marketModerationProvider)
                : ref.read(commerceProvider.notifier).load,
          ),
        if (commerce && view != 'moderation') ...[
          const SizedBox(width: AppSpace.s8),
          AppButton(
            label: '发布作品',
            icon: Icons.add_rounded,
            onTap: () => _edit(),
          ),
        ],
      ],
    );
    if (view == 'discover') {
      return MarketHome(
        header: header,
        search: _search,
        onOpen: _open,
        onOpenOrder: _openOrder,
        onOpenOrders: ({required seller}) => setState(() {
          if (seller) _sellerTab = 'orders';
          _view = seller ? 'seller' : 'orders';
        }),
      );
    }
    return _tabPage(header, view);
  }

  /// 订单、工作台、审核：页头和发现作品在同一个位置（切页签时不跳），
  /// 下面一张撑满的白卡，内容在卡里滚动。
  Widget _tabPage(Widget header, String view) {
    return ColoredBox(
      color: AppColors.page,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const SizedBox(height: AppSpace.s16),
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.card),
                border: Border.all(color: AppColors.lineSoft),
              ),
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = AppPageBody.isWide(box.maxWidth);
                  return CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.all(AppSpace.card),
                        sliver: SliverMainAxisGroup(
                          slivers: switch (view) {
                            'orders' => [
                              MarketOrderList(
                                seller: false,
                                wide: wide,
                                onSelect: _openOrder,
                                onBrowse: () =>
                                    setState(() => _view = 'discover'),
                              ),
                            ],
                            'seller' => marketSellerSlivers(
                              tab: _sellerTab,
                              onTab: (v) => setState(() => _sellerTab = v),
                              wide: wide,
                              onDetail: _open,
                              onEdit: _edit,
                              onOrder: _openOrder,
                            ),
                            'moderation' => marketModerationSlivers(),
                            _ => const <Widget>[],
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
