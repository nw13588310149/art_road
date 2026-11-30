import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import 'admissions_parts.dart';

/// 选了某个沟通结果、保存之后会怎样。[lastRound] 是这一轮的最后一次。
String admissionsOutcomeHint(String outcome, {required bool lastRound}) {
  const pool = '这是这一轮最后一次沟通，保存后线索会进入公共池，其他老师可以认领。';
  return switch (outcome) {
    '已报名' => '保存后登记为成交，这条线索就结束了。',
    '无效' => '号码打不通、已在别处报名这类情况。保存后线索结束，不再提醒。',
    '暂缓' => '家长暂时不考虑。到下面选的时间会提醒你回访。',
    '已约到访' => lastRound ? pool : '家长答应来校区看看或试听。到访那天会出现在「今天要联系」里。',
    _ => lastRound ? pool : '约好下次联系的时间，到时会出现在「今天要联系」里。',
  };
}

/// 抽屉最上面一行：阶段和接下来什么时候联系。
class AdmissionsStatusLine extends StatelessWidget {
  const AdmissionsStatusLine({
    required this.lead,
    required this.today,
    super.key,
  });

  final AdmissionsLead lead;
  final String today;

  @override
  Widget build(BuildContext context) {
    final when = admissionsWhenText(lead.nextFollowUp, today);
    final note = switch (lead.stage) {
      'won' => '${admissionsWhenText(lead.closedAt, today)} 成交',
      'invalid' => lead.note.isEmpty ? '已标记无效' : lead.note,
      'pool' => '沟通 $admissionsMaxRounds 次仍未报名，等待认领',
      'paused' => when.isEmpty ? '暂缓跟进' : '$when 回访',
      _ when lead.overdue => '联系时间已超时，原定 $when',
      _ => when.isEmpty ? '还没有约下次联系' : '下次联系 $when',
    };
    return Row(
      children: [
        AppStatusTag(
          label: admissionsStageLabel(lead.stage),
          tone: switch (lead.stage) {
            'won' => AppTone.success,
            'pool' => AppTone.warning,
            _ when lead.overdue => AppTone.warning,
            _ => AppTone.neutral,
          },
        ),
        const SizedBox(width: AppSpace.s12),
        Expanded(
          child: Text(
            note,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.body13,
          ),
        ),
      ],
    );
  }
}

/// 跟进流程：采单 → 沟通 → 成交；三次未成交落在公共池。
class AdmissionsFlow extends StatelessWidget {
  const AdmissionsFlow({required this.lead, super.key});

  final AdmissionsLead lead;

  @override
  Widget build(BuildContext context) {
    final labels = lead.inPool
        ? const ['采单', '沟通', '公共池']
        : const ['采单', '沟通', '成交'];
    final done = switch (lead.stage) {
      'won' || 'invalid' || 'pool' => 3,
      _
          when lead.communicationCount > 0 ||
              lead.stage == 'following' ||
              lead.stage == 'visit' =>
        2,
      _ => 1,
    };
    final current = lead.closed || lead.stage == 'paused' || lead.inPool
        ? -1
        : done;
    return Semantics(
      label: '跟进流程：${labels.take(done).join('、')}已完成',
      excludeSemantics: true,
      child: Row(
        children: [
          for (final (index, label) in labels.indexed) ...[
            if (index > 0)
              Expanded(
                child: Container(
                  height: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: index < done ? AppColors.ink : AppColors.line,
                ),
              ),
            _FlowStep(
              label: label,
              done: index < done,
              current: index == current,
            ),
          ],
        ],
      ),
    );
  }
}

class _FlowStep extends StatelessWidget {
  const _FlowStep({
    required this.label,
    required this.done,
    required this.current,
  });

  final String label;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: done ? AppColors.ink : AppColors.surface,
            border: done
                ? null
                : Border.all(
                    color: current ? AppColors.ink : AppColors.line,
                    width: current ? 1.5 : 1,
                  ),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
              : null,
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          label,
          style: current
              ? AppText.caption12Strong.copyWith(color: AppColors.ink)
              : AppText.caption12.copyWith(
                  color: done ? AppColors.textSecondary : AppColors.textTertiary,
                ),
        ),
      ],
    );
  }
}

/// 学生的情况：年级学校、想学什么、从哪来、谁在跟进。家长和电话在抽屉标题下面。
class AdmissionsLeadInfo extends StatelessWidget {
  const AdmissionsLeadInfo({required this.lead, required this.today, super.key});

  final AdmissionsLead lead;
  final String today;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      (
        '年级学校',
        [lead.grade, lead.school].where((t) => t.isNotEmpty).join(' · '),
      ),
      (
        '想学',
        [lead.subject, lead.campus].where((t) => t.isNotEmpty).join(' · '),
      ),
      ('来源', lead.source),
      ('录入时间', admissionsWhenText(lead.createdAt, today)),
      ('负责老师', lead.owner.isEmpty ? '公共池 · 待认领' : lead.owner),
      if (lead.note.isNotEmpty && lead.stage != 'invalid') ('备注', lead.note),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value) in rows)
          if (value.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 72,
                    child: Text(label, style: AppText.body13),
                  ),
                  Expanded(child: Text(value, style: AppText.body14)),
                ],
              ),
            ),
      ],
    );
  }
}

/// 记过的一次沟通：序号、时间、摘要、结果和当时约定的下一步。
class AdmissionsRoundRecord extends StatelessWidget {
  const AdmissionsRoundRecord({
    required this.round,
    required this.record,
    required this.today,
    super.key,
  });

  final int round;
  final AdmissionsCommunication record;
  final String today;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.ink,
            ),
            child: Text(
              '$round',
              style: AppText.caption12Strong.copyWith(
                color: Colors.white,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        record.purpose.isNotEmpty
                            ? record.purpose
                            : admissionsRoundLabel(round),
                        style: AppText.body14Strong,
                      ),
                    ),
                    Text(
                      admissionsWhenText(record.createdAt, today),
                      style: AppText.caption12,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.s4),
                Text(record.summary, style: AppText.body14),
                const SizedBox(height: AppSpace.s4),
                Text(
                  [
                    '结果：${record.outcome}',
                    if (record.nextAction.isNotEmpty)
                      '下一步：${record.nextAction}',
                  ].join(' · '),
                  style: AppText.caption12,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 三次沟通的进度：三个 10 的圆，用过的墨色实心，下一次墨色描边，其余浅灰描边。
class AdmissionsRoundDots extends StatelessWidget {
  const AdmissionsRoundDots({required this.used, super.key});

  final int used;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < admissionsMaxRounds; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < used ? AppColors.ink : AppColors.surface,
              border: i < used
                  ? null
                  : Border.all(
                      color: i == used ? AppColors.ink : AppColors.line,
                      width: i == used ? 1.5 : 1,
                    ),
            ),
          ),
        ],
      ],
    );
  }
}
