import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../data/gallery_models.dart';
import '../../state/gallery_state.dart';
import 'gallery_widgets.dart';

/// 素材中心的入口屏：页头（名称、科目页签，右边搜索、排序和「我的收藏」）直接放在
/// 外壳底色上，范画瀑布流放在一张白卡里，卡标题行是件数和题材切换。整页一起滚动，
/// 下拉刷新，到底自动加载下一页。
class GalleryBrowser extends StatelessWidget {
  const GalleryBrowser({
    required this.state,
    required this.scrollController,
    required this.onBack,
    required this.onSubjectChanged,
    required this.onCategoryChanged,
    required this.onSortChanged,
    required this.onKeywordChanged,
    required this.onResetFilters,
    required this.onRefresh,
    required this.onOpen,
    required this.onToggleFavorite,
    required this.onOpenCollection,
    super.key,
  });

  final GalleryState state;
  final ScrollController scrollController;
  final VoidCallback? onBack;
  final ValueChanged<String> onSubjectChanged;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<GallerySort> onSortChanged;
  final ValueChanged<String> onKeywordChanged;
  final VoidCallback onResetFilters;
  final Future<void> Function() onRefresh;
  final ValueChanged<GalleryWork> onOpen;
  final ValueChanged<GalleryWork> onToggleFavorite;
  final VoidCallback onOpenCollection;

  static const subjects = <String>['', '素描', '色彩', '速写'];

  static const double _gap = AppSpace.s16;

  /// 第二级（题材）：未选科目时只列跨科分类，选了科目再列该科目的分类。
  static List<GalleryCategory> categoriesOf(GalleryState state) => [
    for (final category in state.visibleCategories)
      if (category.key != GalleryCategory.allKey &&
          (state.subject.isNotEmpty || category.subject == null))
        category,
  ];

