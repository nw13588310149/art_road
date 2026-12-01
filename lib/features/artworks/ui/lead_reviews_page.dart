import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/lead_reviews_controller.dart';
import 'widgets/artwork_data_hero.dart';
import 'widgets/artwork_page_parts.dart';
import 'widgets/artwork_review_actions.dart';

/// 组长的复核池：数据页版式。渐变头图（已复核比例环 + 下一份要复核的作品）、四张数字卡，
/// 白卡片里待复核按「已超时 / 待复核」分组，一份一行，点开进入点评工作台复核。
class LeadReviewsPage extends ConsumerWidget {
  const LeadReviewsPage({super.key});

  Future<void> _pickTeacher(
    BuildContext anchor,
    LeadReviewsState state,
    LeadReviewsController controller,
  ) async {
    final picked = await showAppMenu<String>(
      context: anchor,
      width: 140,
      selected: state.teacherId,
      items: [
        const AppMenuItem(value: '', label: '全部老师'),
        for (final teacher in state.teachers)
          AppMenuItem(value: teacher.id, label: teacher.name),
      ],
    );
    if (picked != null) {
      unawaited(controller.setTeacher(picked));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(leadReviewsControllerProvider);
    final controller = ref.read(leadReviewsControllerProvider.notifier);
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final teacherName = state.teachers
        .where((t) => t.id == state.teacherId)
        .firstOrNull
        ?.name;
    Future<void> open(ArtworkSummary item) async {
      await Navigator.of(
        context,
      ).pushNamed(RoutePaths.artworks, arguments: {'artworkId': item.id});
      if (context.mounted) await controller.refresh();
    }

    return ArtworkDataScroll(
      onRefresh: controller.refresh,
      children: [
        if (!state.loaded)
          const ArtworkDataSkeleton()
        else ...[
          _LeadHero(
            state: state,
            canPop: canPop,
            onRefresh: () => unawaited(controller.refresh()),
            onOpen: open,
          ),
          AppDataTiles(
            items: [
              AppDataTile(
                label: '待复核',
                value: '${state.stats.pending}',
                unit: '份',
                caption: state.stats.pending == 0 ? '暂无待复核' : '按进入复核池的先后',
                icon: Icons.fact_check_outlined,
                tint: AppDataTint.purple,
                onTap: () =>
                    unawaited(controller.setStatus(LeadPoolStatus.pending)),
              ),
              AppDataTile(
                label: '已超时',
                value: '${state.stats.overdue}',
                unit: '份',
                caption: state.stats.overdue > 0 ? '超过约定的复核时间' : '都在约定时间内',
                icon: Icons.schedule_rounded,
                tint: AppDataTint.amber,
                onTap: () =>
                    unawaited(controller.setStatus(LeadPoolStatus.pending)),
              ),
              AppDataTile(
                label: '本周调分',
                value: '${state.stats.adjustedThisWeek}',
                unit: '份',
                caption: '复核时调整了分数',
                icon: Icons.tune_rounded,
                tint: AppDataTint.teal,
              ),
              AppDataTile(
                label: '责任老师',
                value: '${state.teachers.length}',
                unit: '位',
                caption: '本组有作品进入复核池',
                icon: Icons.groups_outlined,
                tint: AppDataTint.blue,
              ),
            ],
          ),
        ],
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ArtworkListHeader(
                tabs: AppViewTabs<LeadPoolStatus>(
                  dense: true,
                  items: [
                    for (final status in LeadPoolStatus.values)
                      AppViewTab(
                        value: status,
                        label: status.label,
                        count: !state.loaded
                            ? null
                            : switch (status) {
                                LeadPoolStatus.pending => state.stats.pending,
                                LeadPoolStatus.done => state.stats.done,
                                LeadPoolStatus.all => state.stats.total,
                              },
                      ),
                  ],
                  value: state.status,
                  onChanged: (status) =>
                      unawaited(controller.setStatus(status)),
                ),
                search: AppSearchField(
                  hint: '搜索学生、老师或作品',
                  size: AppControlSize.sm,
                  onChanged: (keyword) =>
                      unawaited(controller.setKeyword(keyword)),
                ),
              ),
              const SizedBox(height: AppSpace.s12),
              Row(
              children: [
                Expanded(
                  child: AppFilterBar<String>(
                    items: [
                      const AppFilterItem(value: '', label: '全部原因'),
                      for (final reason in artworkLeadReasonLabels.entries)
                        AppFilterItem(value: reason.key, label: reason.value),
                    ],
                    value: state.reason,
                    onChanged: (reason) =>
                        unawaited(controller.setReason(reason)),
                  ),
                ),
                Builder(
                  builder: (anchor) => Transform.translate(
                    offset: const Offset(AppSpace.s12, 0),
                    child: AppPlainButton(
                      label: teacherName ?? '全部老师',
                      icon: Icons.person_outline_rounded,
                      semanticLabel: '选择责任老师，当前${teacherName ?? '全部老师'}',
                      onTap: state.teachers.isEmpty
                          ? null
                          : () => _pickTeacher(anchor, state, controller),
                    ),
                  ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s8),
              _buildList(context, state, controller, open),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildList(
    BuildContext context,
    LeadReviewsState state,
    LeadReviewsController controller,
    Future<void> Function(ArtworkSummary item) open,
  ) {
    if (state.loading || state.loadingList) {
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
          title: '复核池加载失败',
          description: state.errorMessage,
          onRetry: controller.refresh,
        ),
      );
    }
    final items = state.visibleItems;
    if (items.isEmpty) {
      final keyword = state.keyword.trim();
      return Padding(
        padding: const EdgeInsets.only(top: 40, bottom: 24),
        child: AppEmptyState(
          icon: Icons.fact_check_outlined,
          title: keyword.isNotEmpty
              ? '没有找到与「$keyword」相关的作品'
              : state.filtered
              ? '没有符合筛选条件的作品'
              : '暂无${state.status == LeadPoolStatus.all ? '复核' : state.status.label}作品',
          description: state.filtered ? '换个原因或老师看看' : '需要复核的作品会出现在这里',
        ),
      );
    }

    Widget rows(List<ArtworkSummary> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in list) ...[
          const AppRule(),
          _LeadRow(item: item, onTap: () => open(item)),
        ],
        const AppRule(),
      ],
    );

    final overdue = [
      for (final item in items)
        if (item.leadOverdue && item.leadStatus == ArtworkLeadStatus.inReview)
          item,
    ];
    final rest = [
      for (final item in items)
        if (!overdue.contains(item)) item,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (overdue.isEmpty)
          rows(items)
        else ...[
          _GroupTitle(
            title: '已超时',
            count: overdue.length,
            note: '进入复核池已超过约定时间，先处理这些',
          ),
          rows(overdue),
          if (rest.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s24),
            _GroupTitle(
              title: state.status == LeadPoolStatus.pending ? '待复核' : '其他',
              count: rest.length,
            ),
            rows(rest),
          ],
        ],
        const SizedBox(height: AppSpace.s16),
        if (state.hasMore)
          Center(
            child: AppPlainButton(
              label: state.loadingMore ? '正在加载' : '加载更多',
              onTap: state.loadingMore ? null : controller.loadMore,
            ),
          )
        else
          Text('已显示全部 ${items.length} 份', style: AppText.caption12),
      ],
    );
  }
}

/// 复核池头图：已复核比例环，右边是最该先复核的一份（超时的优先）。
class _LeadHero extends StatelessWidget {
  const _LeadHero({
    required this.state,
    required this.canPop,
    required this.onRefresh,
    required this.onOpen,
  });

