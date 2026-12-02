import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/ebook_models.dart';
import 'ebook_widgets.dart';

/// 「接着读」：最近在读的那一本，小封面、书名、读到第几页和进度条，
/// 配入口屏唯一的主按钮「继续阅读」。点封面和书名进详情。
///
/// 放在右栏时上下排；单列（卡片够宽）时按钮移到右边。
class EbookContinueCard extends StatelessWidget {
  const EbookContinueCard({
    required this.book,
    required this.onOpen,
    required this.onRead,
    super.key,
  });

  final EbookSummary book;
  final ValueChanged<EbookSummary> onOpen;
  final ValueChanged<EbookSummary> onRead;

  @override
  Widget build(BuildContext context) {
    final percent = (book.progressFraction * 100).round();
    final progress = ebookProgressLabel(book);
    final info = AppPressable(
      onTap: () => onOpen(book),
      semanticLabel: '查看《${book.title}》详情，$progress，已读 $percent%',
      child: ExcludeSemantics(
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: EbookCover(url: book.coverUrl, small: true),
            ),
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body14Strong,
                  ),
                  const SizedBox(height: AppSpace.s8),
                  AppProgressBar(value: book.progressFraction, height: 4),
                  const SizedBox(height: AppSpace.s4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          progress,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption12,
                        ),
                      ),
                      const SizedBox(width: AppSpace.s8),
                      Text('$percent%', style: AppText.caption12),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return AppCard(
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 480;
          final button = AppButton(
            label: ebookReadLabel(book),
            expand: !wide,
            onTap: () => onRead(book),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppSectionTitle(title: '接着读'),
              const SizedBox(height: AppSpace.s12),
              if (wide)
                Row(
                  children: [
                    Expanded(child: info),
                    const SizedBox(width: AppSpace.s24),
                    button,
                  ],
                )
              else ...[
                info,
                const SizedBox(height: AppSpace.s16),
                button,
              ],
            ],
          );
        },
      ),
    );
  }
}

/// 「编辑推荐」：接着读那一本之外的推荐书刊，点一行进详情。
class EbookPicksCard extends StatelessWidget {
  const EbookPicksCard({required this.picks, required this.onOpen, super.key});

  final List<EbookSummary> picks;
  final ValueChanged<EbookSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppSectionTitle(title: '编辑推荐'),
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
