import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/excellent_artworks_controller.dart';
import 'widgets/artwork_data_hero.dart';
import 'widgets/artwork_page_parts.dart';

/// 优秀作品墙：校长推优的全校优秀作品，按科目筛选，点开看只读的作品详情。
///
/// 数据页版式：渐变头图（均分环 + 最新推优焦点卡）、四张数字卡，作品墙在白卡片里。
/// 头图和数字卡只统计当前科目下已经取到的作品。
class ExcellentArtworksPage extends ConsumerStatefulWidget {
  const ExcellentArtworksPage({super.key});

  @override
  ConsumerState<ExcellentArtworksPage> createState() =>
      _ExcellentArtworksPageState();
}

class _ExcellentArtworksPageState extends ConsumerState<ExcellentArtworksPage> {
  final _scrollController = ScrollController();
  String _campusId = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    _campusId = args is Map ? args['campusId']?.toString() ?? '' : '';
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(() {
      if (_scrollController.hasClients &&
          _scrollController.position.extentAfter < 360) {
        unawaited(
          ref
              .read(excellentArtworksControllerProvider(_campusId).notifier)
              .loadMore(),
        );
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _open(ArtworkSummary item) {
    Navigator.of(context).pushNamed(
      RoutePaths.artworks,
      arguments: <String, dynamic>{'artworkId': item.id, 'readOnly': true},
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = excellentArtworksControllerProvider(_campusId);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final ready = !(state.loading && state.items.isEmpty);
    return ArtworkDataScroll(
      controller: _scrollController,
      onRefresh: controller.refresh,
      children: [
        if (!ready)
          const ArtworkDataSkeleton()
        else ...[
          _hero(state, controller, canPop: canPop),
          AppDataTiles(items: _tiles(state)),
        ],
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppFilterBar<String>(
                items: [
                  for (final subject in const ['', '素描', '色彩', '速写'])
                    AppFilterItem(
                      value: subject,
                      label: subject.isEmpty ? '全部' : subject,
                    ),
                ],
                value: state.subject,
                onChanged: (subject) =>
                    unawaited(controller.setSubject(subject)),
              ),
              const SizedBox(height: AppSpace.s16),
              LayoutBuilder(
                builder: (context, box) =>
                    _buildWall(state, controller, wide: box.maxWidth >= 720),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _hero(
    ExcellentArtworksState state,
    ExcellentArtworksController controller, {
    required bool canPop,
  }) {
    final items = state.items;
    final scored = [
      for (final item in items)
        if (item.finalScore != null) item.finalScore!,
    ];
    final average = scored.isEmpty
        ? null
        : scored.reduce((a, b) => a + b) / scored.length;
    final full = items.isEmpty ? 100 : items.first.maxScore;
    final subject = state.subject.isEmpty ? '' : state.subject;
    final latest = items.firstOrNull;
    return ArtworkDataHero(
      title: '优秀作品墙',
      line: items.isEmpty
          ? '校长推优后，作品会出现在这里。'
          : '校长推优的$subject作品，点开看原作和老师的点评。',
      pills: [
        if (canPop)
          AppDataGlassIconButton(
            icon: Icons.arrow_back_rounded,
            label: '返回',
            onTap: () => Navigator.of(context).maybePop(),
          ),
        const AppDataHeroPill(
          icon: Icons.star_outline_rounded,
          label: '全校推优',
        ),
        AppDataGlassIconButton(
          icon: Icons.refresh_rounded,
          label: '刷新优秀作品',
          enabled: !state.loading,
          onTap: () => unawaited(controller.refresh()),
        ),
      ],
      ring: (narrow) => AppDataHeroRing(
        caption: '均分',
        primary: average == null ? '—' : ArtworkRules.displayScore(average),
        secondary: average == null ? '' : ' / ${ArtworkRules.displayScore(full)}',
        ratio: average == null || full <= 0
            ? 0
            : (average / full).clamp(0.0, 1.0).toDouble(),
        size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
        semanticLabel: average == null
            ? '暂无评分'
            : '优秀作品均分 ${ArtworkRules.displayScore(average)}，满分 ${ArtworkRules.displayScore(full)}',
      ),
      focus: (_) => latest == null
          ? const AppDataFocusCard(
              empty: true,
              icon: Icons.star_outline_rounded,
              tint: AppDataTint.amber,
              title: '还没有优秀作品',
              reason: '校长在作品详情里推优后显示',
            )
          : AppDataFocusCard(
              tag: '最新推优',
              icon: Icons.star_outline_rounded,
              tint: AppDataTint.amber,
              title: latest.title,
              reason: <String>[
                latest.studentName,
                latest.className,
              ].where((part) => part.isNotEmpty).join(' · '),
              primaryLabel: '看这幅作品',
              onPrimary: () => _open(latest),
            ),
    );
  }

  List<AppDataTile> _tiles(ExcellentArtworksState state) {
    final items = state.items;
    final more = state.hasMore ? '+' : '';
    ArtworkSummary? top;
    for (final item in items) {
      final score = item.finalScore;
      if (score == null) continue;
      if (top == null || score > (top.finalScore ?? 0)) top = item;
    }
    final students = <String, int>{};
    for (final item in items) {
      if (item.studentName.isEmpty) continue;
      students[item.studentName] = (students[item.studentName] ?? 0) + 1;
    }
    final classes = {
      for (final item in items)
        if (item.className.isNotEmpty) item.className,
    };
    final frequent = students.entries.fold<MapEntry<String, int>?>(
      null,
      (best, entry) => best == null || entry.value > best.value ? entry : best,
    );
    final scope = state.subject.isEmpty ? '全部科目' : state.subject;
    return [
      AppDataTile(
        label: '推优作品',
        value: '${items.length}$more',
        unit: '幅',
        caption: scope,
        icon: Icons.photo_library_outlined,
        tint: AppDataTint.purple,
      ),
      AppDataTile(
        label: '最高分',
        value: top == null ? '—' : ArtworkRules.displayScore(top.finalScore),
        unit: top == null ? '' : '分',
        caption: top == null ? '暂无评分' : top.studentName,
        icon: Icons.emoji_events_outlined,
        tint: AppDataTint.amber,
        onTap: top == null ? null : () => _open(top!),
      ),
      AppDataTile(
        label: '入选学生',
        value: '${students.length}',
        unit: '位',
        caption: frequent == null || frequent.value < 2
            ? '每人入选一幅'
            : '${frequent.key}入选 ${frequent.value} 幅',
        icon: Icons.people_outline_rounded,
        tint: AppDataTint.teal,
      ),
      AppDataTile(
        label: '涉及班级',
        value: '${classes.length}',
        unit: '个',
        caption: classes.isEmpty ? '暂无' : classes.take(2).join('、'),
        icon: Icons.groups_outlined,
        tint: AppDataTint.blue,
      ),
    ];
  }

  Widget _buildWall(
    ExcellentArtworksState state,
    ExcellentArtworksController controller, {
    required bool wide,
  }) {
    final columns = wide ? 4 : 3;
    const gap = AppSpace.s16;
    if (state.loading && state.items.isEmpty) {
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
    if (state.errorMessage.isNotEmpty && state.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 48),
        child: AppErrorState(
          title: '优秀作品墙加载失败',
          description: state.errorMessage,
          onRetry: controller.refresh,
        ),
      );
    }
    if (state.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 40, bottom: 24),
        child: AppEmptyState(
          icon: Icons.star_outline_rounded,
          title: state.subject.isEmpty ? '还没有优秀作品' : '还没有${state.subject}的优秀作品',
          description: state.subject.isEmpty ? '校长推优后会出现在这里' : '换个科目看看',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTileGrid(
          columns: columns,
          gap: gap,
          children: [
            for (final item in state.items)
              AppImageTile(
                image: ArtworkThumb(url: item.coverUrl),
                title: item.title,
                meta: <String>[
                  if (item.finalScore != null)
                    '${ArtworkRules.displayScore(item.finalScore)} 分',
                  item.studentName,
                  item.className,
                ].where((part) => part.isNotEmpty).join(' · '),
                onTap: () => _open(item),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s24),
        if (state.loadingMore)
          const Center(child: AppLoadingIndicator(size: 30))
        else if (!state.hasMore)
          Text('已显示全部 ${state.items.length} 幅', style: AppText.caption12),
      ],
    );
  }
}
