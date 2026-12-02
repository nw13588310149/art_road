import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../shell/ui/shell_layout.dart';
import '../data/ebook_models.dart';
import '../navigation/ebook_navigation.dart';
import '../state/ebooks_controller.dart';
import '../state/ebooks_state.dart';
import 'ebook_detail_view.dart';
import 'widgets/ebook_library_view.dart';
import 'widgets/ebook_shelf_view.dart';
import 'widgets/ebook_side_cards.dart';
import 'widgets/ebook_widgets.dart';

/// 电子书刊：书库（分类、搜索与排序）、我的书架，以及页内详情。
///
/// 入口屏自铺 [AppColors.page]：普通页头（名称、书库 / 我的书架、搜索和排序），
/// 下面左卡是分类筛选和封面网格，右栏是「接着读」（有在读的书时）和编辑推荐。
/// 整页一起滚动。详情自己铺白底板，版式不变。
///
/// 路由参数（均可选）：`{'bookId': String, 'category': 分类 key 或名称}`；
/// 带 `bookId` 时直接打开详情，详情返回即关闭本页（回到首页、收藏、搜索等来源页）。
class EbooksPage extends ConsumerStatefulWidget {
  const EbooksPage({this.args, super.key});

  /// 为 null 时读取当前路由的 arguments。
  final Map<String, dynamic>? args;

  @override
  ConsumerState<EbooksPage> createState() => _EbooksPageState();
}

class _EbooksPageState extends ConsumerState<EbooksPage> {
  final ScrollController _scroll = ScrollController();
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  EbooksQuery? _query;

  /// 从别的页面带参数进来（例如 `bookId`）时页头才有返回，和素材中心一致。
  /// 左导航进入是替换路由，没有返回。
  bool _openedFromPage = false;

  EbooksQuery get _currentQuery => _query ?? const EbooksQuery();

