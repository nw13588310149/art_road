import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/art/art_subject.dart';
import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../../shell/ui/shell_layout.dart';
import '../../teaching_overview/data/teaching_overview_repository.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/excellent_artworks_controller.dart';
import '../state/lead_reviews_controller.dart';
import '../state/teacher_artworks_controller.dart';
import 'artwork_review_workspace.dart';
import 'artwork_tag_manager_dialog.dart';
import 'widgets/artwork_data_hero.dart';
import 'widgets/artwork_page_parts.dart';
import 'widgets/artwork_review_settings_dialog.dart';
import 'widgets/artwork_widgets.dart';

/// 教职「作品点评」/ 校长「全部作品」，下面白卡片里是队列，一行一份，点开进入点评工作台。
///
/// - 老师、组长有下一件要做的事，保留渐变头图：已点评比例环 + 「开始点评」焦点卡，
///   点评标签是头图里的玻璃胶囊；数字卡是待点评、已超时、复核池（组长）和优秀作品。
/// - 校长、教务只看不点评，没有头图：页头「全部作品」右侧是点评设置和优秀作品墙，
///   数字卡是待点评、已超时（校长点开作品点评链，只看超时的）和已点评比例。
///
/// 点评工作台铺白色底板，保持画布页原样。
class TeacherArtworksView extends ConsumerStatefulWidget {
  const TeacherArtworksView({
    this.initialArtworkId,
    this.startReview = false,
    super.key,
  });

  final String? initialArtworkId;
  final bool startReview;

  @override
  ConsumerState<TeacherArtworksView> createState() =>
      _TeacherArtworksViewState();
}

class _TeacherArtworksViewState extends ConsumerState<TeacherArtworksView> {
  static const _filters = <ArtworkStatusFilter>[
    ArtworkStatusFilter.pending,
    ArtworkStatusFilter.reviewed,
    ArtworkStatusFilter.all,
  ];

  static const _campuses = <String>['城东', '城西', '安宁'];

