import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../data/artwork_models.dart';
import '../data/artwork_rules.dart';
import '../state/lead_reviews_controller.dart';
import 'widgets/artwork_page_parts.dart';
import 'widgets/artwork_review_actions.dart';

/// 组长的复核池：待复核按「已超时 / 待复核」分组，一份一行，点开进入点评工作台复核。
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
    return AppRefreshIndicator(
      onRefresh: controller.refresh,
      child: AppPageBody(
        builder: (context, wide) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppTitleBar(
              title: '复核池',
              onBack: canPop ? () => Navigator.of(context).maybePop() : null,
              actions: [
                SizedBox(
                  width: wide ? 260 : 220,
                  child: AppSearchField(
                    hint: '搜索学生、老师或作品',
                    onChanged: (keyword) =>
                        unawaited(controller.setKeyword(keyword)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            AppViewTabs<LeadPoolStatus>(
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
              onChanged: (status) => unawaited(controller.setStatus(status)),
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
            const SizedBox(height: AppSpace.s16),
            _buildList(context, state, controller),
          ],
        ),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    LeadReviewsState state,
    LeadReviewsController controller,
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

    Future<void> open(ArtworkSummary item) async {
      await Navigator.of(
        context,
      ).pushNamed(RoutePaths.artworks, arguments: {'artworkId': item.id});
      if (context.mounted) await controller.refresh();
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
