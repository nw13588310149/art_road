import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/art/art_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../data/artwork_models.dart';
import '../../data/artwork_rules.dart';
import '../../state/artwork_review_controller.dart';
import '../../state/principal_artwork_actions_controller.dart';
import 'artwork_widgets.dart';

/// 点评工作台面板最上面：出处、作品说明、几位任课老师的进度，已出分时写最终得分。
///
/// 作品名、学生姓名和学号已经在页头，这里不再重复。
class ArtworkReviewHead extends StatelessWidget {
  const ArtworkReviewHead({required this.detail, super.key});

  final ArtworkDetail detail;

  @override
  Widget build(BuildContext context) {
    final work = detail.work;
    final myId = detail.myReview?.teacherId;
    final finalScore = work.finalScore;
    final source = <String>[
      if (work.organizationName.isNotEmpty) work.organizationName,
      work.subject.isEmpty ? '作品' : work.subject,
      '绘于 ${ArtworkRules.dateText(work.drawingDate)}',
      if (work.createTime.isNotEmpty)
        '提交于 ${ArtworkRules.shortTime(work.createTime)}',
    ].join(' · ');
    final teachers = [
      for (final teacher in detail.teachers)
        '${teacher.teacherName}${teacher.teacherId == myId ? '（我）' : ''}'
            ' ${teacher.reviewed ? '已点评' : '待点评'}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(source, style: AppText.caption12),
        if (work.description.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          Text(work.description, style: AppText.body13),
        ],
        if (teachers.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          Text('任课老师：${teachers.join('、')}', style: AppText.caption12),
        ],
        if (work.reviewed && finalScore != null) ...[
          const SizedBox(height: AppSpace.s16),
          Text('最终得分', style: AppText.caption12),
          const SizedBox(height: AppSpace.s4),
          ArtworkScore(score: finalScore, maxScore: work.maxScore, size: 24),
        ],
      ],
    );
  }
}

/// 其他老师的点评：保存自己的点评前只显示是否已点评。
class ArtworkOtherReviews extends StatelessWidget {
  const ArtworkOtherReviews({required this.detail, super.key});

  final ArtworkDetail detail;

  @override
  Widget build(BuildContext context) {
    final others = artworkReviewsByTime(detail.otherReviews);
    if (!detail.work.myReviewed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4),
            child: Text('保存你的点评后，即可查看其他老师的分数与评语', style: AppText.caption12),
          ),
          for (final review in others) _PendingTeacherRow(review: review),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < others.length; i++) ...[
          if (i > 0) const AppRule(),
          if (others[i].visible)
            ArtworkReviewCard(review: others[i])
          else
            _PendingTeacherRow(review: others[i]),
        ],
      ],
    );
  }
}

class _PendingTeacherRow extends StatelessWidget {
  const _PendingTeacherRow({required this.review});

  final ArtworkReview review;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: Text('${review.teacherName}老师', style: AppText.body14),
          ),
          Text(review.reviewed ? '已点评' : '待点评', style: AppText.caption12),
        ],
      ),
    );
  }
}

/// 校长点评与推优：评分、点评和提交；推优是次要操作。
class ArtworkPrincipalActions extends ConsumerWidget {
  const ArtworkPrincipalActions({
    required this.detail,
    required this.artworkId,
    required this.commentController,
    required this.scoreController,
    super.key,
  });

