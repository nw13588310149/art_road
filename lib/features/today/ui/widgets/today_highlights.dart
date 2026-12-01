import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/today_models.dart';
import '../today_style.dart';

/// 头图下面的一排数字卡：这个身份今天最该知道的四个数。
///
/// 每张卡一个图标、一个大数字和一句说明，点开直达对应的地方。数字旁边按数据
/// 画一个小图：有比例的画进度环，有近几天数值的画一排小柱子。
class TodayHighlights extends StatelessWidget {
  const TodayHighlights({required this.items, required this.onOpen, super.key});

  final List<TodayHighlight> items;
  final ValueChanged<TodayAction> onOpen;

  @override
  Widget build(BuildContext context) {
    return AppDataTiles(
      items: [
        for (final item in items.take(4))
          AppDataTile(
            label: item.label,
            value: item.value,
            unit: item.unit,
            caption: item.caption,
            icon: todayIcon(item.icon),
            tint: AppDataTint.parse(item.tone),
            ratio: item.ratio,
            trend: item.trend,
            onTap: item.action == null ? null : () => onOpen(item.action!),
          ),
      ],
    );
  }
}
