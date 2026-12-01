import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../../shell/ui/shell_layout.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/student_artworks_controller.dart';
import 'artwork_upload_dialog.dart';
import 'student_artwork_detail_view.dart';
import 'widgets/artwork_data_hero.dart';
import 'widgets/artwork_page_parts.dart';

/// 学生「作品档案」：数据页版式。渐变头图（已点评比例环 + 「上传作品」焦点卡）、
/// 四张数字卡，左卡是按点评状态分页签、按月分组的作品，右卡是点评小结。
/// 作品详情铺白色底板，保持画布页原样。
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
            ShellPageSurface(
              clipBehavior: Clip.antiAlias,
              child: StudentArtworkDetailView(
                key: ValueKey(detailId),
                artworkId: detailId,
                onBack: _closeDetail,
                onOpenArtwork: _openDetail,
              ),
            ),
        ],
      ),
    );
  }

  void _setFilter(ArtworkStatusFilter filter) {
    final state = ref.read(studentArtworksControllerProvider);
    unawaited(
      ref
          .read(studentArtworksControllerProvider.notifier)
          .setFilter(filter, revisedOnly: state.revisedOnly),
    );
  }

  String _summaryLine(ArtworkStats stats) {
    if (stats.total == 0) return '还没有上传作品，拍照上传后老师会逐一点评。';
    if (stats.pending == 0) return '共 ${stats.total} 件作品，都已完成点评。';
    return '共 ${stats.total} 件作品，${stats.pending} 件在等老师点评。';
  }

  List<AppDataTile> _tiles(StudentArtworksState state) {
    final stats = state.stats;
    final insights = state.insights;
    final average = insights.averageScore;
    return [
      AppDataTile(
        label: '全部作品',
        value: '${stats.total}',
        unit: '件',
        caption: insights.recentSubmitCount > 0
            ? '近 7 天交了 ${insights.recentSubmitCount} 件'
            : '近 7 天还没有提交',
        icon: Icons.photo_library_outlined,
        tint: AppDataTint.purple,
        onTap: () => _setFilter(ArtworkStatusFilter.all),
      ),
      AppDataTile(
        label: '待点评',
        value: '${stats.pending}',
        unit: '件',
        caption: stats.pending > 0 ? '老师点评后会通知你' : '没有在等的作品',
        icon: Icons.hourglass_empty_rounded,
        tint: AppDataTint.amber,
        onTap: () => _setFilter(ArtworkStatusFilter.pending),
      ),
      AppDataTile(
        label: '平均分',
        value: average == null ? '—' : ArtworkRules.displayScore(average),
        unit: average == null ? '' : '分',
        caption: insights.reviewedCount > 0
            ? '${insights.reviewedCount} 件已点评的日常作品'
            : '点评后计算',
        icon: Icons.insights_outlined,
        tint: AppDataTint.teal,
        onTap: () => _setFilter(ArtworkStatusFilter.reviewed),
      ),
      AppDataTile(
        label: '连续练习',
        value: '${insights.streakDays}',
        unit: '天',
        caption: insights.streakDays > 0 ? '每个在校日都交了作品' : '今天交一件就开始计',
        icon: Icons.local_fire_department_outlined,
        tint: AppDataTint.pink,
      ),
    ];
  }

  Widget _hero(StudentArtworksState state, StudentArtworksController c) {
    final stats = state.stats;
    return ArtworkDataHero(
      title: '作品档案',
      line: _summaryLine(stats),
      pills: [
        ArtworkHeroLink(
          icon: Icons.star_outline_rounded,
          label: '优秀作品墙',
          onTap: () =>
              Navigator.of(context).pushNamed(RoutePaths.excellentArtworks),
        ),
        AppDataGlassIconButton(
          icon: Icons.refresh_rounded,
          label: '刷新作品',
          enabled: !state.loading,
          onTap: () => unawaited(c.refresh()),
        ),
      ],
      ring: (narrow) => artworkPercentRing(
        narrow: narrow,
        caption: '已点评',
        part: stats.reviewed,
        total: stats.total,
        semanticLabel: '已点评 ${stats.reviewed} 件，共 ${stats.total} 件',
      ),
      focus: (_) => AppDataFocusCard(
        tag: '下一步',
        icon: Icons.add_photo_alternate_outlined,
        tint: AppDataTint.purple,
        title: '交今天的练习',
        reason: '拍照上传，老师会逐一点评',
        primaryLabel: '上传作品',
        onPrimary: _upload,
      ),
    );
  }

  Widget _buildList(
    StudentArtworksState state,
    StudentArtworksController controller,
  ) {
    return ArtworkDataScroll(
      controller: _scrollController,
      onRefresh: controller.refresh,
      children: [
        if (!state.loaded)
          const ArtworkDataSkeleton()
        else ...[
          _hero(state, controller),
          AppDataTiles(items: _tiles(state)),
        ],
        ArtworkCardColumns(
          sideFirstWhenStacked: true,
          main: _buildWorks(state, controller),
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
    );
  }

  Widget _buildWorks(
    StudentArtworksState state,
    StudentArtworksController controller,
  ) {
    final stats = state.stats;
    const gap = AppSpace.s16;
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
    final header = Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: AppViewTabs<ArtworkStatusFilter>(
              dense: true,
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
              onChanged: _setFilter,
            ),
          ),
        ),
        const SizedBox(width: AppSpace.s12),
        revisedTabs,
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: AppSpace.s16),
        _buildWorkBody(state, controller, gap: gap, columns: columns),
      ],
    );
  }

  Widget _buildWorkBody(
    StudentArtworksState state,
    StudentArtworksController controller, {
    required double gap,
    required int columns,
  }) {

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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 24, bottom: 24),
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
          if (index > 0) const SizedBox(height: AppSpace.s24),
          AppSectionTitle(
            title: ArtworkRules.monthLabel(month),
            note: '${works.length} 件',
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