  final ArtworkDetail detail;
  final String artworkId;
  final TextEditingController commentController;
  final TextEditingController scoreController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(principalArtworkActionsProvider(artworkId));
    final actions = ref.read(
      principalArtworkActionsProvider(artworkId).notifier,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (detail.canComment) ...[
          AppInputField(
            controller: scoreController,
            label: '校长评分（可选）',
            hint: '0–${ArtworkRules.displayScore(detail.work.maxScore)}',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          AppInputField(
            controller: commentController,
            hint: '写下校长点评',
            multiline: true,
            minLines: 2,
            maxLines: 4,
          ),
          const SizedBox(height: AppSpace.s8),
          AppButton(
            label: '提交校长点评',
            expand: true,
            onTap: busy
                ? null
                : () async {
                    final rawScore = scoreController.text.trim();
                    final score = double.tryParse(rawScore);
                    if (rawScore.isNotEmpty &&
                        (score == null ||
                            !score.isFinite ||
                            score < 0 ||
                            score > detail.work.maxScore)) {
                      AppToast.showError(context, '请填写有效的校长评分');
                      return;
                    }
                    final error = await actions.comment(
                      commentController.text,
                      score: score,
                    );
                    if (!context.mounted) {
                      return;
                    }
                    if (error != null) {
                      AppToast.showError(context, error);
                    } else {
                      AppToast.showSuccess(context, '校长点评已提交');
                      commentController.clear();
                      scoreController.clear();
                      await ref
                          .read(
                            artworkReviewControllerProvider(artworkId).notifier,
                          )
                          .load();
                    }
                  },
          ),
        ],
        if (detail.canFeature) ...[
          const SizedBox(height: AppSpace.s4),
          Align(
            alignment: Alignment.centerLeft,
            child: Transform.translate(
              offset: const Offset(-AppSpace.s12, 0),
              child: AppPlainButton(
                label: detail.work.featured ? '取消推优' : '推优到优秀作品墙',
                icon: detail.work.featured
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                onTap: busy
                    ? null
                    : () async {
                        final error = await actions.setFeatured(
                          !detail.work.featured,
                        );
                        if (!context.mounted) {
                          return;
                        }
                        if (error != null) {
                          AppToast.showError(context, error);
                        } else {
                          AppToast.showSuccess(
                            context,
                            detail.work.featured ? '已取消推优' : '已推优',
                          );
                          await ref
                              .read(
                                artworkReviewControllerProvider(
                                  artworkId,
                                ).notifier,
                              )
                              .load();
                        }
                      },
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// 面板里的选项胶囊（点评标签、分项等级）：细描边、13 号二级文字；选中的换成
/// `canvas` 浅灰底、墨色粗体加对勾，不用品牌紫。看得见的高 32，点击区域 44。
class ArtworkChoicePill extends StatelessWidget {
  const ArtworkChoicePill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: semanticLabel ?? label,
      child: SizedBox(
        height: 44,
        child: Center(
          widthFactor: 1,
          child: Container(
            height: 32,
            constraints: const BoxConstraints(minWidth: 36),
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s12),
            decoration: BoxDecoration(
              color: selected ? AppColors.canvas : null,
              borderRadius: AppRadius.brPill,
              border: Border.all(
                color: selected ? AppColors.canvas : AppColors.line,
              ),
            ),
            child: ExcludeSemantics(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    const Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: AppColors.ink,
                    ),
                    const SizedBox(width: 2),
                  ],
                  Text(
                    label,
                    style: selected
                        ? AppText.body13.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w600,
                          )
                        : AppText.body13,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 批注颜色：白底圆角小方块里一个色点，选中时 2 像素墨色描边。点击区域 44。
class ArtworkPenColorButton extends StatelessWidget {
  const ArtworkPenColorButton({
    required this.color,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = ArtColors.fromHex(color);
    return AppPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: '批注颜色',
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.br8,
              border: Border.all(
                color: selected ? AppColors.ink : AppColors.line,
                width: selected ? 2 : 1,
              ),
            ),
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(color: tone, shape: BoxShape.circle),
            ),
          ),
        ),
      ),
    );
  }
}

/// 批注笔画粗细：圆点大小表示粗细，选中时 2 像素墨色描边。点击区域 44。
class ArtworkPenWidthButton extends StatelessWidget {
  const ArtworkPenWidthButton({
    required this.width,
    required this.color,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final double width;
  final String color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dot = 4 + width * 1.6;
    return AppPressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: '笔画粗细',
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.br8,
              border: Border.all(
                color: selected ? AppColors.ink : AppColors.line,
                width: selected ? 2 : 1,
              ),
            ),
            child: Container(
              width: dot,
              height: dot,
              decoration: BoxDecoration(
                color: ArtColors.fromHex(color),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
