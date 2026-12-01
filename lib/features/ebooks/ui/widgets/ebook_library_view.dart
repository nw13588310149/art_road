import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/ebook_models.dart';
import '../../state/ebooks_state.dart';
import 'ebook_widgets.dart';

/// 空、加载、出错时网格区域的高度。
const double kEbookStateHeight = 320;

/// 卡片里的封面网格：按卡片内宽排 3 到 5 列。
class EbookCoverGrid extends StatelessWidget {
  const EbookCoverGrid({
    required this.books,
    required this.onOpen,
    this.metaOf,
    super.key,
  });

  final List<EbookSummary> books;
  final ValueChanged<EbookSummary> onOpen;

  /// 格子下面那一行；为空时用 [ebookTileMeta]。
  final String Function(EbookSummary book)? metaOf;

  static const double gap = AppSpace.s24;

  static int columnsFor(double width) => width >= 760
      ? 5
      : width >= 560
      ? 4
      : 3;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => AppTileGrid(
        columns: columnsFor(box.maxWidth),
        gap: gap,
        children: [
          for (final book in books)
            EbookTile(
              book: book,
              meta: metaOf?.call(book),
              onTap: () => onOpen(book),
            ),
        ],
      ),
    );
  }
}

/// 书库视图在筛选条下面的部分：筛选后的结果说明、封面网格、列表末尾。
class EbookLibraryView extends StatelessWidget {
  const EbookLibraryView({
    required this.state,
    required this.onOpen,
    required this.onRetry,
    required this.onClearSearch,
    required this.onShowAll,
    super.key,
  });

  final EbooksState state;
  final ValueChanged<EbookSummary> onOpen;
  final VoidCallback onRetry;
  final VoidCallback onClearSearch;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    if (state.books.isEmpty) {
      return SizedBox(height: kEbookStateHeight, child: _buildState());
    }
    final label = state.categoryLabelOf(state.category);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 没筛选时总数已经写在数字卡上，这里只在筛选后说结果有几本。
        if (state.hasFilters) ...[
          AppSectionTitle(
            title: state.keyword.isNotEmpty
                ? '搜索结果'
                : (label.isEmpty ? '全部书刊' : label),
            note: '共 ${state.total} 本',
          ),
          const SizedBox(height: AppSpace.s16),
        ],
        Stack(
          children: [
            EbookCoverGrid(books: state.books, onOpen: onOpen),
            // 换筛选时先留着旧的书，等新结果回来再换。
            if (state.loading)
              const Positioned.fill(
                child: AppLoadingOverlay(scrimColor: Color(0xB3FFFFFF)),
              ),
          ],
        ),
        _ListEnd(state: state),
      ],
    );
  }

  Widget _buildState() {
    if (state.loading) {
      return const Center(child: AppLoadingIndicator());
    }
    if (state.errorMessage.isNotEmpty) {
      return AppErrorState(
        title: '书刊加载失败',
        description: state.errorMessage,
        onRetry: onRetry,
      );
    }
    if (state.keyword.isNotEmpty) {
      return AppEmptyState(
        icon: Icons.search_rounded,
        title: '没有找到与「${state.keyword}」相关的书刊',
        description: '换个书名、编者或知识点试试',
        actionLabel: '清除搜索',
        onAction: onClearSearch,
      );
    }
    return AppEmptyState(
      icon: Icons.menu_book_outlined,
      title: '这个分类下暂时还没有书刊',
      description: '换个分类看看',
      actionLabel: state.hasFilters ? '查看全部书刊' : null,
      onAction: state.hasFilters ? onShowAll : null,
    );
  }
}

class _ListEnd extends StatelessWidget {
  const _ListEnd({required this.state});

  final EbooksState state;

  @override
  Widget build(BuildContext context) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: Center(child: AppLoadingIndicator()),
      );
    }
    if (state.hasMore) {
      return const SizedBox(height: AppSpace.s16);
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s24),
      child: Center(child: Text('已经到底了', style: AppText.caption12)),
    );
  }
}
