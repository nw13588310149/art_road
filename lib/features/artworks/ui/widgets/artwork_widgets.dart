import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/artwork_models.dart';
import '../../data/artwork_rules.dart';

/// 点评状态：待点评（提醒色）/ 已点评（成功色），浅底深字。
class ArtworkStatusTag extends StatelessWidget {
  const ArtworkStatusTag({required this.done, super.key});

  final bool done;

  @override
  Widget build(BuildContext context) {
    return AppTag(
      label: done ? '已点评' : '待点评',
      tone: done ? AppTone.success : AppTone.warning,
    );
  }
}

/// 科目标签：三科用科目色，自定义科目用品牌紫。
class ArtworkSubjectTag extends StatelessWidget {
  const ArtworkSubjectTag({required this.subject, super.key});

  final String subject;

  @override
  Widget build(BuildContext context) =>
      AppTag.subject(subject.isEmpty ? '作品' : subject);
}

/// 只读点评标签：问题用提醒色、亮点用成功色，可带次数与解释。
class ArtworkReviewTag extends StatelessWidget {
  const ArtworkReviewTag({
    required this.name,
    required this.color,
    this.positive = false,
    this.count,
    this.tooltip = '',
    super.key,
  });

  final String name;

  /// 标签的 `#HEX`，用于区分问题与亮点。
  final String color;
  final bool positive;
  final int? count;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final highlight = ArtworkRules.isHighlightTag(color, positive: positive);
    final times = count;
    final Widget tag = AppTag(
      label: times == null ? name : '$name $times 次',
      tone: highlight ? AppTone.success : AppTone.warning,
    );
    if (tooltip.isEmpty) {
      return tag;
    }
    return Tooltip(
      message: tooltip,
      triggerMode: TooltipTriggerMode.tap,
      preferBelow: false,
      child: tag,
    );
  }
}

/// 分数「88 / 100」；未打分显示「未评分」。
class ArtworkScore extends StatelessWidget {
  const ArtworkScore({
    required this.score,
    required this.maxScore,
    this.size = 20,
    this.color = AppColors.ink,
    super.key,
  });

  final double? score;
  final double maxScore;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final value = score;
    if (value == null) {
      return Text('未评分', style: AppText.caption12);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: ArtworkRules.displayScore(value),
            style: AppText.number(size: size, color: color),
          ),
          TextSpan(
            text: ' / ${ArtworkRules.displayScore(maxScore)}',
            style: AppText.caption12,
          ),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// 封面上的张数角标。
class ArtworkImageCountTag extends StatelessWidget {
  const ArtworkImageCountTag({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) =>
      AppTag(label: '$count 张', icon: Icons.photo_library_outlined);
}

/// 作品缩略图条，选中项 2 像素墨色描边，切换立即生效。
class ArtworkThumbnailStrip extends StatelessWidget {
  const ArtworkThumbnailStrip({
    required this.images,
    required this.selectedIndex,
    required this.onSelect,
    this.size = 56,
    super.key,
  });

  final List<ArtworkImage> images;
  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: size,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: images.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpace.s8),
        itemBuilder: (context, index) {
          final selected = index == selectedIndex;
          return AppPressable(
            onTap: () => onSelect(index),
            selected: selected,
            semanticLabel: '第 ${index + 1} 张',
            child: Container(
              width: size,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                borderRadius: AppRadius.br8,
                border: Border.all(
                  color: selected ? AppColors.ink : AppColors.lineSoft,
                  width: 2,
                ),
              ),
              child: AppImage(
                src: images[index].url,
                borderRadius: AppRadius.br4,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 一位老师的点评：姓名、时间、分数、标签、评语。不包卡片，几位老师之间用细线隔开。
class ArtworkReviewCard extends StatelessWidget {
  const ArtworkReviewCard({required this.review, super.key});

  final ArtworkReview review;

  @override
  Widget build(BuildContext context) {
    final time = review.reviewedTime.isEmpty
        ? ''
        : ArtworkRules.shortTime(review.reviewedTime);
    final problems = [
      for (final tag in review.tags)
        if (!ArtworkRules.isHighlightTag(tag.color)) tag.name,
    ];
    final highlights = [
      for (final tag in review.tags)
        if (ArtworkRules.isHighlightTag(tag.color)) tag.name,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${review.teacherName}老师${review.mine ? '（我）' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body14Strong,
                    ),
                    if (time.isNotEmpty)
                      Text('点评于 $time', style: AppText.caption12),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              ArtworkScore(
                score: review.score,
                maxScore: review.maxScore,
                size: 16,
              ),
            ],
          ),
          if (problems.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            _TagLine(label: '问题', names: problems, tags: review.tags),
          ],
          if (highlights.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s4),
            _TagLine(label: '亮点', names: highlights, tags: review.tags),
          ],
          if (review.content.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Text(review.content, style: AppText.body14),
          ],
          if (review.annotations.isNotEmpty || review.marks.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s8),
            Row(
              children: [
                Icon(
                  review.annotations.isNotEmpty
                      ? Icons.gesture_rounded
                      : Icons.place_outlined,
                  size: 14,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(width: AppSpace.s4),
                Expanded(
                  child: Text(
                    <String>[
                      if (review.annotations.isNotEmpty)
                        '在作品上留下了 ${review.annotations.length} 处批注',
                      if (review.marks.isNotEmpty)
                        ArtworkRules.markCount(review.marks, unit: '处定点点评'),
                    ].join(' · '),
                    style: AppText.caption12,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 一组点评标签写成一行字：「问题  明暗层次弱、环境色不足」。点一下看标签的解释。
class _TagLine extends StatelessWidget {
  const _TagLine({
    required this.label,
    required this.names,
    required this.tags,
  });

  final String label;
  final List<String> names;
  final List<ArtworkTag> tags;

  @override
  Widget build(BuildContext context) {
    final explanations = [
      for (final tag in tags)
        if (names.contains(tag.name) && tag.explanation.isNotEmpty)
          '${tag.name}：${tag.explanation}',
    ];
    final line = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$label  ', style: AppText.caption12),
          TextSpan(text: names.join('、'), style: AppText.body13),
        ],
      ),
    );
    if (explanations.isEmpty) {
      return line;
    }
    return Tooltip(
      message: explanations.join('\n'),
      triggerMode: TooltipTriggerMode.tap,
      preferBelow: false,
      child: line,
    );
  }
}

/// 点评按时间先后排列（没有时间的放在最后），读起来与点评顺序一致。
List<ArtworkReview> artworkReviewsByTime(Iterable<ArtworkReview> reviews) {
  final list = reviews.toList();
  list.sort((a, b) {
    if (a.reviewedTime.isEmpty != b.reviewedTime.isEmpty) {
      return a.reviewedTime.isEmpty ? 1 : -1;
    }
    return a.reviewedTime.compareTo(b.reviewedTime);
  });
  return list;
}