  final LeadReviewsState state;
  final bool canPop;
  final VoidCallback onRefresh;
  final ValueChanged<ArtworkSummary> onOpen;

  ArtworkSummary? get _next {
    ArtworkSummary? first;
    for (final item in state.items) {
      if (item.leadStatus != ArtworkLeadStatus.inReview) continue;
      if (item.leadOverdue) return item;
      first ??= item;
    }
    return first;
  }

  @override
  Widget build(BuildContext context) {
    final stats = state.stats;
    final next = _next;
    final line = stats.pending == 0
        ? '待复核的作品都处理完了。'
        : stats.overdue > 0
        ? '待复核 ${stats.pending} 份，其中 ${stats.overdue} 份已超过约定时间。'
        : '待复核 ${stats.pending} 份，都在约定时间内。';
    return ArtworkDataHero(
      title: '复核池',
      line: line,
      pills: [
        if (canPop)
          AppDataGlassIconButton(
            icon: Icons.arrow_back_rounded,
            label: '返回',
            onTap: () => Navigator.of(context).maybePop(),
          ),
        const AppDataHeroPill(icon: Icons.fact_check_outlined, label: '组长复核'),
        AppDataGlassIconButton(
          icon: Icons.refresh_rounded,
          label: '刷新复核池',
          enabled: !state.loadingList,
          onTap: onRefresh,
        ),
      ],
      ring: (narrow) => artworkPercentRing(
        narrow: narrow,
        caption: '已复核',
        part: stats.done,
        total: stats.total,
        semanticLabel: '已复核 ${stats.done} 份，共 ${stats.total} 份',
      ),
      focus: (_) {
        if (next == null) {
          return AppDataFocusCard(
            empty: true,
            icon: Icons.check_rounded,
            tint: AppDataTint.teal,
            title: stats.pending == 0 ? '没有待复核的作品' : '切到「待复核」查看',
            reason: '需要复核的作品会出现在这里',
          );
        }
        final reasons = [
          for (final reason in next.leadReasons)
            artworkLeadReasonLabels[reason] ?? reason,
        ];
        return AppDataFocusCard(
          tag: next.leadOverdue ? '已超时' : '下一份',
          urgent: next.leadOverdue,
          icon: Icons.fact_check_outlined,
          tint: next.leadOverdue ? AppDataTint.amber : AppDataTint.purple,
          title: next.studentName.isEmpty
              ? next.title
              : '${next.studentName} · ${next.title}',
          reason: reasons.isEmpty
              ? (next.teacherName.isEmpty ? '待复核' : '${next.teacherName}老师点评')
              : reasons.join('、'),
          primaryLabel: '开始复核',
          onPrimary: () => onOpen(next),
        );
      },
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle({required this.title, required this.count, this.note = ''});

  final String title;
  final int count;
  final String note;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Text('$title $count', style: AppText.body14Strong),
          if (note.isNotEmpty) ...[
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text(
                note,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.caption12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 复核池的一份：学生和责任老师、作品名、进入时间和原因；已复核的右边写「已复核」。
class _LeadRow extends StatelessWidget {
  const _LeadRow({required this.item, required this.onTap});

  final ArtworkSummary item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reasons = [
      for (final reason in item.leadReasons)
        artworkLeadReasonLabels[reason] ?? reason,
    ];
    final where = <String>[
      item.subject.isEmpty ? '作品' : item.subject,
      if (item.leadEnteredTime.isNotEmpty)
        '进入复核池 ${ArtworkRules.shortTime(item.leadEnteredTime)}',
      ...reasons,
    ].join(' · ');
    final done = item.leadStatus == ArtworkLeadStatus.done;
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
                        if (item.teacherName.isNotEmpty)
                          TextSpan(
                            text: '  ${item.teacherName}老师点评',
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
            if (done) ...[
              const SizedBox(width: AppSpace.s16),
              Text('已复核', style: AppText.caption12),
            ],
            const SizedBox(width: AppSpace.s8),
            const ArtworkRowChevron(),
          ],
        ),
      ),
    );
  }
}
