import 'package:flutter/material.dart';

import '../../../../core/art/art_subject.dart';
import '../../../../core/ui/ui.dart';
import '../../data/creative_models.dart';

/// 集市里每处都写的一句：所有交易都是演示，不收取真实款项。
const marketDemoNote = '演示交易，不收取真实款项';

/// 科目的显示名，和筛选条一致。
String marketSubjectLabel(String subject) =>
    ArtSubject.tryParse(subject)?.label ?? subject;

/// 价格那一段：在售写金额，实物售罄写「已售罄」，不出售写「仅展示」。
String marketPriceText(MarketListing w) =>
    w.kind == MarketKind.physical && w.stock <= 0 && w.forSale
    ? '已售罄'
    : w.priceLabel;

/// 网格格子的说明行：价格、交易方式、作者。仅展示的作品不再重复「仅展示」。
/// 没有应用内交易（iOS 上架版）时只写科目和作者。
String marketTileMeta(MarketListing w, {bool commerce = true}) => commerce
    ? [marketPriceText(w), if (w.forSale) w.kind.label, w.author].join(' · ')
    : [marketSubjectLabel(w.subject), w.author].join(' · ');

/// 作品缩略图：中性灰底上完整显示整幅画，不裁，外面一圈细描边。
/// [size] 为空时按父级宽度取正方形（网格），否则是定宽定高的方块（列表行）。
class MarketThumb extends StatelessWidget {
  const MarketThumb({required this.src, this.size, super.key});
  final String src;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final image = ColoredBox(
      color: AppColors.canvas,
      child: src.isEmpty
          ? const SizedBox.expand()
          : Padding(
              padding: const EdgeInsets.all(4),
              child: AppImage(
                src: src,
                fit: BoxFit.contain,
                placeholder: const ColoredBox(color: AppColors.canvas),
              ),
            ),
    );
    final side = size;
    if (side == null) return AppImageTile.frame(aspectRatio: 1, child: image);
    return SizedBox.square(
      dimension: side,
      child: AppImageTile.frame(child: image),
    );
  }
}

/// 列表里的一行：72 见方的缩略图、名称、一到两行说明，右侧短标注和箭头，
/// 整行打开详情。[action] 是行尾的一个小操作，放在箭头的位置。
class MarketRow extends StatelessWidget {
  const MarketRow({
    required this.cover,
    required this.title,
    required this.onTap,
    this.lines = const [],
    this.note,
    this.noteColor = AppColors.textSecondary,
    this.value = '',
    this.action,
    super.key,
  });
  final String cover, title;
  final List<String> lines;

  /// 名称下面第一行用的强调色（例如审核反馈），为空时用二级文字色。
  final String? note;
  final Color noteColor;

  /// 右侧的短标注：金额、状态。
  final String value;
  final VoidCallback onTap;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final row = AppPressable(
      onTap: onTap,
      semanticLabel: [
        title,
        ...lines,
        value,
      ].where((s) => s.isNotEmpty).join('，'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        child: Row(
          children: [
            MarketThumb(src: cover, size: 72),
            const SizedBox(width: AppSpace.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body14Strong,
                  ),
                  for (final (i, line) in lines.indexed) ...[
                    const SizedBox(height: 2),
                    Text(
                      line,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: i == lines.length - 1 && lines.length > 1
                          ? AppText.caption12
                          : AppText.body13,
                    ),
                  ],
                  if (note != null && note!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      note!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption12.copyWith(color: noteColor),
                    ),
                  ],
                ],
              ),
            ),
            if (value.isNotEmpty) ...[
              const SizedBox(width: AppSpace.s16),
              // 数字字体里没有汉字，「仅展示」这类标注用正文字体。
              Text(
                value,
                style: RegExp(r'^[¥\d.,\s]+$').hasMatch(value)
                    ? AppText.number(size: 14)
                    : AppText.body14,
              ),
            ],
            if (action == null) ...[
              const SizedBox(width: AppSpace.s12),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textTertiary,
              ),
            ],
          ],
        ),
      ),
    );
    final extra = action;
    if (extra == null) return row;
    return Row(
      children: [
        Expanded(child: row),
        const SizedBox(width: AppSpace.s4),
        Transform.translate(offset: const Offset(12, 0), child: extra),
      ],
    );
  }
}

/// 加载时占住和一行同样的位置。
class MarketRowSkeleton extends StatelessWidget {
  const MarketRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s12),
    child: Row(
      children: [
        AppSkeleton(width: 72, height: 72, radius: 6),
        SizedBox(width: AppSpace.s16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeleton(width: 200, height: 16),
              SizedBox(height: AppSpace.s8),
              AppSkeleton(width: 280, height: 13),
            ],
          ),
        ),
      ],
    ),
  );
}

/// 一行「名称 …… 值」：金额、运费、合计这类并列的数。
class MarketAmountLine extends StatelessWidget {
  const MarketAmountLine({
    required this.label,
    required this.value,
    this.strong = false,
    super.key,
  });
  final String label, value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpace.s4),
    child: Row(
      children: [
        Expanded(child: Text(label, style: AppText.body13)),
        Text(value, style: AppText.number(size: strong ? 16 : 14)),
      ],
    ),
  );
}

/// 一段带标题的说明：分区标题、正文，可选一行小字。
class MarketTextBlock extends StatelessWidget {
  const MarketTextBlock({
    required this.title,
    required this.body,
    this.caption = '',
    super.key,
  });
  final String title, body, caption;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSectionTitle(title: title),
      const SizedBox(height: AppSpace.s8),
      Text(body, style: AppText.body14),
      if (caption.isNotEmpty) ...[
        const SizedBox(height: AppSpace.s4),
        Text(caption, style: AppText.body13),
      ],
    ],
  );
}

/// 分区之间：上下各留 24，中间一条细线。
class MarketGap extends StatelessWidget {
  const MarketGap({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
    child: AppRule(),
  );
}

/// 订单进展：新的在上，一条一行（事件、时间和操作人、说明），行间细线。
class MarketTimeline extends StatelessWidget {
  const MarketTimeline({required this.events, super.key});
  final List<CreativeJson> events;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, e) in events.reversed.indexed) ...[
        if (i > 0) const AppRule(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i == 0 ? AppColors.ink : AppColors.line,
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e['label']}',
                      style: i == 0 ? AppText.body14Strong : AppText.body14,
                    ),
                    Text(
                      '${e['time']} · ${e['actor']}',
                      style: AppText.caption12,
                    ),
                    if (creativeText(e['note']).isNotEmpty)
                      Text('${e['note']}', style: AppText.body13),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}
