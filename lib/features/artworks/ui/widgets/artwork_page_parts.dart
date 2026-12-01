import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/artwork_models.dart';
import '../../data/artwork_rules.dart';

/// 主栏加侧栏；主栏不足 480 时上下排。
///
/// 主栏会一页页加长时（分页加载），上下排要把侧栏放在上面（[sideFirstWhenStacked]），
/// 否则侧栏会被不断加长的列表推到够不着的地方。
class ArtworkColumns extends StatelessWidget {
  const ArtworkColumns({
    required this.wide,
    required this.main,
    required this.side,
    this.sideFirstWhenStacked = false,
    super.key,
  });

  final bool wide;
  final Widget main;
  final Widget side;
  final bool sideFirstWhenStacked;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final gap = AppPageBody.columnGap(wide);
        final width = AppPageBody.sideWidth(wide);
        if (box.maxWidth - gap - width < 480) {
          const rule = Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
            child: AppRule(),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: sideFirstWhenStacked
                ? [side, rule, main]
                : [main, rule, side],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: main),
            SizedBox(width: gap),
            SizedBox(width: width, child: side),
          ],
        );
      },
    );
  }
}

/// 作品缩略图：中性灰底上完整显示整幅画，不裁掉头和脚，外面一圈细描边。
class ArtworkThumb extends StatelessWidget {
  const ArtworkThumb({required this.url, this.size, super.key});

  final String url;

  /// 不为空时是定宽定高的方块（列表行）；为空时按父级宽度取正方形（网格）。
  final double? size;

  @override
  Widget build(BuildContext context) {
    final image = ColoredBox(
      color: AppColors.canvas,
      child: url.isEmpty
          ? const SizedBox.expand()
          : Padding(
              padding: const EdgeInsets.all(4),
              child: AppImage(src: url, fit: BoxFit.contain),
            ),
    );
    final side = size;
    if (side == null) {
      return AppImageTile.frame(aspectRatio: 1, child: image);
    }
    return SizedBox.square(
      dimension: side,
      child: AppImageTile.frame(child: image),
    );
  }
}

/// 一行的名称和一行说明之间的标准写法，学生作品格子、老师队列、复核池共用。
abstract final class ArtworkCaption {
  /// 学生自己的作品：「88 分」或「待点评 · 1/2 位已评」，再接科目和附加状态。
  static String forStudent(ArtworkSummary item) {
    final score = item.finalScore;
    return <String>[
      if (item.reviewed && score != null)
        '${ArtworkRules.displayScore(score)} 分'
      else if (item.reviewed)
        '已点评'
      else if (item.teacherCount > 1)
        '待点评 ${item.reviewedCount}/${item.teacherCount}'
      else
        '待点评',
      item.subject.isEmpty ? '作品' : item.subject,
      ...extras(item),
      monthDay(item.drawingDate),
    ].where((part) => part.isNotEmpty).join(' · ');
  }

  /// 「12-01」：按月分组的列表里不再写年份。
  static String monthDay(String date) {
    final text = ArtworkRules.dateText(date);
    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text)
        ? text.substring(5)
        : text;
  }

  /// 复核中、校长点评、优秀作品、改画版本：原来压在封面上的几个小标。
  static List<String> extras(ArtworkSummary item) => <String>[
    if (item.reviewed && item.leadStatus == ArtworkLeadStatus.inReview) '复核中',
    if (item.hasPrincipalComment) '校长点评',
    if (item.featured) '优秀作品',
    if (item.versionCount > 1)
      '共 ${item.versionCount} 版'
    else if (item.imageCount > 1)
      '${item.imageCount} 张',
  ];
}

/// 侧栏里一行「名称 …… 值」：值是文字（科目、标签次数），不用数字字体。
class ArtworkSideRow extends StatelessWidget {
  const ArtworkSideRow({
    required this.label,
    required this.value,
    this.tooltip = '',
    super.key,
  });

  final String label;
  final String value;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
        child: Row(
          children: [
            Expanded(child: Text(label, style: AppText.body14)),
            const SizedBox(width: AppSpace.s12),
            Text(value, style: AppText.body14Strong),
          ],
        ),
      ),
    );
    if (tooltip.isEmpty) {
      return row;
    }
    return Tooltip(
      message: tooltip,
      triggerMode: TooltipTriggerMode.tap,
      preferBelow: false,
      child: row,
    );
  }
}

/// 列表行尾的浅灰箭头。
class ArtworkRowChevron extends StatelessWidget {
  const ArtworkRowChevron({super.key});

  @override
  Widget build(BuildContext context) => const Icon(
    Icons.chevron_right_rounded,
    size: 20,
    color: AppColors.textTertiary,
  );
}