  final _scrollController = ScrollController();
  final _search = TextEditingController();
  Timer? _searchDebounce;
  String? _detailId;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _detailId = widget.initialArtworkId;
    _scrollController.addListener(_handleScroll);
    if (_detailId == null && widget.startReview) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_startReview());
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  TeacherArtworksController get _controller =>
      ref.read(teacherArtworksControllerProvider.notifier);

  void _handleScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 360) {
      unawaited(_controller.loadMore());
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        unawaited(_controller.setKeyword(value));
      }
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _search.clear();
    unawaited(_controller.setKeyword(''));
  }

  Future<void> _startReview() async {
    if (_starting) {
      return;
    }
    setState(() => _starting = true);
    final result = await _controller.firstPendingId();
    if (!mounted) {
      return;
    }
    setState(() => _starting = false);
    if (result.error.isNotEmpty) {
      AppToast.showError(context, result.error);
      return;
    }
    final id = result.id;
    if (id == null) {
      AppToast.showInfo(context, '暂无待点评的作品');
      return;
    }
    setState(() => _detailId = id);
  }

  void _openDetail(String id) => setState(() => _detailId = id);

  void _closeDetail() {
    setState(() => _detailId = null);
    unawaited(_controller.refresh());
  }

  Future<void> _pickCampus(BuildContext anchor, String current) async {
    final picked = await showAppMenu<String>(
      context: anchor,
      width: 132,
      selected: current,
      items: [
        const AppMenuItem(value: '', label: '全部校区'),
        for (final campus in _campuses)
          AppMenuItem(value: campus, label: '$campus校区'),
      ],
    );
    if (picked != null && mounted) {
      unawaited(_controller.setScope(campus: picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(teacherArtworksControllerProvider);
    final controller = _controller;
    ref.listen<TeacherArtworksState>(teacherArtworksControllerProvider, (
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
    // 点评工作台自己处理返回（可能有未保存的点评）。
    return PopScope(
      canPop: detailId == null,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: detailId != null,
            child: TickerMode(
              enabled: detailId == null,
              child: _buildList(state),
            ),
          ),
          if (detailId != null)
            ShellPageSurface(
              clipBehavior: Clip.antiAlias,
              child: ArtworkReviewWorkspace(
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

  String _summaryLine(ArtworkStats stats) {
    if (stats.total == 0) return '还没有分配给你的作品。';
    if (stats.pending == 0) return '共 ${stats.total} 份作品，都已点评。';
    if (stats.overdue > 0) {
      return '你还有 ${stats.pending} 份待点评，其中 ${stats.overdue} 份已超过约定时间。';
    }
    return '你还有 ${stats.pending} 份待点评，都在约定时间内。';
  }

  void _openOverdueChain() {
    Navigator.of(context).pushNamed(
      RoutePaths.teachingOverview,
      arguments: (
        report: TeachingReport.reviewChain,
        campus: '',
        parameter: 'filter=overdue',
      ),
    );
  }

  Widget _focus(ArtworkStats stats) {
    if (stats.pending == 0) {
      return AppDataFocusCard(
        empty: true,
        icon: Icons.check_rounded,
        tint: AppDataTint.teal,
        title: '待点评都处理完了',
        reason: stats.total == 0 ? '学生提交作品后会出现在这里' : '新提交的作品会出现在「待点评」',
      );
    }
    final urgent = stats.overdue > 0;
    return AppDataFocusCard(
      tag: urgent ? '超时 ${stats.overdue} 份' : '下一步',
      urgent: urgent,
      icon: Icons.rate_review_outlined,
      tint: urgent ? AppDataTint.amber : AppDataTint.purple,
      title: urgent ? '先点评超时的作品' : '按提交先后逐份点评',
      reason: '点评完一份自动打开下一份',
      primaryLabel: _starting ? '正在打开' : '开始点评',
      onPrimary: _starting ? null : () => unawaited(_startReview()),
    );
  }

  /// 校长、教务的数字卡：有超时作品时，校长点「已超时」打开作品点评链并只看超时的。
  List<AppDataTile> _schoolTiles(
    ArtworkStats stats, {
    required bool canReport,
  }) {
    final reviewedRatio = stats.total <= 0
        ? null
        : (stats.reviewed / stats.total).clamp(0.0, 1.0).toDouble();
    final toChain = stats.overdue > 0 && canReport;
    void show(ArtworkStatusFilter filter) =>
        unawaited(_controller.setFilter(filter));
    return [
      AppDataTile(
        label: '待点评',
        value: '${stats.pending}',
        unit: '份',
        caption: stats.pending == 0 ? '暂无待点评' : '按提交先后排列',
        icon: Icons.rate_review_outlined,
        tint: AppDataTint.purple,
        onTap: () => show(ArtworkStatusFilter.pending),
      ),
      AppDataTile(
        label: '已超时',
        value: '${stats.overdue}',
        unit: '份',
        caption: stats.overdue == 0
            ? '都在约定时间内'
            : toChain
            ? '在点评链里看是哪几位老师'
            : '超过约定的点评时间',
        icon: Icons.schedule_rounded,
        tint: AppDataTint.amber,
        onTap: stats.overdue == 0
            ? null
            : toChain
            ? _openOverdueChain
            : () => show(ArtworkStatusFilter.pending),
      ),
      AppDataTile(
        label: '已点评',
        value: reviewedRatio == null ? '—' : '${(reviewedRatio * 100).round()}',
        unit: reviewedRatio == null ? '' : '%',
        caption: stats.total == 0 ? '还没有学生提交作品' : '共 ${stats.total} 份作品',
        icon: Icons.task_alt_rounded,
        tint: AppDataTint.teal,
        ratio: reviewedRatio,
        onTap: () => show(ArtworkStatusFilter.reviewed),
      ),
    ];
  }

  List<AppDataTile> _tiles(
    ArtworkStats stats, {
    required int? leadPending,
    required bool leader,
    required ExcellentArtworksState excellent,
  }) {
    void showPending() =>
        unawaited(_controller.setFilter(ArtworkStatusFilter.pending));
    final excellentCount = excellent.loading
        ? '—'
        : '${excellent.items.length}${excellent.hasMore ? '+' : ''}';
    return [
      AppDataTile(
        label: '待点评',
        value: '${stats.pending}',
        unit: '份',
        caption: stats.pending == 0 ? '暂无待点评' : '按提交先后排列',
        icon: Icons.rate_review_outlined,
        tint: AppDataTint.purple,
        onTap: showPending,
      ),
      AppDataTile(
        label: '已超时',
        value: '${stats.overdue}',
        unit: '份',
        caption: stats.overdue > 0 ? '超过约定的点评时间' : '都在约定时间内',
        icon: Icons.schedule_rounded,
        tint: AppDataTint.amber,
        onTap: showPending,
      ),
      if (leader)
        AppDataTile(
          label: '复核池',
          value: leadPending == null ? '—' : '$leadPending',
          unit: leadPending == null ? '' : '份',
          caption: '等你复核的作品',
          icon: Icons.fact_check_outlined,
          tint: AppDataTint.teal,
          onTap: () => Navigator.of(context).pushNamed(RoutePaths.leadReviews),
        ),
      AppDataTile(
        label: '优秀作品',
        value: excellentCount,
        unit: excellent.loading ? '' : '幅',
        caption: '校长推优的全校作品',
        icon: Icons.star_outline_rounded,
        tint: AppDataTint.pink,
        onTap: () =>
            Navigator.of(context).pushNamed(RoutePaths.excellentArtworks),
      ),
    ];
  }

  Widget _buildList(TeacherArtworksState state) {
    final user = ref.watch(shellControllerProvider.select((s) => s.user));
    final isLeader = user.isGroupLeader;
    final isPrincipal = user.role == 'principal' || user.role == 'admin';
    final leadPending = isLeader
        ? ref.watch(
            leadReviewsControllerProvider.select(
              (s) => s.loaded ? s.stats.pending : null,
            ),
          )
        : null;
    final stats = state.stats;
    return ArtworkDataScroll(
      controller: _scrollController,
      onRefresh: _controller.refresh,
      children: [
        if (isPrincipal)
          ..._schoolTop(state, canReport: user.role == 'principal')
        else
          ..._reviewerTop(state, leader: isLeader, leadPending: leadPending),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ArtworkListHeader(
                tabs: AppViewTabs<ArtworkStatusFilter>(
                  dense: true,
                  items: [
                    for (final filter in _filters)
                      AppViewTab(
                        value: filter,
                        label: filter.label,
                        count: !state.loaded
                            ? null
                            : switch (filter) {
                                ArtworkStatusFilter.pending => stats.pending,
                                ArtworkStatusFilter.reviewed => stats.reviewed,
                                ArtworkStatusFilter.all => stats.total,
                              },
                      ),
                  ],
                  value: state.filter,
                  onChanged: (f) => unawaited(_controller.setFilter(f)),
                ),
                search: AppSearchField(
                  controller: _search,
                  hint: '搜索学生、校区或作品',
                  size: AppControlSize.sm,
                  onChanged: _onSearchChanged,
                  onCleared: _clearSearch,
                  onSubmitted: (value) {
                    _searchDebounce?.cancel();
                    unawaited(_controller.setKeyword(value));
                  },
                ),
              ),
              if (isPrincipal) ...[
                const SizedBox(height: AppSpace.s12),
                Row(
                  children: [
                    Expanded(
                      child: AppFilterBar<String>(
                        items: [
                          const AppFilterItem(value: '', label: '全部科目'),
                          for (final subject in ArtSubject.values)
                            AppFilterItem(
                              value: subject.label,
                              label: subject.label,
                            ),
                        ],
                        value: state.subject,
                        onChanged: (value) =>
                            unawaited(_controller.setScope(subject: value)),
                      ),
                    ),
                    Builder(
                      builder: (anchor) => Transform.translate(
                        offset: const Offset(AppSpace.s12, 0),
                        child: AppPlainButton(
                          label: state.campus.isEmpty
                              ? '全部校区'
                              : '${state.campus}校区',
                          icon: Icons.location_city_outlined,
                          semanticLabel:
                              '选择校区，当前${state.campus.isEmpty ? '全部校区' : '${state.campus}校区'}',
                          onTap: () => _pickCampus(anchor, state.campus),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpace.s8),
              _buildQueue(state),
            ],
          ),
        ),
      ],
    );
  }

  /// 校长、教务：普通页头加数字卡。
  List<Widget> _schoolTop(
    TeacherArtworksState state, {
    required bool canReport,
  }) {
    return [
      AppTitleBar(
        title: '全部作品',
        actions: [
          // 文字钮自带左右留白，整组右移 12，让最后一个字贴着内容右边线。
          Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppPlainButton(
                  label: '点评设置',
                  icon: Icons.tune_rounded,
                  onTap: () async {
                    await showReviewSettings(context);
                    if (mounted) await _controller.refresh();
                  },
                ),
                AppPlainButton(
                  label: '优秀作品墙',
                  icon: Icons.star_outline_rounded,
                  onTap: () => Navigator.of(
                    context,
                  ).pushNamed(RoutePaths.excellentArtworks),
                ),
              ],
            ),
          ),
        ],
      ),
      if (!state.loaded)
        const ArtworkDataSkeleton(tiles: 3, hero: false)
      else
        AppDataTiles(items: _schoolTiles(state.stats, canReport: canReport)),
    ];
  }

  /// 老师、组长：渐变头图（环 + 「开始点评」）加数字卡。
  List<Widget> _reviewerTop(
    TeacherArtworksState state, {
    required bool leader,
    required int? leadPending,
  }) {
    final excellent = ref.watch(excellentArtworksControllerProvider(''));
    if (!state.loaded) return const [ArtworkDataSkeleton()];
    final stats = state.stats;
    return [
      ArtworkDataHero(
        title: '作品点评',
        line: _summaryLine(stats),
        pills: [
          ArtworkHeroLink(
            icon: Icons.sell_outlined,
            label: '点评标签',
            onTap: () => showArtworkTagManager(context),
          ),
          AppDataGlassIconButton(
            icon: Icons.refresh_rounded,
            label: '刷新作品',
            enabled: !state.loadingList,
            onTap: () => unawaited(_controller.refresh()),
          ),
        ],
        ring: (narrow) => artworkPercentRing(
          narrow: narrow,
          caption: '已点评',
          part: stats.reviewed,
          total: stats.total,
          semanticLabel: '已点评 ${stats.reviewed} 份，共 ${stats.total} 份',
        ),
        focus: (_) => _focus(stats),
      ),
      AppDataTiles(
        items: _tiles(
          stats,
          leadPending: leadPending,
          leader: leader,
          excellent: excellent,
        ),
      ),
    ];
  }

  Widget _buildQueue(TeacherArtworksState state) {
    if (state.items.isEmpty) {
      if (!state.loaded || state.loadingList) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < 4; i++) ...[
              const AppRule(),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpace.s12),
                child: Row(
                  children: [
                    AppSkeleton(width: 72, height: 72, radius: 6),
                    SizedBox(width: AppSpace.s16),
                    Expanded(child: AppSkeletonText(lines: 3)),
                  ],
                ),
              ),
            ],
          ],
        );
      }
      if (state.listFailed) {
        return Padding(
          padding: const EdgeInsets.only(top: 48),
          child: AppErrorState(
            title: '作品加载失败',
            description: '请检查网络后重试',
            onRetry: _controller.refresh,
          ),
        );
      }
      final searching = state.keyword.isNotEmpty;
      return Padding(
        padding: const EdgeInsets.only(top: 40, bottom: 24),
        child: AppEmptyState(
          icon: Icons.rate_review_outlined,
          title: searching
              ? '没有找到与「${state.keyword}」相关的作品'
              : switch (state.filter) {
                  ArtworkStatusFilter.pending => '暂无待点评作品',
                  ArtworkStatusFilter.reviewed => '还没有点评过的作品',
                  ArtworkStatusFilter.all => '暂时没有分配给你的作品',
                },
          description: searching ? '换个学生姓名、校区或作品名称试试' : '学生提交作品后会出现在这里',
          actionLabel: searching ? '清除搜索' : null,
          onAction: searching ? _clearSearch : null,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in state.items) ...[
          const AppRule(),
          _QueueRow(
            item: item,
            showStatus: state.filter != ArtworkStatusFilter.pending,
            onTap: () => _openDetail(item.id),
          ),
        ],
        const AppRule(),
        const SizedBox(height: AppSpace.s16),
        if (state.loadingMore)
          const Center(child: AppLoadingIndicator(size: 30))
        else if (!state.hasMore)
          Text('已显示全部 ${state.items.length} 份', style: AppText.caption12),
      ],
    );
  }
}

