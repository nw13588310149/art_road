import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/toolbox_catalog.dart';
import '../data/toolbox_image_source.dart';
import '../state/countdown_controller.dart';
import '../state/toolbox_image_controller.dart';
import 'widgets/tool_panel.dart';
import 'widgets/toolbox_samples.dart';

/// 画室工具箱首页：与「今日工作」同一套数据页版式——渐变头图、四张数字卡、
/// 左栏三组工具、右栏当前画作与示例。工具画布页仍走 [AppCanvasLayout]，不经这里。
class ToolboxHome extends ConsumerWidget {
  const ToolboxHome({
    required this.onOpen,
    required this.onBack,
    this.showTitle = true,
    super.key,
  });

  final ValueChanged<ArtTool> onOpen;
  final VoidCallback? onBack;

  /// 全局工作台自己包了底板时不再自铺 [AppColors.page]。
  final bool showTitle;

  static const double _gap = AppSpace.s16;

  /// 主栏窄于这个宽度时工具排成一列。
  static const double _twoColumnWidth = 460;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(toolboxImageControllerProvider);
    final controller = ref.read(toolboxImageControllerProvider.notifier);
    final image = state.image;
    final analysisCount = ArtToolGroup.analysis.tools.length;
    final practiceCount = ArtToolGroup.practice.tools.length;
    final examCount = ArtToolGroup.exam.tools.length;
    final totalTools = ArtTool.values.length;
    final hasImage = image != null;
    final featured = toolboxSamples.firstWhere(
      (sample) => sample.featured,
      orElse: () => toolboxSamples.first,
    );

