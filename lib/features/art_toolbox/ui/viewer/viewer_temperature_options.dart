import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../logic/color_analysis.dart';
import '../widgets/tool_slider.dart';
import 'viewer_readouts.dart';
import 'viewer_tools_controller.dart';

/// 看图页的冷暖分布选项行：和工具箱「冷暖分布」同样的两个参数（中性灰范围、保留明暗），
/// 后面是三种颜色各占多少面积和一句判断。画面上暖色是橙、冷色是蓝、中性灰为灰，
/// 这里的色块就是图例。
///
/// 滑块和开关固定在左边，不被横向滚动带走；占比和图例在右边，地方不够时自己左右滑。
class ViewerTemperatureOptions extends StatelessWidget {
  const ViewerTemperatureOptions({required this.controller, super.key});

  final ViewerToolsController controller;

  static const double _sliderWidth = 200;
  static const double _valueWidth = 24;
  static const double _percentWidth = 42;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c.failed) {
      return const ViewerNote('这张图暂时无法处理，可以试试「更多工具」');
    }
    final shares = c.temperatureShares;
    final percents = shares == null
        ? null
        : percentagesOf([shares.warm, shares.cool, shares.neutral]);
    const names = ['暖色', '冷色', '中性灰'];
    const colors = [kWarmMapColor, kCoolMapColor, kNeutralMapColor];

    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ViewerNote('中性灰范围'),
        const SizedBox(width: AppSpace.s4),
        SizedBox(
          width: _sliderWidth,
          child: ToolSlider(
            value: c.neutralChroma.toDouble(),
            min: kMinNeutralChroma.toDouble(),
            max: kMaxNeutralChroma.toDouble(),
            divisions: kMaxNeutralChroma - kMinNeutralChroma,
            semanticLabel: '中性灰范围',
            onDark: true,
            onChanged: (v) => c.setNeutralChroma(v.round()),
          ),
        ),
        const SizedBox(width: AppSpace.s4),
        SizedBox(
          width: _valueWidth,
          child: Text(
            '${c.neutralChroma}',
            maxLines: 1,
            style: AppText.number(size: 16, color: AppColors.onCanvasDark),
          ),
        ),
        const SizedBox(width: AppSpace.s8),
        ViewerOptionChip(
          label: '保留明暗',
          selected: c.keepShading,
          toggle: true,
          onTap: () => c.setKeepShading(!c.keepShading),
        ),
      ],
    );

    final legend = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: AppSpace.s12),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: Color(colors[i].argb),
              borderRadius: AppRadius.br4,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Text(
            names[i],
            style: AppText.body13.copyWith(color: AppColors.onCanvasDarkMuted),
          ),
          const SizedBox(width: AppSpace.s4),
          SizedBox(
            width: _percentWidth,
            child: Text(
              percents == null ? '—' : '${percents[i]}%',
              maxLines: 1,
              softWrap: false,
              style: AppText.number(size: 16, color: AppColors.onCanvasDark),
            ),
          ),
        ],
        const SizedBox(width: AppSpace.s12),
        ViewerNote(
          shares == null
              ? '正在分析'
              : temperatureVerdict(shares.warm, shares.cool, shares.neutral),
        ),
      ],
    );

    return Row(
      children: [
        controls,
        const SizedBox(width: AppSpace.s16),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: legend,
          ),
        ),
      ],
    );
  }
}
