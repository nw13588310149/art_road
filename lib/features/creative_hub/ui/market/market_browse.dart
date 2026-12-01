import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/app_providers.dart';
import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';
import '../../state/market_controller.dart';
import '../creative_widgets.dart';
import 'market_parts.dart';

const _sorts = {'newest': '最近发布', 'priceAsc': '价格从低到高', 'priceDesc': '价格从高到低'};

/// 「发现作品」的几组 sliver：科目筛选和搜索一行；分区标题写件数和演示交易，
/// 右边是交易方式、只看收藏和排序；下面是作品网格，宽屏 4 列、窄屏 3 列，
/// 每幅画在中性灰底上完整显示。
List<Widget> marketBrowseSlivers({
  required bool wide,
  required TextEditingController search,
  required ValueChanged<MarketListing> onOpen,
}) => [
  SliverToBoxAdapter(
    child: _BrowseControls(wide: wide, search: search),
  ),
  _BrowseGrid(wide: wide, search: search, onOpen: onOpen),
];

class _BrowseControls extends ConsumerWidget {
  const _BrowseControls({required this.wide, required this.search});
  final bool wide;
  final TextEditingController search;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(commerceProvider);
    final controller = ref.read(commerceProvider.notifier);
    final count = ref.watch(marketVisibleProvider).length;
    final commerce = ref.watch(inAppCommerceEnabledProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpace.s12),
        Row(
          children: [
            Expanded(
              child: AppFilterBar<String>(
                items: [
                  const AppFilterItem(value: '', label: '全部'),
                  for (final subject in creativeSubjects)
                    AppFilterItem(
                      value: subject,
                      label: marketSubjectLabel(subject),
                    ),
                ],
                value: state.subject,
                onChanged: (v) => controller.filter(subject: v),
              ),
            ),
            const SizedBox(width: AppSpace.s16),
            SizedBox(
              width: wide ? 260 : 220,
              child: AppSearchField(
                controller: search,
                hint: '搜索作品或作者',
                onChanged: (v) => controller.filter(keyword: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        AppSectionTitle(
          title: state.subject.isEmpty
              ? '全部作品'
              : '${marketSubjectLabel(state.subject)}作品',
          note: commerce ? '$count 件 · $marketDemoNote' : '$count 件',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (commerce) ...[
                AppViewTabs<String>(
                  dense: true,
                  items: const [
                    AppViewTab(value: '', label: '所有方式'),
                    AppViewTab(value: 'digital', label: '数字授权'),
                    AppViewTab(value: 'physical', label: '实物作品'),
                    AppViewTab(value: 'showcase', label: '仅展示'),
                  ],
                  value: state.kind,
                  onChanged: (v) => controller.filter(kind: v),
                ),
                const SizedBox(height: 20, child: AppRule.vertical(gap: 25)),
              ],
              AppPlainButton(
                label: '收藏',
                semanticLabel: state.savedOnly ? '只看收藏，已打开' : '只看收藏',
                icon: state.savedOnly
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: state.savedOnly
                    ? AppColors.ink
                    : AppColors.textSecondary,
                onTap: () => controller.filter(savedOnly: !state.savedOnly),
              ),
              if (commerce)
                Transform.translate(
                  offset: const Offset(AppSpace.s12, 0),
                  child: Builder(
                    builder: (anchor) => AppPlainButton(
                      label: _sorts[state.sort] ?? '最近发布',
                      icon: Icons.swap_vert_rounded,
                      semanticLabel: '排序：${_sorts[state.sort] ?? '最近发布'}',
                      onTap: () async {
                        final picked = await showAppMenu<String>(
                          context: anchor,
                          selected: state.sort,
                          items: [
                            for (final e in _sorts.entries)
                              AppMenuItem(value: e.key, label: e.value),
                          ],
                        );
                        if (picked != null) controller.filter(sort: picked);
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (state.error.isNotEmpty && state.listings.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s12),
          AppNotice(message: state.error, tone: AppTone.warning),
        ],
        const SizedBox(height: AppSpace.s16),
      ],
    );
  }
}

class _BrowseGrid extends ConsumerWidget {
  const _BrowseGrid({
    required this.wide,
    required this.search,
    required this.onOpen,
  });
  final bool wide;
  final TextEditingController search;
  final ValueChanged<MarketListing> onOpen;

  Future<void> _favorite(
    BuildContext context,
    WidgetRef ref,
    MarketListing w,
  ) async {
    final result = await ref.read(commerceProvider.notifier).favorite(w.id);
    if (context.mounted && !result.success) {
      AppToast.showError(context, result.error);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(commerceProvider);
    final controller = ref.read(commerceProvider.notifier);
    final rows = ref.watch(marketVisibleProvider);
    final commerce = ref.watch(inAppCommerceEnabledProvider);
    final columns = wide ? 4 : 3;
    final gap = AppPageBody.tileGap(wide);
    if (state.loading && !state.loaded) {
      return SliverToBoxAdapter(
        child: AppTileGrid(
          columns: columns,
          gap: gap,
          children: [
            for (var i = 0; i < columns; i++)
              const AspectRatio(
                aspectRatio: 1,
                child: AppSkeleton(height: double.infinity, radius: 6),
              ),
          ],
        ),
      );
    }
    if (state.error.isNotEmpty && state.listings.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 48),
          child: AppErrorState(
            title: '集市加载失败',
            description: state.error,
            onRetry: controller.load,
          ),
        ),
      );
    }
    if (rows.isEmpty) {
      final keyword = state.keyword.trim();
      void clearSearch() {
        search.clear();
        controller.filter(keyword: '');
      }

      final (title, description, action, onAction) = keyword.isNotEmpty
          ? ('没有找到与「$keyword」相关的作品', '换个作品名或作者再搜。', '清除搜索', clearSearch)
          : state.savedOnly
          ? (
              '还没有收藏的作品',
              '在作品名称右边点书签收藏，之后打开「收藏」就能找到。',
              '查看全部作品',
              () => controller.filter(savedOnly: false),
            )
          : (
              '没有符合条件的作品',
              '换个科目或交易方式看看。',
              '清除筛选',
              () {
                search.clear();
                controller.clearFilters();
              },
            );
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 40),
          child: AppEmptyState(
            title: title,
            description: description,
            actionLabel: action,
            onAction: onAction,
          ),
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverAppTileGrid(
          columns: columns,
          gap: gap,
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final w = rows[i];
            return AppImageTile(
              image: MarketThumb(src: w.cover),
              title: w.title,
              meta: marketTileMeta(w, commerce: commerce),
              onTap: () => onOpen(w),
              // 一屏里可能有好几件已收藏，状态靠实心图标表示，不用品牌紫。
              action: AppIconAction(
                icon: Icons.bookmark_border_rounded,
                activeIcon: Icons.bookmark_rounded,
                active: w.favorite,
                activeColor: AppColors.ink,
                semanticLabel: w.favorite ? '取消收藏作品' : '收藏作品',
                onTap: state.busy ? null : () => _favorite(context, ref, w),
              ),
            );
          },
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpace.s24),
            child: Text('已显示全部 ${rows.length} 件作品', style: AppText.caption12),
          ),
        ),
      ],
    );
  }
}
