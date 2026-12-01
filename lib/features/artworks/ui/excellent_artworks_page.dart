import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/excellent_artworks_controller.dart';
import 'widgets/artwork_page_parts.dart';

/// 优秀作品墙：校长推优的全校优秀作品，按科目筛选，点开看只读的作品详情。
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
    return AppRefreshIndicator(
      onRefresh: controller.refresh,
      child: AppPageBody(
        controller: _scrollController,
        builder: (context, wide) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTitleBar(
              title: '优秀作品墙',
              caption: '校长推优的全校优秀作品',
              onBack: canPop ? () => Navigator.of(context).maybePop() : null,
            ),
            const SizedBox(height: AppSpace.s12),
            AppFilterBar<String>(
              items: [
                for (final subject in const ['', '素描', '色彩', '速写'])
                  AppFilterItem(
                    value: subject,
                    label: subject.isEmpty ? '全部' : subject,
                  ),
              ],
              value: state.subject,
              onChanged: (subject) => unawaited(controller.setSubject(subject)),
            ),
            const SizedBox(height: AppSpace.s24),
            _buildWall(state, controller, wide),
          ],
        ),
      ),
    );
  }

  Widget _buildWall(
    ExcellentArtworksState state,
    ExcellentArtworksController controller,
    bool wide,
  ) {
    final columns = wide ? 4 : 3;
    final gap = AppPageBody.tileGap(wide);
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
