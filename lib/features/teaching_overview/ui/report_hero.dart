import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';

/// 报表的渐变头图：左边玻璃钮和胶囊（返回、学校 · 校区、刷新）、报表名、口径一句和
/// 同步说明；有数时中间一个环、右边一张焦点卡。
class ReportHero extends StatelessWidget {
  const ReportHero({
    required this.title,
    required this.line,
    required this.pills,
    this.note = '',
    this.ring,
    this.focus,
    super.key,
  });

  final String title;

  /// 口径：这张报表的数怎么算。
  final String line;

  /// 作品数据的同步说明。
  final String note;
  final List<Widget> pills;
  final Widget Function(bool narrow)? ring;
  final Widget Function(bool narrow)? focus;

  @override
  Widget build(BuildContext context) {
    final leading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpace.s8,
          runSpacing: AppSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: pills,
        ),
        const SizedBox(height: AppSpace.s12),
        Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.title24.copyWith(color: AppColors.onBrand),
          ),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          line,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: AppText.body14.copyWith(
            color: AppColors.onBrand.withValues(alpha: 0.86),
          ),
        ),
        if (note.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            note,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12.copyWith(
              color: AppColors.onBrand.withValues(alpha: 0.72),
            ),
          ),
        ],
      ],
    );
    final ringOf = ring;
    final focusOf = focus;
    return AppDataHero(
      child: ringOf == null || focusOf == null
          ? Align(alignment: Alignment.centerLeft, child: leading)
          : AppDataHeroRow(leading: leading, ring: ringOf, focus: focusOf),
    );
  }
}

/// 头图中间的环：[part] / [whole]；[whole] 为 0 时写「—」。
Widget reportCountRing({
  required bool narrow,
  required String caption,
  required num part,
  required num whole,
  required String semanticLabel,
}) {
  final ratio = whole <= 0 ? 0.0 : (part / whole).clamp(0.0, 1.0).toDouble();
  return AppDataHeroRing(
    caption: caption,
    primary: whole <= 0 ? '—' : '${part.round()}',
    secondary: whole <= 0 ? '' : ' / ${whole.round()}',
    ratio: ratio,
    size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
    semanticLabel: semanticLabel,
  );
}

/// 头图中间的百分比环；没有样本时写「—」。
Widget reportPercentRing({
  required bool narrow,
  required String caption,
  required num? percent,
  required String semanticLabel,
}) {
  final value = percent;
  return AppDataHeroRing(
    caption: caption,
    primary: value == null ? '—' : _percentText(value),
    secondary: value == null ? '' : '%',
    ratio: value == null ? 0 : (value / 100).clamp(0.0, 1.0).toDouble(),
    size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
    semanticLabel: semanticLabel,
  );
}

String _percentText(num value) =>
    value.toStringAsFixed(value % 1 == 0 || value >= 100 ? 0 : 1);

/// 焦点卡说的是某个人或某个班时，整张卡也能点开它（和卡里的按钮去同一处）。
Widget reportFocusCard(
  AppDataFocusCard card, {
  VoidCallback? onTap,
  String? semanticLabel,
}) {
  if (onTap == null) return card;
  return AppPressable(onTap: onTap, semanticLabel: semanticLabel, child: card);
}

/// 报表的白卡片（Sliver 版）：长名单、点评链这类按需构建的列表放进来。
class ReportSliverCard extends StatelessWidget {
  const ReportSliverCard({required this.slivers, super.key});

  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.lineSoft),
      ),
      sliver: SliverPadding(
        padding: const EdgeInsets.all(AppSpace.card),
        sliver: SliverMainAxisGroup(slivers: slivers),
      ),
    );
  }
}

/// 报表区块之间的 16。
const reportGap = SliverToBoxAdapter(child: SizedBox(height: AppSpace.s16));
