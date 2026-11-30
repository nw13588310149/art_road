import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';
import 'admissions_next_up.dart';
import 'admissions_parts.dart';
import 'admissions_side_panel.dart';

/// 主栏：按当前页签显示。
/// - 今天要联系：最先联系的那位（[hero]）单独放在最上面，下面是今天还要联系的其他人；
/// - 全部线索：按「该什么时候联系」分组，分区标题右边可以按阶段细分；
/// - 公共池：沟通三次仍未报名、等待认领的线索。
class AdmissionsLeadList extends ConsumerWidget {
  const AdmissionsLeadList({
    required this.overview,
    required this.filter,
    required this.teacher,
    required this.hero,
    required this.onOpen,
    required this.onCreate,
    required this.onClearSearch,
    required this.onShowAll,
    super.key,
  });

  final AdmissionsOverview overview;
  final AdmissionsFilter filter;
  final bool teacher;
  final AdmissionsLead? hero;
  final ValueChanged<String> onOpen;
  final VoidCallback onCreate;
  final VoidCallback onClearSearch;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = [
      for (final lead in ref.watch(visibleAdmissionsLeadsProvider))
        if (lead.id != hero?.id) lead,
    ];
    final stage = filter.stage;
    final keyword = filter.keyword.trim();
    final children = <Widget>[];

    if (!teacher && stage != 'pool' && overview.owners.isNotEmpty) {
      children.addAll([
        const AppSectionTitle(title: '招生老师', note: '沟通次数按近 7 天统计'),
        const SizedBox(height: AppSpace.s4),
        AdmissionsOwnerTable(owners: overview.owners),
        const _Gap(),
      ]);
    }

    if (hero case final lead?) {
      children.addAll([
        AdmissionsNextUp(
          lead: lead,
          today: overview.date,
          onOpen: () => onOpen(lead.id),
        ),
        const _Gap(),
      ]);
    }

    final (title, note) = switch (stage) {
      'due' when hero != null => (
        rows.isEmpty ? '今天只剩这一位' : '今天还要联系 ${rows.length} 位',
        rows.isEmpty ? '联系完记下这次沟通，就完成了今天的跟进' : '按约定时间排，超时的在前',
      ),
      'due' => ('今天要联系', '超时的和约好今天联系的'),
      'pool' => (
        '公共池',
        '沟通 $admissionsMaxRounds 次仍未报名的线索，认领后可以再沟通 $admissionsMaxRounds 次',
      ),
      _ => ('全部线索', '${rows.length} 条 · 点一条查看沟通记录'),
    };
    final grouped = stage != 'due' && stage != 'pool';
    children.add(
      AppSectionTitle(
        title: title,
        note: note,
        trailing: grouped
            ? _StageMenu(overview: overview, stage: stage)
            : null,
      ),
    );

    if (rows.isEmpty) {
      if (hero == null) children.add(_empty(stage, keyword));
    } else if (grouped) {
      AdmissionsGroup? current;
      for (final lead in rows) {
        final group = admissionsGroupOf(lead);
        if (group != current) {
          current = group;
          children.add(
            AdmissionsGroupTitle(
              group: group,
              count: rows.where((l) => admissionsGroupOf(l) == group).length,
            ),
          );
        }
        children.addAll([
          const AppRule(),
          AdmissionsLeadRow(
            lead: lead,
            today: overview.date,
            onTap: () => onOpen(lead.id),
          ),
        ]);
      }
      children.add(const AppRule());
    } else {
      children.add(const SizedBox(height: AppSpace.s8));
      for (final lead in rows) {
        children.addAll([
          const AppRule(),
          AdmissionsLeadRow(
            lead: lead,
            today: overview.date,
            onTap: () => onOpen(lead.id),
          ),
        ]);
      }
      children.add(const AppRule());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _empty(String stage, String keyword) {
    final (title, description, action, onAction) = switch (stage) {
      _ when keyword.isNotEmpty => (
        '没有找到与「$keyword」相关的线索',
        '换个学生姓名、家长称呼或手机号再搜。',
        '清除搜索',
        onClearSearch,
      ),
      _ when overview.total == 0 => (
        '还没有线索',
        teacher
            ? '开放日、线上咨询、转介绍留下的联系方式，录进来就会出现在这里。'
            : '招生老师录入的线索会出现在这里。',
        teacher ? '新增线索' : null,
        teacher ? onCreate : null,
      ),
      'due' => (
        '今天要联系的都联系完了',
        '新录入的线索和约好的回访，到时间会出现在这里。',
        '看全部线索',
        onShowAll,
      ),
      'pool' => (
        '公共池是空的',
        '沟通 $admissionsMaxRounds 次仍未报名的线索会放到这里，等其他老师认领。',
        null,
        null,
      ),
      _ => (
        '没有「${admissionsStageLabel(stage)}」的线索',
        '换个阶段看看。',
        '看全部阶段',
        onShowAll,
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 40, bottom: 24),
      child: AppEmptyState(
        icon: Icons.person_search_outlined,
        title: title,
        description: description,
        actionLabel: action,
        onAction: onAction,
      ),
    );
  }
}

/// 「全部线索」右边的阶段细分：写出当前阶段，点开菜单选。公共池有自己的页签，不在这里。
class _StageMenu extends ConsumerWidget {
  const _StageMenu({required this.overview, required this.stage});

  final AdmissionsOverview overview;
  final String stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final label = stage.isEmpty ? '全部阶段' : admissionsStageLabel(stage);
    return Transform.translate(
      offset: const Offset(12, 0),
      child: Builder(
        builder: (anchor) => AppPlainButton(
          label: label,
          icon: Icons.filter_list_rounded,
          semanticLabel: '按阶段筛选，当前$label',
          onTap: () async {
            final picked = await showAppMenu<String>(
              context: anchor,
              width: 160,
              selected: stage,
              items: [
                AppMenuItem(value: '', label: '全部阶段 ${overview.total}'),
                for (final (value, name) in admissionsStages)
                  if (value != 'pool')
                    AppMenuItem(
                      value: value,
                      label: '$name ${overview.byStage[value] ?? 0}',
                    ),
              ],
            );
            if (picked != null) {
              ref.read(admissionsFilterProvider.notifier).setStage(picked);
            }
          },
        ),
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
