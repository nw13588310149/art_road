import 'package:flutter/material.dart';

import '../../../../core/art/art_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../data/gallery_models.dart';
import '../../state/gallery_overview.dart';
import 'gallery_widgets.dart';

/// 素材中心头图：最近更新、标题和一句说明、科目胶囊组；中间名师范画占比环，
/// 右边推荐的一幅高分卷（没有时是最新的一幅）。
class GalleryHero extends StatelessWidget {
  const GalleryHero({
    required this.overview,
    required this.subject,
    required this.onSubjectChanged,
    required this.onRefresh,
    required this.onOpen,
    this.onBack,
    super.key,
  });

  static const subjects = <String>['', '素描', '色彩', '速写'];

  /// 概况还没回来时为空，环和焦点卡显示占位。
  final GalleryOverview? overview;
  final String subject;
  final ValueChanged<String> onSubjectChanged;
  final VoidCallback onRefresh;
  final ValueChanged<GalleryWork> onOpen;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final data = overview;
    final latest = data?.latest();
    final total = data?.total ?? 0;
    final master = data?.masterCount ?? 0;
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (onBack != null) ...[
                  AppDataGlassIconButton(
                    icon: Icons.arrow_back_rounded,
                    label: '返回',
                    onTap: onBack!,
                  ),
                  const SizedBox(width: AppSpace.s8),
                ],
                if (latest != null && latest.publishDate.length >= 10) ...[
                  Flexible(
                    child: AppDataHeroPill(
                      icon: Icons.update_rounded,
                      label: '最近更新 ${latest.publishDate.substring(5)}',
                    ),
                  ),
                  const SizedBox(width: AppSpace.s8),
                ],
                AppDataGlassIconButton(
                  icon: Icons.refresh_rounded,
                  label: '刷新素材',
                  onTap: onRefresh,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Text(
              '素材中心',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.title24.copyWith(color: AppColors.onBrand),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              _summary(data),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.body14.copyWith(
                color: AppColors.onBrand.withValues(alpha: 0.86),
              ),
            ),
            const SizedBox(height: AppSpace.s12),
            AppDataHeroTabs<String>(
              semanticLabel: '科目',
              items: [
                for (final item in subjects)
                  AppDataHeroTab(
                    value: item,
                    label: item.isEmpty ? '全部' : item,
                  ),
              ],
              value: subject,
              onChanged: onSubjectChanged,
            ),
          ],
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: '名师范画',
          primary: '$master',
          secondary: ' / $total',
          ratio: total <= 0 ? 0 : master / total,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel: '名师范画 $master 幅，全库 $total 幅',
        ),
        focus: (_) => _focus(data),
      ),
    );
  }

  String _summary(GalleryOverview? data) {
    if (subject.isEmpty || data == null) {
      return '名师范画、联考高分卷和学生优秀作品，点开看点评要点与临摹建议';
    }
    return '$subject ${data.bySubject[subject] ?? 0} 幅，'
        '点开看点评要点，或对比自己的原卷';
  }

  Widget _focus(GalleryOverview? data) {
    if (data == null) {
      return const AppDataFocusCard(
        empty: true,
        icon: Icons.image_outlined,
        tint: AppDataTint.purple,
        title: '正在整理素材',
        reason: '马上为你挑一幅高分卷',
      );
    }
    final exam = data.topExamPaper(subject: subject);
    final work = exam ?? data.latest(subject: subject);
    if (work == null) {
      return const AppDataFocusCard(
        empty: true,
        icon: Icons.image_outlined,
        tint: AppDataTint.purple,
        title: '还没有范画',
        reason: '老师上传范画后会出现在这里',
      );
    }
    final meta = work.isExamPaper && work.score != null
        ? [
            if (work.grade.isNotEmpty) '${work.grade} 档',
            '${formatScore(work.score)} 分',
            work.author,
          ]
        : [gallerySourceLabel(work.source), work.author];
    return AppDataImageFocusCard(
      image: AppImageTile.frame(
        child: ColoredBox(
          color: AppColors.canvas,
          child: AppImage(
            src: work.imageUrl,
            fit: BoxFit.contain,
            placeholder: const ColoredBox(color: AppColors.canvas),
          ),
        ),
      ),
      tag: exam != null ? '推荐高分卷' : '最新',
      title: work.title,
      meta: meta.where((part) => part.isNotEmpty).join(' · '),
      actionLabel: '看这幅',
      onTap: () => onOpen(work),
    );
  }
}
