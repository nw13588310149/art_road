import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../../artworks/data/artwork_models.dart';
import '../data/teaching_report_models.dart';
import 'report_parts.dart';

/// 作品点评链的日期筛选：全部日期和最近两周，放在页头下面。
class ReviewChainDateFilter extends StatelessWidget {
  const ReviewChainDateFilter({
    required this.dates,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final List<String> dates;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return AppFilterBar<String>(
      items: [
        const AppFilterItem(value: '', label: '全部日期'),
        for (final day in dates.reversed)
          AppFilterItem(value: day, label: reportShortDate(day)),
      ],
      value: value,
      onChanged: onChanged,
    );
  }
}

/// 点评链的概况：提交、已点评、复核中、已复核四个数，后面两个超时数（有超时时用琥珀色）。
class ReviewChainSummary extends StatelessWidget {
  const ReviewChainSummary({
    required this.page,
    required this.filter,
    required this.onFilter,
    super.key,
  });

  final ReviewChainPage page;

  /// 当前只看哪一种超时：`overdue`、`leadOverdue`，空串是全部。
  final String filter;

  /// 点超时数只看这些作品，再点一次看全部。
  final ValueChanged<String> onFilter;

  @override
  Widget build(BuildContext context) {
    ReportMetric overdue(String key, String label, int count) => ReportMetric(
      label: label,
      value: '$count',
      unit: '份',
      warn: count > 0,
      caption: filter == key
          ? '再点一下看全部'
          : count > 0
          ? '点一下只看这些'
          : '',
      onTap: filter == key || count > 0
          ? () => onFilter(filter == key ? '' : key)
          : null,
    );
    return ReportMetricStrip(
      size: 20,
      items: [
        ReportMetric(label: '提交', value: '${page.total}', unit: '份'),
        ReportMetric(label: '已点评', value: '${page.reviewed}', unit: '份'),
        ReportMetric(label: '复核中', value: '${page.inReview}', unit: '份'),
        ReportMetric(label: '已复核', value: '${page.done}', unit: '份'),
        overdue('overdue', '点评超时', page.overdue),
        overdue('leadOverdue', '复核超时', page.leadOverdue),
      ],
    );
  }
}

/// 点评链这一页的作品（Sliver）：一行一份，按需构建，整行点开作品；末尾翻页。
class ReviewChainListSliver extends StatelessWidget {
  const ReviewChainListSliver({
    required this.page,
    required this.onOpen,
    required this.onPage,
    super.key,
  });

  final ReviewChainPage page;
  final ValueChanged<ArtworkSummary> onOpen;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    final records = page.records;
    final heading = AppSectionTitle(
      title: '作品',
      note: [
        '共 ${page.total} 份',
        if (page.pageCount > 1) '第 ${page.current} / ${page.pageCount} 页',
        if (records.isNotEmpty) '点一行查看作品',
      ].join(' · '),
    );
    if (records.isEmpty) {
      return SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            SizedBox(
              height: 240,
              child: AppEmptyState(
                icon: Icons.brush_outlined,
                title: page.date.isEmpty ? '暂无作品' : '这一天没有提交的作品',
                description: '换个日期看看',
              ),
            ),
          ],
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading,
              const SizedBox(height: AppSpace.s4),
              const AppRule(),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: records.length,
          itemBuilder: (context, index) => ReportWorkRow(
            work: records[index],
            onTap: () => onOpen(records[index]),
          ),
        ),
        if (page.pageCount > 1)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppPlainButton(
                    label: '上一页',
                    icon: Icons.chevron_left_rounded,
                    onTap: page.current > 1
                        ? () => onPage(page.current - 1)
                        : null,
                  ),
                  const SizedBox(width: AppSpace.s16),
                  Text(
                    '${page.current} / ${page.pageCount}',
                    style: AppText.number(size: 14),
                  ),
                  const SizedBox(width: AppSpace.s16),
                  AppPlainButton(
                    label: '下一页',
                    onTap: page.current < page.pageCount
                        ? () => onPage(page.current + 1)
                        : null,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
