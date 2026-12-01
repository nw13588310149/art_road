import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/artwork_models.dart';
import '../../data/artwork_rules.dart';

/// 三类评价身份。人数来自独立评价记录，不以角色数代替点评人数。
///
/// 面板里的一个分区：标题加「任课老师 → 教学组长 → 校长」，三段之间用细线隔开。
class ArtworkReviewSummary extends StatelessWidget {
  const ArtworkReviewSummary({required this.detail, super.key});
  final ArtworkDetail detail;

  @override
  Widget build(BuildContext context) {
    final teachers = detail.reviews.where((review) => review.reviewed).toList();
    final lead = detail.leadReview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '作品点评'),
        Text('任课老师 → 教学组长 → 校长', style: AppText.caption12),
        const SizedBox(height: AppSpace.s12),
        _heading(
          '任课老师',
          '${teachers.length} / ${detail.work.teacherCount} 位已点评',
        ),
        if (teachers.isEmpty) Text('等待任课老师点评', style: AppText.body13),
        for (final review in teachers)
          _score(review.teacherName, review.score, review.maxScore),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpace.s12),
          child: AppRule(),
        ),
        _heading('教学组长', lead?.action.isNotEmpty == true ? '已点评' : '待点评'),
        if (lead?.action.isNotEmpty == true) ...[
          _score(
            lead!.leaderName,
            lead.score ??
                (lead.action == 'KEEP' ? detail.work.finalScore : null),
            detail.work.maxScore,
          ),
          if (lead.content.isNotEmpty || lead.reason.isNotEmpty)
            Text(
              lead.content.isNotEmpty ? lead.content : lead.reason,
              style: AppText.body13,
            ),
        ],
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpace.s12),
          child: AppRule(),
        ),
        _heading('校长', detail.principalComments.isEmpty ? '可查阅与点评' : '已点评'),
        for (final comment in detail.principalComments) ...[
          _score(comment.name, comment.score, detail.work.maxScore),
          Text(comment.content, style: AppText.body13),
        ],
        const SizedBox(height: AppSpace.s12),
        Text('教学参考分采用组长评分；组长未评分时采用任课老师均分。校长评分独立展示。', style: AppText.caption12),
      ],
    );
  }

  Widget _heading(String title, String status) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(child: Text(title, style: AppText.body14Strong)),
        Text(status, style: AppText.caption12),
      ],
    ),
  );

  Widget _score(String name, double? score, double maximum) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(name, style: AppText.body14)),
        if (score == null)
          Text('未评分', style: AppText.caption12)
        else
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: ArtworkRules.displayScore(score),
                  style: AppText.number(size: 16),
                ),
                TextSpan(
                  text: ' / ${ArtworkRules.displayScore(maximum)}',
                  style: AppText.caption12,
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