  EbooksController get _controller =>
      ref.read(ebooksControllerProvider(_currentQuery).notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_handleScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_query == null) {
      final args = widget.args ?? ModalRoute.of(context)?.settings.arguments;
      _openedFromPage = args is Map && args.isNotEmpty;
      _query = EbooksQuery.fromArgs(args);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.removeListener(_handleScroll);
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _handleScroll() {
    final browse =
        ref.read(ebooksControllerProvider(_currentQuery)).view ==
        EbooksView.browse;
    if (browse && _scroll.hasClients && _scroll.position.extentAfter < 480) {
      unawaited(_controller.loadMore());
    }
  }

  void _applyFilter(VoidCallback change) {
    if (_scroll.hasClients) {
      _scroll.jumpTo(0);
    }
    change();
  }

  /// 书库和书架共用一个滚动位置，切换时回到页顶。
  void _setView(EbooksView view) => _applyFilter(() => _controller.setView(view));

  void _onKeywordChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 300),
      () => _applyFilter(() => _controller.setKeyword(value)),
    );
  }

  void _onKeywordSubmitted(String value) {
    _debounce?.cancel();
    _applyFilter(() => _controller.setKeyword(value));
  }

  void _clearSearch() {
    _search.clear();
    _onKeywordSubmitted('');
  }

  Future<void> _pickSort(BuildContext anchor, EbookSort current) async {
    final sort = await showAppMenu<EbookSort>(
      context: anchor,
      width: 120,
      selected: current,
      items: [
        for (final sort in EbookSort.values)
          AppMenuItem(value: sort, label: sort.label),
      ],
    );
    if (sort != null && mounted) {
      _applyFilter(() => _controller.setSort(sort));
    }
  }

  Future<void> _toggleFavorite(EbookSummary book) async {
    final ok = await _controller.toggleFavorite(book);
    if (!mounted) {
      return;
    }
    if (ok) {
      AppToast.showSuccess(context, book.favorite ? '已移出书架' : '已加入书架');
    } else {
      AppToast.showError(context, '操作失败，请稍后重试');
    }
  }

  Future<void> _read(EbookSummary book, [int? page]) async {
    final progress = await EbookNavigation.openReader(
      context,
      bookId: book.id,
      page: page ?? ebookStartPage(book),
    );
    if (!mounted) {
      return;
    }
    unawaited(_controller.applyReading(book.id, progress));
  }

  /// 通过 `bookId` 直达的详情返回时关闭整页，其余情况回到列表 / 上一本书。
  void _closeDetail(EbooksState state) {
    final entryId = _currentQuery.bookId;
    final isEntryDetail =
        entryId.isNotEmpty &&
        state.detailStack.length == 1 &&
        state.detailStack.first == entryId;
    if (isEntryDetail) {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
        return;
      }
    }
    _controller.closeDetail();
  }

  @override
  Widget build(BuildContext context) {
    final provider = ebooksControllerProvider(_currentQuery);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);

    ref.listen<EbooksState>(provider, (previous, next) {
      if (!identical(previous?.books, next.books)) {
        // 首屏不足一屏时不会触发滚动，布局完成后再检查一次是否需要加载下一页。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _handleScroll();
          }
        });
      }
      final msg = next.errorMessage;
      // 列表为空时由错误状态展示，有旧数据时只弹轻提示。
      if (msg.isEmpty || msg == previous?.errorMessage || next.books.isEmpty) {
        return;
      }
      AppToast.showError(context, msg);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (controller.mounted) {
          controller.clearError();
        }
      });
    });

    final openId = state.openBookId;
    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: openId != null,
          child: TickerMode(enabled: openId == null, child: _buildList(state)),
        ),
        // 路由在外壳 `_routesWithOwnSurface` 里，详情自己铺回白底板。
        if (openId != null)
          ShellPageSurface(
            clipBehavior: Clip.antiAlias,
            child: EbookDetailView(
              key: ValueKey(openId),
              detail: state.details[openId],
              loading: state.detailLoading.contains(openId),
              error: state.detailErrors[openId] ?? '',
              onBack: () => _closeDetail(state),
              onRetry: () => unawaited(controller.retryDetail()),
              onRead: (book, page) => unawaited(_read(book, page)),
              onToggleFavorite: (book) => unawaited(_toggleFavorite(book)),
              onOpenBook: controller.openDetail,
            ),
          ),
      ],
    );
  }

  Widget _buildList(EbooksState state) {
    final browse = state.view == EbooksView.browse;
    // 只看这一页下面有没有页面：排序菜单这类盖在上面的浮层不算。
    final canPop =
        _openedFromPage && (ModalRoute.of(context)?.canPop ?? false);
    void open(EbookSummary book) => _controller.openDetail(book.id);
    // 接着读只在有在读的书时出现；书库在筛选或搜索时让位给结果。
    final reading = browse && state.hasFilters ? null : state.continueReading;
    final picks = [
      for (final book in state.featured)
        if (book.id != reading?.id) book,
    ];
    final main = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (browse)
            _buildCategoryBar(state)
          else
            EbookShelfBar(state: state, onChanged: _controller.setShelfFilter),
          const SizedBox(height: AppSpace.s12),
          if (browse)
            EbookLibraryView(
              state: state,
              onOpen: open,
              onRetry: () => unawaited(_controller.refresh()),
              onClearSearch: _clearSearch,
              onShowAll: () => _applyFilter(
                () => _controller.setCategory(EbookCategory.allKey),
              ),
            )
          else
            EbookShelfView(
              state: state,
              onOpen: open,
              onRetry: () => unawaited(_controller.refreshShelf()),
              onBrowse: () => _setView(EbooksView.browse),
            ),
        ],
      ),
    );
    final continueCard = reading == null
        ? null
        : EbookContinueCard(
            book: reading,
            onOpen: open,
            onRead: (book) => unawaited(_read(book)),
          );
    final picksCard = picks.isEmpty
        ? null
        : EbookPicksCard(picks: picks, onOpen: open);
    return AppDataPageScaffold(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: AppSpace.s16),
      onRefresh: browse ? _controller.refresh : _controller.refreshShelf,
      children: [
        _buildTitleBar(state, canPop),
        if (continueCard == null && picksCard == null)
          main
        else
          LayoutBuilder(
            builder: (context, box) {
              final sideWidth = box.maxWidth >= 900 ? 300.0 : 280.0;
              // 放不下右栏时排成一列：接着读在网格上面，编辑推荐在下面。
              if (box.maxWidth - sideWidth - AppSpace.s16 < 480) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (continueCard != null) ...[
                      continueCard,
                      const SizedBox(height: AppSpace.s16),
                    ],
                    main,
                    if (picksCard != null) ...[
                      const SizedBox(height: AppSpace.s16),
                      picksCard,
                    ],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: main),
                  const SizedBox(width: AppSpace.s16),
                  SizedBox(
                    width: sideWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ?continueCard,
                        if (continueCard != null && picksCard != null)
                          const SizedBox(height: AppSpace.s16),
                        ?picksCard,
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }

  /// 页头：名称、书库 / 我的书架；书库视图右边是搜索框和排序。
  Widget _buildTitleBar(EbooksState state, bool canPop) {
    final browse = state.view == EbooksView.browse;
    return LayoutBuilder(
      builder: (context, box) => AppTitleBar(
        title: '电子书刊',
        onBack: canPop ? () => Navigator.of(context).maybePop() : null,
        tabs: AppViewTabs<EbooksView>(
          items: const [
            AppViewTab(value: EbooksView.browse, label: '书库'),
            AppViewTab(value: EbooksView.shelf, label: '我的书架'),
          ],
          value: state.view,
          onChanged: _setView,
        ),
        actions: [
          if (browse) ...[
            SizedBox(
              width: box.maxWidth >= 900 ? 260 : 220,
              child: AppSearchField(
                controller: _search,
                hint: '搜索书名、编者、知识点',
                onChanged: _onKeywordChanged,
                onSubmitted: _onKeywordSubmitted,
                onCleared: () => _onKeywordSubmitted(''),
              ),
            ),
            // 抵消文字按钮右边 12 的内距，让排序的文字和下面卡片的右边缘对齐。
            Transform.translate(
              offset: const Offset(AppSpace.s12, 0),
              child: Builder(
                builder: (anchor) => AppPlainButton(
                  label: state.sort.label,
                  icon: Icons.swap_vert_rounded,
                  onTap: () => unawaited(_pickSort(anchor, state.sort)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryBar(EbooksState state) {
    if (state.categories.isEmpty) {
      return const SizedBox(height: AppFilterBar.height);
    }
    return AppFilterBar<String>(
      items: [
        for (final category in state.categories)
          AppFilterItem(value: category.key, label: category.label),
      ],
      value: state.category,
      onChanged: (key) => _applyFilter(() => _controller.setCategory(key)),
    );
  }
}
