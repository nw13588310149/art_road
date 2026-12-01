import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/student_artworks_controller.dart';
import 'artwork_upload_dialog.dart';
import 'student_artwork_detail_view.dart';
import 'widgets/artwork_page_parts.dart';

/// 学生「作品档案」：页签按点评状态分，主栏是按月分组的作品，侧栏是点评小结。
class StudentArtworksView extends ConsumerStatefulWidget {
  const StudentArtworksView({this.initialArtworkId, super.key});

  final String? initialArtworkId;

  @override
  ConsumerState<StudentArtworksView> createState() =>
      _StudentArtworksViewState();
}

class _StudentArtworksViewState extends ConsumerState<StudentArtworksView> {
  final _scrollController = ScrollController();
  String? _detailId;
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _detailId = widget.initialArtworkId;
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 360) {
      unawaited(
        ref.read(studentArtworksControllerProvider.notifier).loadMore(),
      );
    }
  }

  Future<void> _upload() async {
    final created = await showArtworkUploadDialog(context);
    if (created == true && mounted) {
      AppToast.showSuccess(context, '上传成功，等待老师点评');
    }
  }

  void _openDetail(String id) => setState(() => _detailId = id);

  void _closeDetail() => setState(() => _detailId = null);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(studentArtworksControllerProvider);
    final controller = ref.read(studentArtworksControllerProvider.notifier);
    ref.listen<StudentArtworksState>(studentArtworksControllerProvider, (
      previous,
      next,
    ) {
      final message = next.errorMessage;
      if (message.isEmpty || message == previous?.errorMessage) {
        return;
      }
      AppToast.showError(context, message);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (controller.mounted) {
          controller.clearError();
        }
      });
    });

    final detailId = _detailId;
    return PopScope(
      canPop: detailId == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _detailId != null) {
          _closeDetail();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: detailId != null,
            child: TickerMode(
              enabled: detailId == null,
              child: _buildList(state, controller),
            ),
          ),
          if (detailId != null)
            StudentArtworkDetailView(
              key: ValueKey(detailId),
              artworkId: detailId,
              onBack: _closeDetail,
              onOpenArtwork: _openDetail,
            ),
        ],
      ),
    );
  }

  Widget _buildList(
    StudentArtworksState state,
    StudentArtworksController controller,
  ) {
    final stats = state.stats;
    return AppRefreshIndicator(
      onRefresh: controller.refresh,
      child: AppPageBody(
        controller: _scrollController,
        builder: (context, wide) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTitleBar(
              title: '作品档案',
              actions: [
                AppPlainButton(
                  label: '优秀作品墙',
                  onTap: () => Navigator.of(
                    context,
                  ).pushNamed(RoutePaths.excellentArtworks),
                ),
                const SizedBox(width: AppSpace.s8),
                AppButton(
                  label: '上传作品',
                  icon: Icons.add_photo_alternate_outlined,
                  onTap: _upload,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            AppViewTabs<ArtworkStatusFilter>(
              items: [
                for (final filter in ArtworkStatusFilter.values)
                  AppViewTab(
                    value: filter,
                    label: filter.label,
                    count: !state.loaded
                        ? null
                        : switch (filter) {
                            ArtworkStatusFilter.all => stats.total,
                            ArtworkStatusFilter.pending => stats.pending,
                            ArtworkStatusFilter.reviewed => stats.reviewed,
                          },
                  ),
              ],
              value: state.filter,
              onChanged: (f) => unawaited(
                controller.setFilter(f, revisedOnly: state.revisedOnly),
              ),
            ),
            const SizedBox(height: AppSpace.s24),
            ArtworkColumns(
              wide: wide,
              sideFirstWhenStacked: true,
              main: _buildWorks(state, controller, wide),
              side: state.loaded
                  ? _InsightsSide(
                      insights: state.insights,
                      showSuggestions: _showSuggestions,
                      onToggleSuggestions: () =>
                          setState(() => _showSuggestions = !_showSuggestions),
                    )
                  : const AppSkeletonText(lines: 4, lineHeight: 20),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorks(
    StudentArtworksState state,
    StudentArtworksController controller,
    bool wide,
  ) {
    final gap = AppPageBody.tileGap(wide);
    const columns = 3;
    final revisedTabs = AppViewTabs<bool>(
      dense: true,
      items: const [
        AppViewTab(value: false, label: '所有作品'),
        AppViewTab(value: true, label: '有改画'),
      ],
      value: state.revisedOnly,
      onChanged: (revised) =>
          unawaited(controller.setFilter(state.filter, revisedOnly: revised)),
    );

    if (state.items.isEmpty) {
      if (!state.loaded || state.loadingList) {
        return AppTileGrid(
          columns: columns,
          gap: gap,
          children: [
            for (var i = 0; i < columns; i++)
              const AspectRatio(
                aspectRatio: 1,
                child: AppSkeleton(height: double.infinity, radius: 6),
              ),
          ],
        );
      }
      if (state.listFailed) {
        return Padding(
          padding: const EdgeInsets.only(top: 40),
          child: AppErrorState(
            title: '作品加载失败',
            description: '请检查网络后重试',
            onRetry: controller.refresh,
          ),
        );
      }
      final canUpload =
          state.filter != ArtworkStatusFilter.reviewed && !state.revisedOnly;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.revisedOnly)
            Align(alignment: Alignment.centerRight, child: revisedTabs),
          Padding(
            padding: const EdgeInsets.only(top: 40, bottom: 24),
            child: AppEmptyState(
              icon: Icons.photo_library_outlined,
              title: state.revisedOnly
                  ? '还没有改画重交的作品'
                  : switch (state.filter) {
                      ArtworkStatusFilter.all => '还没有作品',
                      ArtworkStatusFilter.pending => '没有待点评的作品',
                      ArtworkStatusFilter.reviewed => '还没有完成点评的作品',
                    },
              description: state.revisedOnly
                  ? '老师点评后，在作品详情里点「改画重交」，新版本会出现在这里'
                  : switch (state.filter) {
                      ArtworkStatusFilter.all => '把日常作品拍照上传，老师会逐一点评',
                      ArtworkStatusFilter.pending => '上传的作品在老师点评完成前会出现在这里',
                      ArtworkStatusFilter.reviewed => '全部老师点评完成后，作品会出现在这里',
                    },
              actionLabel: canUpload ? '上传作品' : null,
              onAction: canUpload ? _upload : null,
            ),
          ),
        ],
      );
    }

    final groups = ArtworkRules.groupByMonth(
      state.items,
      (item) => item.drawingDate,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, (month, works)) in groups.indexed) ...[
          if (index > 0) const SizedBox(height: AppSpace.s32),
          AppSectionTitle(
            title: ArtworkRules.monthLabel(month),
            note: '${works.length} 件',
            trailing: index == 0 ? revisedTabs : null,
          ),
          const SizedBox(height: AppSpace.s12),
          AppTileGrid(
            columns: columns,
            gap: gap,
            children: [
              for (final item in works)
                AppImageTile(
                  image: ArtworkThumb(url: item.coverUrl),
                  title: item.title,
                  meta: ArtworkCaption.forStudent(item),
                  onTap: () => _openDetail(item.id),
                ),
            ],
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        if (state.loadingMore)
          const Center(child: AppLoadingIndicator(size: 30))
        else if (!state.hasMore)
          Text('已显示全部 ${state.items.length} 件', style: AppText.caption12),
      ],
    );
  }
}

/// 点评小结：只统计全部老师点评完成的日常作品；问题与亮点分开列。
class _InsightsSide extends StatelessWidget {
  const _InsightsSide({
    required this.insights,
    required this.showSuggestions,
    required this.onToggleSuggestions,
  });

  final ArtworkInsights insights;
  final bool showSuggestions;
  final VoidCallback onToggleSuggestions;

  @override
  Widget build(BuildContext context) {
    final problems = [
      for (final tag in insights.topTags)
        if (!ArtworkRules.isHighlightTag(tag.color, positive: tag.positive))
          tag,
    ];
    final highlights = [
      for (final tag in insights.topTags)
        if (ArtworkRules.isHighlightTag(tag.color, positive: tag.positive)) tag,
    ];
    final hasData = insights.reviewedCount > 0;
    final average = insights.averageScore;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '点评小结'),
        Text(
          hasData
              ? '基于 ${insights.reviewedCount} 件已点评的日常作品'
              : '老师点评后，这里会汇总你常出现的问题和做得好的地方，并推荐对应的范画、教程与工具',
          style: AppText.caption12,
        ),
        if (hasData) ...[
          const SizedBox(height: AppSpace.s8),
          if (average != null) ...[
            const AppRule(),
            AppStatRow(
              label: '平均分',
              value: ArtworkRules.displayScore(average),
              unit: '分',
            ),
          ],
          if (insights.bestSubject.isNotEmpty) ...[
            const AppRule(),
            ArtworkSideRow(label: '得分最高科目', value: insights.bestSubject),
          ],
          if (insights.weakestSubject.isNotEmpty) ...[
            const AppRule(),
            ArtworkSideRow(label: '有待加强', value: insights.weakestSubject),
          ],
          if (problems.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s24),
            const AppSectionTitle(title: '高频问题', note: '出现次数'),
            const SizedBox(height: AppSpace.s4),
            for (final tag in problems)
              ArtworkSideRow(
                label: tag.name,
                value: '${tag.count} 次',
                tooltip: tag.explanation,
              ),
          ],
          if (highlights.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s24),
            const AppSectionTitle(title: '做得好的地方'),
            const SizedBox(height: AppSpace.s4),
            for (final tag in highlights)
              ArtworkSideRow(
                label: tag.name,
                value: '${tag.count} 次',
                tooltip: tag.explanation,
              ),
          ],
          if (insights.suggestions.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s12),
            Transform.translate(
              offset: const Offset(-AppSpace.s12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AppPlainButton(
                  label: showSuggestions ? '收起练习建议' : '查看练习建议',
                  icon: showSuggestions
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  onTap: onToggleSuggestions,
                ),
              ),
            ),
            if (showSuggestions)
              for (final suggestion in insights.suggestions) ...[
                const AppRule(),
                _SuggestionRow(suggestion: suggestion),
              ],
          ],
        ],
      ],
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.suggestion});

  final ArtworkSuggestion suggestion;

  void _open(BuildContext context, String route, Map<String, dynamic> args) {
    Navigator.of(context).pushNamed(route, arguments: args);
  }

  @override
  Widget build(BuildContext context) {
    final s = suggestion;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.tag, style: AppText.body14Strong),
          const SizedBox(height: 2),
          Text(s.text, style: AppText.body13),
          Transform.translate(
            offset: const Offset(-AppSpace.s12, 0),
            child: Wrap(
              children: [
                AppPlainButton(
                  label: '看范画',
                  onTap: () =>
                      _open(context, RoutePaths.gallery, <String, dynamic>{
                        'subject': s.gallerySubject,
                        'keyword': s.galleryKeyword,
                      }),
                ),
                AppPlainButton(
                  label: '看教程',
                  onTap: () => _open(
                    context,
                    RoutePaths.videoTutorial,
                    <String, dynamic>{'keyword': s.galleryKeyword},
                  ),
                ),
                if (s.tool.isNotEmpty)
                  AppPlainButton(
                    label: s.tool,
                    onTap: () => _open(
                      context,
                      RoutePaths.artToolbox,
                      <String, dynamic>{'tool': s.tool},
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
