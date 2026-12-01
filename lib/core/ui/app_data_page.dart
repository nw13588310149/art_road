import 'package:flutter/material.dart';

import '../widgets/app_refresh_indicator.dart';
import 'app_colors.dart';
import 'app_spacing.dart';

/// 数据页可选脚手架：铺在外壳底色上，支持下拉刷新与统一竖向间距。
///
/// 不强制每页使用——今日由外壳提供底色，全校学情可自选 ColoredBox。
class AppDataPageScaffold extends StatelessWidget {
  const AppDataPageScaffold({
    required this.children,
    this.onRefresh,
    this.gap = AppSpace.s16,
    this.padding,
    this.paintPage = true,
    this.controller,
    super.key,
  });

  /// 自上而下的内容块；块之间自动插入 [gap]。
  final List<Widget> children;

  /// 有值时包一层 [AppRefreshIndicator]。
  final Future<void> Function()? onRefresh;

  /// 内容块间距，默认 16。
  final double gap;

  final EdgeInsetsGeometry? padding;
  final ScrollController? controller;

  /// 是否自己铺 [AppColors.page]；今日在 `_routesWithOwnSurface` 里时可关。
  final bool paintPage;

  @override
  Widget build(BuildContext context) {
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: gap),
          children[i],
        ],
      ],
    );
    Widget body = SingleChildScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(
        parent: ClampingScrollPhysics(),
      ),
      padding: padding,
      child: column,
    );
    final refresh = onRefresh;
    if (refresh != null) {
      body = AppRefreshIndicator(onRefresh: refresh, child: body);
    }
    if (!paintPage) return body;
    return ColoredBox(color: AppColors.page, child: body);
  }
}
