import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import 'admissions_parts.dart';

/// 首屏的「下一位要联系」：今天最该先联系的那位，写清怎么联系、要做什么、还能沟通几次，
/// 带这一屏唯一的主按钮。
class AdmissionsNextUp extends StatelessWidget {
  const AdmissionsNextUp({
    required this.lead,
    required this.today,
    required this.onOpen,
    super.key,
  });

  final AdmissionsLead lead;
  final String today;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final when = admissionsWhenText(lead.nextFollowUp, today);
    final contact = admissionsContactLine(lead);
    final todo = lead.nextAction.isEmpty
        ? admissionsRoundLabel(lead.usedRounds + 1)
        : lead.nextAction;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                lead.overdue
                    ? '下一位要联系 · 已超时，原定 $when'
                    : '下一位要联系 · 约好 $when',
                style: AppText.caption12.copyWith(
                  color: lead.overdue
                      ? AppColors.danger
                      : AppColors.textTertiary,
                ),
              ),
              const SizedBox(height: AppSpace.s4),
              Text.rich(
                TextSpan(
                  text: lead.name,
                  style: AppText.title24,
                  children: [
                    TextSpan(
                      text: '  ${admissionsLeadBrief(lead)}',
                      style: AppText.body13,
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (contact.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s4),
                Text(contact, style: AppText.body14),
              ],
              const SizedBox(height: AppSpace.s8),
              Text.rich(
                TextSpan(
                  text: '要做的事  ',
                  style: AppText.caption12,
                  children: [TextSpan(text: todo, style: AppText.body14)],
                ),
                maxLines: 2,
              ),
              const SizedBox(height: AppSpace.s4),
              Text(admissionsRoundsText(lead), style: AppText.caption12),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.s16),
        AppButton(label: '去跟进', onTap: onOpen),
      ],
    );
  }
}