    return AppDataPageScaffold(
      paintPage: showTitle,
      gap: _gap,
      children: [
        _ToolboxHero(
          image: image,
          loading: state.loading,
          totalTools: totalTools,
          onBack: onBack,
          onOpenValue: () => onOpen(ArtTool.value),
          onUpload: state.loading ? null : controller.pickFromAlbum,
          onSample: state.loading ? null : () => controller.loadSample(featured),
        ),
        AppDataTiles(
          items: [
            AppDataTile(
              label: ArtToolGroup.analysis.label,
              value: '$analysisCount',
              unit: '项',
              caption: ArtToolGroup.analysis.description,
              icon: Icons.visibility_outlined,
              tint: AppDataTint.purple,
              onTap: () => onOpen(ArtTool.value),
            ),
            AppDataTile(
              label: ArtToolGroup.practice.label,
              value: '$practiceCount',
              unit: '项',
              caption: ArtToolGroup.practice.description,
              icon: Icons.fitness_center_outlined,
              tint: AppDataTint.teal,
              onTap: () => onOpen(ArtTool.quickSketch),
            ),
            AppDataTile(
              label: ArtToolGroup.exam.label,
              value: '$examCount',
              unit: '项',
              caption: ArtToolGroup.exam.description,
              icon: Icons.event_available_outlined,
              tint: AppDataTint.amber,
              onTap: () => onOpen(ArtTool.countdown),
            ),
            AppDataTile(
              label: '当前画作',
              value: hasImage ? '1' : '0',
              unit: '张',
              caption: hasImage ? image.label : '未选择，仅本机处理',
              icon: hasImage
                  ? Icons.image_outlined
                  : Icons.add_photo_alternate_outlined,
              tint: AppDataTint.blue,
              ratio: hasImage ? 1 : 0,
              onTap: state.loading ? null : controller.pickFromAlbum,
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, box) {
            final sideWidth = box.maxWidth >= 900 ? 340.0 : 300.0;
            final stacked = box.maxWidth < sideWidth + _twoColumnWidth;
            final tools = AppCard(
              title: '全部工具',
              subtitle: '看画分析、练习训练与备考助手，点一行打开',
              child: _ToolSections(onOpen: onOpen),
            );
            final painting = AppCard(
              title: '当前画作',
              subtitle: '看画分析共用，图片只在本机处理',
              child: _PaintingBody(
                image: image,
                loading: state.loading,
                analysisCount: analysisCount,
                onUpload: state.loading ? null : controller.pickFromAlbum,
                onSample: state.loading ? null : controller.loadSample,
              ),
            );
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  painting,
                  const SizedBox(height: _gap),
                  tools,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: tools),
                const SizedBox(width: _gap),
                SizedBox(width: sideWidth, child: painting),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// 渐变头图：标题、本地处理摘要、已选画作环，以及下一步焦点卡。
class _ToolboxHero extends StatelessWidget {
  const _ToolboxHero({
    required this.image,
    required this.loading,
    required this.totalTools,
    required this.onBack,
    required this.onOpenValue,
    required this.onUpload,
    required this.onSample,
  });

  final ToolboxImage? image;
  final bool loading;
  final int totalTools;
  final VoidCallback? onBack;
  final VoidCallback onOpenValue;
  final VoidCallback? onUpload;
  final VoidCallback? onSample;

  @override
  Widget build(BuildContext context) {
    final hasImage = image != null;
    final summary = hasImage ? image!.label : '本地处理，不上传';
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Semantics(
          container: true,
          label: '画室工具箱',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const AppDataHeroPill(
                    icon: Icons.phonelink_lock_outlined,
                    label: '本地处理',
                  ),
                  if (onBack != null) ...[
                    const SizedBox(width: AppSpace.s8),
                    AppDataGlassIconButton(
                      icon: Icons.arrow_back_rounded,
                      label: '返回',
                      onTap: onBack!,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpace.s12),
              Text(
                '画室工具箱',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.title24.copyWith(color: AppColors.onBrand),
              ),
              const SizedBox(height: AppSpace.s4),
              Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.body14.copyWith(
                  color: AppColors.onBrand.withValues(alpha: 0.86),
                ),
              ),
              const SizedBox(height: AppSpace.s12),
              AppDataHeroPill(
                icon: Icons.handyman_outlined,
                label: '$totalTools 个工具',
              ),
            ],
          ),
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: hasImage ? '已选画作' : '示例 / 上传',
          primary: hasImage ? '1' : '0',
          secondary: ' / 1',
          ratio: hasImage ? 1 : 0,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel: hasImage
              ? '已选画作 ${image!.label}'
              : '尚未选择画作，可上传或选示例',
        ),
        focus: (_) {
          if (hasImage) {
            return AppDataFocusCard(
              tag: '下一步',
              icon: Icons.contrast_outlined,
              tint: AppDataTint.purple,
              title: '打开明度检查',
              reason: image!.label,
              primaryLabel: '去检查',
              onPrimary: onOpenValue,
              secondaryLabel: '换图',
              onSecondary: onUpload,
            );
          }
          if (loading) {
            return const AppDataFocusCard(
              empty: true,
              icon: Icons.hourglass_top_rounded,
              tint: AppDataTint.blue,
              title: '正在载入画作',
              reason: '载入完成后可打开看画分析工具',
            );
          }
          return AppDataFocusCard(
            tag: '先选画作',
            icon: Icons.add_photo_alternate_outlined,
            tint: AppDataTint.blue,
            title: '上传图片或选示例',
            reason: '看画分析共用一张，仅本机处理',
            primaryLabel: '上传图片',
            onPrimary: onUpload,
            secondaryLabel: '选示例',
            onSecondary: onSample,
          );
        },
      ),
    );
  }
}

/// 三组工具：分区标题写组名和一句用途，下面每个工具一行，两列排开。
class _ToolSections extends ConsumerWidget {
  const _ToolSections({required this.onOpen});

  final ValueChanged<ArtTool> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final next = ref.watch(countdownControllerProvider).nextUpcoming(now);
    final days = next?.daysLeftFrom(now);
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= ToolboxHome._twoColumnWidth ? 2 : 1;
        Widget rowOf(ArtTool tool) => tool == ArtTool.countdown && next != null
            ? _ToolRow(
                tool: tool,
                description: next.name,
                trailing: _DaysLeft(days: days!),
                onTap: () => onOpen(tool),
              )
            : _ToolRow(
                tool: tool,
                description: tool.description,
                onTap: () => onOpen(tool),
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, group) in ArtToolGroup.values.indexed) ...[
              if (index > 0) const SizedBox(height: AppSpace.s24),
              AppSectionTitle(title: group.label, note: group.description),
              const SizedBox(height: AppSpace.s4),
              for (var i = 0; i < group.tools.length; i += columns)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) const SizedBox(width: AppSpace.s24),
                        Expanded(
                          child: i + c < group.tools.length
                              ? rowOf(group.tools[i + c])
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// 一个工具：图标、名称和一句用途，右边可有一个短标注，行尾浅灰箭头。
class _ToolRow extends StatelessWidget {
  const _ToolRow({
    required this.tool,
    required this.description,
    required this.onTap,
    this.trailing,
  });

  final ArtTool tool;
  final String description;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      semanticLabel: '${tool.label}，$description',
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.lineSoft)),
        ),
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 36,
                child: Icon(
                  toolIconOf(tool),
                  size: 20,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: AppSpace.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tool.label, style: AppText.body14Strong),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body13,
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpace.s8),
                trailing!,
              ],
              const SizedBox(width: AppSpace.s4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textPlaceholder,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 下一场考试还有几天：首页里唯一会变的数，用数字字体写在行尾。
class _DaysLeft extends StatelessWidget {
  const _DaysLeft({required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    if (days == 0) {
      return Text('今天', style: AppText.body14Strong);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$days', style: AppText.number(size: 20)),
          TextSpan(text: ' 天', style: AppText.caption12),
        ],
      ),
    );
  }
}

