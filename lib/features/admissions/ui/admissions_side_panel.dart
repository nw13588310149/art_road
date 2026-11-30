import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';

/// 跟进规则，三步；侧栏最上面一节。
const admissionsRules = <String>[
  '新线索录入后，24 小时内完成首次联系。',
  '每次沟通后记下结果和下次联系时间。同一位老师最多沟通 $admissionsMaxRounds 次。',
  '家长报名就登记成交；沟通 $admissionsMaxRounds 次仍未报名，线索进入公共池，其他老师可以认领。',
];

/// 侧栏：跟进规则、转化漏斗、来源渠道、近 7 天。
class AdmissionsSidePanel extends StatelessWidget {
  const AdmissionsSidePanel({required this.overview, super.key});

  final AdmissionsOverview overview;

  @override
  Widget build(BuildContext context) {
    final top = overview.funnel.isEmpty ? 0 : overview.funnel.first.count;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionTitle(title: '跟进规则'),
        const SizedBox(height: AppSpace.s4),
        for (final (index, rule) in admissionsRules.indexed)
          _RuleRow(number: index + 1, text: rule),
        const _Gap(),
        AppSectionTitle(
          title: '转化漏斗',
          note: '线索到成交 ${overview.conversionRate}%',
        ),
        const SizedBox(height: AppSpace.s8),
        for (final (index, step) in overview.funnel.indexed)
          _FunnelRow(
            step: step,
            ratio: top == 0 ? 0 : step.count / top,
            emphasis: index == overview.funnel.length - 1,
          ),
        if (overview.sources.isNotEmpty) ...[
          const _Gap(),
          const AppSectionTitle(title: '来源渠道', note: '成交 / 线索'),
          const SizedBox(height: AppSpace.s4),
          for (final source in overview.sources)
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      source.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body14,
                    ),
                  ),
                  Text(
                    '${source.won} / ${source.total}',
                    style: AppText.number(size: 14),
                  ),
                ],
              ),
            ),
        ],
        const _Gap(),
        const AppSectionTitle(title: '近 7 天'),
        AppStatRow(
          label: '新增线索',
          value: '${overview.weekNewLeads}',
          unit: '条',
        ),
        const AppRule(),
        AppStatRow(
          label: '记录沟通',
          value: '${overview.weekCommunications}',
          unit: '次',
        ),
        const AppRule(),
        AppStatRow(label: '成交', value: '${overview.weekWon}', unit: '人'),
      ],
    );
  }
}

class _RuleRow extends StatelessWidget {
  const _RuleRow({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            margin: const EdgeInsets.only(top: 1),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.line),
            ),
            child: Text(
              '$number',
              style: AppText.caption12Strong.copyWith(height: 1),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(child: Text(text, style: AppText.body13)),
        ],
      ),
    );
  }
}

class _FunnelRow extends StatelessWidget {
  const _FunnelRow({
    required this.step,
    required this.ratio,
    required this.emphasis,
  });

  final AdmissionsFunnelStep step;
  final double ratio;

  /// 最后一级（成交）是这张图的重点，用品牌紫；其余用中性灰。
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(step.label, style: AppText.body14)),
              Text('${step.count}', style: AppText.number(size: 14)),
            ],
          ),
          const SizedBox(height: AppSpace.s4),
          AppProgressBar(
            value: ratio,
            height: 4,
            color: emphasis ? AppColors.brand : AppColors.textPlaceholder,
            trackColor: AppColors.lineSoft,
          ),
        ],
      ),
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
    child: AppRule(),
  );
}

/// 校长看的招生老师工作情况。
class AdmissionsOwnerTable extends StatelessWidget {
  const AdmissionsOwnerTable({required this.owners, super.key});

  final List<AdmissionsOwnerStat> owners;

  @override
  Widget build(BuildContext context) {
    return AppDataTable(
      semanticLabel: '招生老师工作情况',
      columns: const [
        AppTableColumn('招生老师', flex: 2),
        AppTableColumn('负责', numeric: true),
        AppTableColumn('跟进中', numeric: true),
        AppTableColumn('近 7 天沟通', flex: 2, numeric: true),
        AppTableColumn('约到访', numeric: true),
        AppTableColumn('成交', numeric: true),
        AppTableColumn('超时', numeric: true),
      ],
      rows: [
        for (final owner in owners)
          AppTableRow([
            owner.name,
            '${owner.leads}',
            '${owner.open}',
            '${owner.communications}',
            '${owner.visits}',
            '${owner.won}',
            '${owner.overdue}',
          ]),
      ],
    );
  }
}