/// 队列里的一份作品：缩略图、学生（这一行的名字）、作品名，右边是结果。
///
/// 已经筛到「待点评」时行里不再写「待点评」。
class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.item,
    required this.showStatus,
    required this.onTap,
  });

  final ArtworkSummary item;
  final bool showStatus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final score = item.finalScore;
    final Widget? result = !item.myReviewed
        ? (showStatus ? Text('待点评', style: AppText.caption12) : null)
        : (score != null
              ? ArtworkScore(score: score, maxScore: item.maxScore, size: 16)
              : Text(
                  item.reviewed ? '已点评' : '待责任老师点评',
                  style: AppText.caption12,
                ));
    final where = <String>[
      item.subject.isEmpty ? '作品' : item.subject,
      if (item.createTime.isNotEmpty)
        '提交于 ${ArtworkRules.shortTime(item.createTime)}',
      ...ArtworkCaption.extras(item),
    ].join(' · ');
    return AppPressable(
      onTap: onTap,
      semanticLabel: '${item.studentName}，${item.title}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        child: Row(
          children: [
            ArtworkThumb(url: item.coverUrl, size: 72),
            const SizedBox(width: AppSpace.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: item.studentName,
                          style: AppText.body14Strong,
                        ),
                        if (item.organizationName.isNotEmpty)
                          TextSpan(
                            text: '  ${item.organizationName}',
                            style: AppText.caption12,
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body14,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    where,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption12,
                  ),
                ],
              ),
            ),
            if (result != null) ...[
              const SizedBox(width: AppSpace.s16),
              result,
            ],
            const SizedBox(width: AppSpace.s8),
            const ArtworkRowChevron(),
          ],
        ),
      ),
    );
  }
}
