import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/art/art_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../data/gallery_models.dart';
import '../../state/gallery_overview.dart';
import '../../state/gallery_state.dart';
import 'gallery_hero.dart';
import 'gallery_widgets.dart';

/// 素材中心的入口屏，与「今日工作」同一套数据页版式：渐变头图（科目胶囊、
/// 名师范画环、推荐高分卷）、四张数字卡，范画瀑布流放在一张白卡里，卡标题行是
/// 题材、搜索和排序。整页一起滚动，到底自动加载下一页。
class GalleryBrowser extends ConsumerWidget {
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
    required this.onOpenWork,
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
  final ValueChanged<String> onOpenWork;
  final ValueChanged<GalleryWork> onToggleFavorite;
  final VoidCallback onOpenCollection;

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
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(galleryOverviewProvider).valueOrNull;
    Future<void> refreshAll() {
      ref.invalidate(galleryOverviewProvider);
      return onRefresh();
    }

    return ColoredBox(
      color: AppColors.page,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppRefreshIndicator(
            onRefresh: refreshAll,
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = AppPageBody.isWide(box.maxWidth);
                return CustomScrollView(
                  controller: scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: GalleryHero(
                        overview: overview,
                        subject: state.subject,
                        onSubjectChanged: onSubjectChanged,
                        onRefresh: () => unawaited(refreshAll()),
                        onOpen: (work) => onOpenWork(work.id),
                        onBack: onBack,
                      ),
                    ),
                    const SliverToBoxAdapter(child: SizedBox(height: _gap)),
                    SliverToBoxAdapter(child: _tiles(overview)),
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
                                onSortChanged: onSortChanged,
                                onKeywordChanged: onKeywordChanged,
                              ),
                            ),
                            const SliverToBoxAdapter(
                              child: SizedBox(height: AppSpace.s16),
                            ),
                            ..._content(wide),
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

  Widget _tiles(GalleryOverview? data) {
    String count(int? value) => value == null ? '–' : '$value';
    final top = data?.topExamPaper();
    final subjects = [
      for (final subject in GalleryHero.subjects.skip(1))
        '$subject ${data?.bySubject[subject] ?? 0}',
    ].join(' · ');
    return AppDataTiles(
      items: [
        AppDataTile(
          label: '素材总数',
          value: count(data?.total),
          unit: '幅',
          caption: data == null ? '' : subjects,
          icon: Icons.collections_outlined,
          tint: AppDataTint.purple,
        ),
        AppDataTile(
          label: '联考高分卷',
          value: count(data?.examCount),
          unit: '幅',
          caption: top == null ? '各科高分原卷' : '最高 ${formatScore(top.score)} 分',
          icon: Icons.workspace_premium_outlined,
          tint: AppDataTint.amber,
        ),
        AppDataTile(
          label: '学生优秀作品',
          value: count(data?.studentCount),
          unit: '幅',
          caption: '同龄人的作品，可对照练习',
          icon: Icons.emoji_people_outlined,
          tint: AppDataTint.teal,
        ),
        AppDataTile(
          label: '我的收藏',
          value: count(data?.favoriteCount),
          unit: '幅',
          caption: '点星标收藏的范画',
          icon: Icons.star_border_rounded,
          tint: AppDataTint.pink,
          onTap: onOpenCollection,
        ),
      ],
    );
  }

  List<Widget> _content(bool wide) {
    if (state.works.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(child: _emptyBody()),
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

/// 卡标题行：「范画 · 共 n 幅」、题材切换，右边搜索和排序；放不下时题材换到第二行。
class _CardHeader extends StatelessWidget {
  const _CardHeader({
    required this.state,
    required this.onCategoryChanged,
    required this.onSortChanged,
    required this.onKeywordChanged,
  });

  final GalleryState state;
  final ValueChanged<String> onCategoryChanged;
  final ValueChanged<GallerySort> onSortChanged;
  final ValueChanged<String> onKeywordChanged;

  /// 标题约 100、五个题材约 330、搜索和排序约 300。
  static const double _oneRowWidth = 800;

  @override
  Widget build(BuildContext context) {
    final categories = GalleryBrowser.categoriesOf(state);
    final showCount = state.works.isNotEmpty && state.total > 0;
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Semantics(header: true, child: Text('范画', style: AppText.title16)),
        if (showCount) ...[
          const SizedBox(width: AppSpace.s8),
          Text('共 ${state.total} 幅', style: AppText.caption12),
        ],
      ],
    );
    final Widget? tabs = categories.isEmpty
        ? null
        : AppViewTabs<String>(
            dense: true,
            items: [
              const AppViewTab(value: GalleryCategory.allKey, label: '全部题材'),
              for (final category in categories)
                AppViewTab(
                  value: category.key,
                  label: GalleryBrowser.shortLabel(category),
                ),
            ],
            value: state.category,
            onChanged: onCategoryChanged,
          );
    final tools = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 220,
          child: GallerySearchBox(
            keyword: state.keyword,
            onChanged: onKeywordChanged,
            size: AppControlSize.sm,
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        GallerySortButton(value: state.sort, onChanged: onSortChanged),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (tabs == null || box.maxWidth >= _oneRowWidth) {
          return Row(
            children: [
              heading,
              const SizedBox(width: AppSpace.s24),
              Expanded(
                child: tabs == null
                    ? const SizedBox.shrink()
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: tabs,
                        ),
                      ),
              ),
              const SizedBox(width: AppSpace.s16),
              tools,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [heading, const Spacer(), tools]),
            const SizedBox(height: AppSpace.s12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: tabs,
            ),
          ],
        );
      },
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