  /// 去掉分类名里重复的科目前缀：「素描 · 石膏」→「石膏」。
  static String shortLabel(GalleryCategory category) {
    final subject = category.subject;
    if (subject == null) {
      return category.label;
    }
    final label = category.label.replaceFirst(RegExp('^$subject\\s*·\\s*'), '');
    return label.isEmpty ? category.label : label;
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.page,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppRefreshIndicator(
            onRefresh: onRefresh,
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = AppPageBody.isWide(box.maxWidth);
                return CustomScrollView(
                  controller: scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(child: _header(wide)),
                    const SliverToBoxAdapter(child: SizedBox(height: _gap)),
                    DecoratedSliver(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                        border: Border.all(color: AppColors.lineSoft),
                      ),
                      sliver: SliverPadding(
                        padding: const EdgeInsets.all(AppSpace.card),
                        sliver: SliverMainAxisGroup(
                          slivers: [
                            SliverToBoxAdapter(
                              child: _CardHeader(
                                state: state,
                                onCategoryChanged: onCategoryChanged,
                              ),
                            ),
                            const SliverToBoxAdapter(
                              child: SizedBox(height: AppSpace.s16),
                            ),
                            ..._content(wide, box.maxHeight),
                          ],
                        ),
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: _gap)),
                  ],
                );
              },
            ),
          ),
          // 切换筛选时保留旧作品，中间显示加载动画。
          if (state.loading && state.works.isNotEmpty)
            const Positioned.fill(child: AppLoadingOverlay()),
        ],
      ),
    );
  }

  /// 页头：科目是第一级，放在名称旁边；搜索、排序和收藏入口靠右。
  Widget _header(bool wide) {
    return AppTitleBar(
      title: '素材中心',
      onBack: onBack,
      tabs: AppViewTabs<String>(
        items: [
          for (final subject in subjects)
            AppViewTab(value: subject, label: subject.isEmpty ? '全部' : subject),
        ],
        value: state.subject,
        onChanged: onSubjectChanged,
      ),
      actions: [
        SizedBox(
          width: wide ? 240 : 200,
          child: GallerySearchBox(
            keyword: state.keyword,
            onChanged: onKeywordChanged,
          ),
        ),
        const SizedBox(width: AppSpace.s4),
        GallerySortButton(value: state.sort, onChanged: onSortChanged),
        // 按钮自带 12 的内距，向右抵消，文字和下面白卡的右边缘对齐。
        Transform.translate(
          offset: const Offset(AppSpace.s12, 0),
          child: AppPlainButton(
            label: '我的收藏',
            icon: Icons.star_border_rounded,
            onTap: onOpenCollection,
          ),
        ),
      ],
    );
  }

  /// 白卡以外和卡标题行占去的高度：页头 44、间距 16、卡内距 16 × 2、卡标题行 44
  /// 和它下面的 16、页面底部 16。
  static const double _chrome = 168;

  List<Widget> _content(bool wide, double viewport) {
    if (state.works.isEmpty) {
      // 没有范画时白卡撑到一屏的底，空状态居中，下面不露出一大片底色。
      return [
        SliverToBoxAdapter(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: viewport.isFinite && viewport > _chrome
                  ? viewport - _chrome
                  : 0,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: _emptyBody(),
              ),
            ),
          ),
        ),
      ];
    }
    final works = state.works;
    return [
      SliverAppMasonryGrid(
        columns: wide ? 4 : 3,
        gap: AppPageBody.tileGap(wide),
        itemCount: works.length,
        aspectRatioOf: (index) => GalleryWorkTile.aspectOf(works[index]),
        itemBuilder: (context, index) {
          final work = works[index];
          return GalleryWorkTile(
            work: work,
            onOpen: () => onOpen(work),
            onToggleFavorite: () => onToggleFavorite(work),
          );
        },
      ),
      SliverToBoxAdapter(child: _ListFooter(state: state)),
    ];
  }

  Widget _emptyBody() {
    // 列表为空时 controller 把失败原因留在 errorMessage 里。
    final failed = state.loadFailed || state.errorMessage.isNotEmpty;
    if (state.loading) {
      return const AppLoadingIndicator();
    }
    if (failed) {
      return AppErrorState(
        title: '范画加载失败',
        description: '请检查网络后重试',
        onRetry: () => unawaited(onRefresh()),
      );
    }
    if (state.keyword.isNotEmpty) {
      return AppEmptyState(
        icon: Icons.search_off_rounded,
        title: '没有找到与「${state.keyword}」相关的范画',
        description: '换个关键词试试，比如作者、题材或点评要点里的词',
        actionLabel: '清除搜索',
        onAction: () => onKeywordChanged(''),
      );
    }
    if (state.hasFilters) {
      return AppEmptyState(
        icon: Icons.image_outlined,
        title: '这个分类下暂时还没有范画',
        description: '换个科目或分类看看',
        actionLabel: '清除筛选',
        onAction: onResetFilters,
      );
    }
    return const AppEmptyState(
      icon: Icons.image_outlined,
      title: '还没有范画',
      description: '老师上传范画后会出现在这里',
    );
  }
}

/// 卡标题行：「范画 · 共 n 幅」，后面是题材切换；题材多时可以左右滑动。
class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.state, required this.onCategoryChanged});

  final GalleryState state;
  final ValueChanged<String> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    final categories = GalleryBrowser.categoriesOf(state);
    final showCount = state.works.isNotEmpty && state.total > 0;
    return SizedBox(
      height: AppViewTabs.height,
      child: Row(
        children: [
          Semantics(header: true, child: Text('范画', style: AppText.title16)),
          if (showCount) ...[
            const SizedBox(width: AppSpace.s8),
            Text('共 ${state.total} 幅', style: AppText.caption12),
          ],
          if (categories.isNotEmpty) ...[
            const SizedBox(width: AppSpace.s24),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: AppViewTabs<String>(
                  dense: true,
                  items: [
                    const AppViewTab(
                      value: GalleryCategory.allKey,
                      label: '全部题材',
                    ),
                    for (final category in categories)
                      AppViewTab(
                        value: category.key,
                        label: GalleryBrowser.shortLabel(category),
                      ),
                  ],
                  value: state.category,
                  onChanged: onCategoryChanged,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ListFooter extends StatelessWidget {
  const _ListFooter({required this.state});

  final GalleryState state;

  @override
  Widget build(BuildContext context) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpace.s24),
        child: Center(child: AppLoadingIndicator()),
      );
    }
    if (state.hasMore) {
      return const SizedBox(height: AppSpace.s24);
    }
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s32),
      child: Center(
        child: Text('已显示全部 ${state.works.length} 幅', style: AppText.caption12),
      ),
    );
  }
}
