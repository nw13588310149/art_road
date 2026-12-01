import 'package:flutter/painting.dart';

/// 数据页（今日工作 / 全校学情等）共用的视觉常量。
///
/// 图表系列色仍留在各业务页的 palette（如 [TodayPalette]）；这里只放头图渐变。
abstract final class AppDataLook {
  /// 头图的渐变：从深一档的品牌紫到浅一档。
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5A47E6), Color(0xFF715EFE), Color(0xFF9A8BFF)],
    stops: [0, 0.55, 1],
  );

  /// 头图上胶囊、玻璃钮的半透明白底。
  static const glassFill = Color(0x29FFFFFF);

  /// 进度环的轨道。
  static const ringTrack = Color(0x38FFFFFF);

  /// 「先处理 / 下一步」白卡的投影。
  static const focusShadow = BoxShadow(
    color: Color(0x33251A8C),
    blurRadius: 24,
    offset: Offset(0, 10),
  );

  /// 头图三栏在此宽度以下收窄。
  static const narrowBreakpoint = 780.0;

  static const narrowRingSize = 104.0;
  static const wideRingSize = 120.0;
  static const narrowFocusWidth = 264.0;
  static const wideFocusWidth = 316.0;
}
