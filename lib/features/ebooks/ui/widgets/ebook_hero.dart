import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/ebook_models.dart';
import 'ebook_widgets.dart';

/// 电子书刊头图：标题和一句说明，中间是接着读那一本的阅读进度环，
/// 右边焦点卡是那一本（没有在读的书时是第一本编辑推荐），主按钮「继续阅读」。
class EbookHero extends StatelessWidget {
  const EbookHero({
    required this.lead,
    required this.loading,
    required this.refreshing,
    required this.onRefresh,
    required this.onOpen,
    required this.onRead,
    this.onBack,
    super.key,
  });

  final EbookSummary? lead;

  /// 首屏还没有数据。
  final bool loading;
  final bool refreshing;
  final VoidCallback onRefresh;
  final ValueChanged<EbookSummary> onOpen;
  final ValueChanged<EbookSummary> onRead;

  /// 从别的页面带参数进来时才有。
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final book = lead;
    final percent = book == null ? 0 : (book.progressFraction * 100).round();
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (onBack != null) ...[
                  AppDataGlassIconButton(
                    icon: Icons.arrow_back_rounded,
                    label: '返回',
                    onTap: onBack!,
                  ),
                  const SizedBox(width: AppSpace.s8),
                ],
                const AppDataHeroPill(
                  icon: Icons.cloud_done_outlined,
                  label: '阅读进度自动保存',
                ),
                const SizedBox(width: AppSpace.s8),
                AppDataGlassIconButton(
                  icon: Icons.refresh_rounded,
                  label: '刷新书刊',
                  enabled: !refreshing,
                  onTap: onRefresh,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Text(
              '电子书刊',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.title24.copyWith(color: AppColors.onBrand),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              '联考真题、范画集、教程和期刊，读到哪页都会记下。',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.body14.copyWith(
                color: AppColors.onBrand.withValues(alpha: 0.86),
              ),
            ),
          ],
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: '阅读进度',
          primary: '$percent',
          secondary: '%',
          ratio: book?.progressFraction ?? 0,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel: book == null
              ? '还没有在读的书刊'
              : '《${book.title}》阅读进度 $percent%'
                    '${book.started ? '，${ebookProgressLabel(book)}' : '，尚未开始阅读'}',
        ),
        focus: (_) {
          if (book == null) {
            return AppDataFocusCard(
              empty: true,
              icon: loading
                  ? Icons.hourglass_top_rounded
                  : Icons.menu_book_outlined,
              tint: AppDataTint.purple,
              title: loading ? '正在载入书刊' : '书库里还没有书刊',
              reason: loading ? '载入后可以接着上次的页码读' : '上架后会出现在这里',
            );
          }
          final reason = book.reading
              ? [
                  if (book.categoryLabel.isNotEmpty) book.categoryLabel,
                  if (book.stage.isNotEmpty) book.stage,
                  if (book.editor.isNotEmpty) '${book.editor} 编',
                ].join(' · ')
              : (book.featuredIntro.isNotEmpty
                    ? book.featuredIntro
                    : book.intro);
          return AppPressable(
            onTap: () => onOpen(book),
            semanticLabel: '查看《${book.title}》详情',
            child: AppDataFocusCard(
              tag: book.reading ? '接着读' : '编辑推荐',
              icon: Icons.auto_stories_outlined,
              tint: AppDataTint.purple,
              title: book.title,
              reason: reason,
              primaryLabel: ebookReadLabel(book),
              onPrimary: () => onRead(book),
            ),
          );
        },
      ),
    );
  }
}

/// 右栏「编辑推荐」：接着读那一本之外的推荐书刊，点一行进详情。
class EbookPicksCard extends StatelessWidget {
  const EbookPicksCard({
    required this.title,
    required this.picks,
    required this.onOpen,
    super.key,
  });

  final String title;
  final List<EbookSummary> picks;
  final ValueChanged<EbookSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionTitle(title: title),
          for (final book in picks) ...[
            const SizedBox(height: AppSpace.s12),
            EbookBookRow(
              book: book,
              coverWidth: 40,
              titleLines: 2,
              note: book.featuredIntro.isNotEmpty
                  ? book.featuredIntro
                  : book.intro,
              onTap: () => onOpen(book),
            ),
          ],
        ],
      ),
    );
  }
}