/// 首页工具行的图标：统一用线性的一套（目录里的图标给随页工具栏用，保持不动）。
IconData toolIconOf(ArtTool tool) => switch (tool) {
  ArtTool.value => Icons.contrast_outlined,
  ArtTool.blur => Icons.blur_on_outlined,
  ArtTool.simplify => Icons.palette_outlined,
  ArtTool.temperature => Icons.thermostat_outlined,
  ArtTool.edges => Icons.gesture_outlined,
  ArtTool.mirror => Icons.flip_outlined,
  ArtTool.color => Icons.colorize_outlined,
  ArtTool.measure => Icons.straighten_outlined,
  ArtTool.grid => Icons.grid_4x4_outlined,
  ArtTool.perspective => Icons.view_in_ar_outlined,
  ArtTool.portrait => Icons.face_outlined,
  ArtTool.quickSketch => Icons.timer_outlined,
  ArtTool.figure => Icons.accessibility_new_outlined,
  ArtTool.valueOrder => Icons.gradient_outlined,
  ArtTool.countdown => Icons.event_available_outlined,
  ArtTool.score => Icons.calculate_outlined,
  ArtTool.checklist => Icons.checklist_outlined,
};

/// 右栏：当前画作预览、上传，以及示例网格。
class _PaintingBody extends StatelessWidget {
  const _PaintingBody({
    required this.image,
    required this.loading,
    required this.analysisCount,
    required this.onUpload,
    required this.onSample,
  });

  final ToolboxImage? image;
  final bool loading;
  final int analysisCount;
  final VoidCallback? onUpload;
  final ValueChanged<ToolboxSample>? onSample;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (image != null) ...[
          _CurrentPainting(image: image!),
          const SizedBox(height: AppSpace.s12),
          Text(image!.label, style: AppText.body14Strong),
          Text(
            '看画分析的 $analysisCount 个工具共用这张画，图片只在本机处理。',
            style: AppText.caption12,
          ),
        ] else if (loading)
          AppImageTile.frame(
            aspectRatio: 4 / 3,
            child: const ColoredBox(
              color: AppColors.canvas,
              child: Center(child: AppLoadingIndicator(size: 32)),
            ),
          )
        else
          Text(
            '先选一张画。看画分析的 $analysisCount 个工具共用它，上传自己的作品，或点下面的示例。图片只在本机处理。',
            style: AppText.body13,
          ),
        ToolInlineAction(
          label: '上传图片',
          icon: Icons.upload_rounded,
          onTap: onUpload,
        ),
        const SizedBox(height: AppSpace.s16),
        const AppSectionTitle(title: '示例画作'),
        const SizedBox(height: AppSpace.s12),
        SampleGrid(
          samples: toolboxSamples,
          current: image?.label,
          onTap: onSample,
        ),
      ],
    );
  }
}

/// 当前画作：按原比例完整显示，最高 240，四周是中性灰的画框底。
class _CurrentPainting extends StatelessWidget {
  const _CurrentPainting({required this.image});

  final ToolboxImage image;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final height = math.min(240.0, box.maxWidth / image.aspectRatio);
        return AppImageTile.frame(
          child: ColoredBox(
            color: AppColors.canvas,
            child: SizedBox(
              width: box.maxWidth,
              height: height,
              child: RawImage(
                image: image.image,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
        );
      },
    );
  }
}
