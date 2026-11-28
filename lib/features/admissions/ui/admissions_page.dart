import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';
import 'admissions_lead_drawer.dart';
import 'admissions_new_lead_drawer.dart';
import 'admissions_parts.dart';

/// 招生（`/admissions`）：招生老师的「招生工作台」，校长和管理员看到只读的「招生数据」。
///
/// 路由参数（都可省略）：`leadId` 打开这条线索，`stage` 先按阶段筛选（`due` 是今天
/// 要跟进和已超时的），`create: true` 直接打开新增线索。
class AdmissionsPage extends ConsumerStatefulWidget {
  const AdmissionsPage({super.key});

  @override
  ConsumerState<AdmissionsPage> createState() => _AdmissionsPageState();
}

class _AdmissionsPageState extends ConsumerState<AdmissionsPage> {
  final _search = TextEditingController();
  Map<String, dynamic>? _args;
  bool _argsHandled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final raw = ModalRoute.of(context)?.settings.arguments;
    _args ??= raw is Map ? Map<String, dynamic>.from(raw) : const {};
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  AdmissionsFilterController get _filter =>
      ref.read(admissionsFilterProvider.notifier);

  /// 第一次拿到数据后按路由参数筛选、打开线索或新增表单。
  void _handleArgs(AdmissionsOverview overview) {
    if (_argsHandled) return;
    _argsHandled = true;
    final args = _args ?? const {};
    final stage = '${args['stage'] ?? ''}';
    final leadId = '${args['leadId'] ?? ''}';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (stage.isNotEmpty) _filter.setStage(stage);
      if (leadId.isNotEmpty && overview.lead(leadId) != null) {
        _open(leadId);
      } else if (args['create'] == true && overview.canEdit) {
        _create();
      }
    });
  }

  void _open(String leadId) => showAdmissionsLeadDrawer(context, leadId: leadId);

  Future<void> _create() async {
    final id = await showAdmissionsNewLeadDrawer(context);
    if (id == null || !mounted) return;
    _search.clear();
    _filter.clear();
    AppToast.showSuccess(context, '线索已录入，记得在 24 小时内首次联系');
  }

  void _clearSearch() {
    _search.clear();
    _filter.setKeyword('');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(admissionsControllerProvider);
    final overview = async.valueOrNull;
    if (overview != null) _handleArgs(overview);
    final filter = ref.watch(admissionsFilterProvider);
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final teacher = overview?.canEdit ?? role == 'admissionsTeacher';
    final next = ref.watch(nextAdmissionsLeadProvider);
    final showNext = teacher && next != null && !filter.active;
    return AppPageBody(
      builder: (context, wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTitleBar(
            title: teacher ? '招生工作台' : '招生数据',
            caption: overview == null
                ? ''
                : [
                    admissionsDateCaption(overview.date),
                    if (!teacher) '只读',
                  ].where((t) => t.isNotEmpty).join(' · '),
            actions: [
              if (overview != null && overview.total > 0)
                SizedBox(
                  width: wide ? 260 : 220,
                  child: AppSearchField(
                    controller: _search,
                    hint: '搜索学生、家长、电话',
                    onChanged: _filter.setKeyword,
                    onCleared: _clearSearch,
                  ),
                ),
              if (teacher && overview != null) ...[
                const SizedBox(width: AppSpace.s8),
                if (showNext)
                  AppPlainButton(
                    label: '新增线索',
                    icon: Icons.add_rounded,
                    onTap: _create,
                  )
                else
                  AppButton(
                    label: '新增线索',
                    icon: Icons.add_rounded,
                    onTap: _create,
                  ),
              ],
            ],
          ),
          const SizedBox(height: AppSpace.s12),
          if (overview == null)
            async.hasError
                ? Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: AppErrorState(
                      title: '招生数据加载失败',
                      description: '${async.error}',
                      onRetry: ref
                          .read(admissionsControllerProvider.notifier)
                          .load,
                    ),
                  )
                : const _Skeleton()
          else ...[
            _StageFilter(overview: overview, filter: filter),
            if (showNext) ...[
              const SizedBox(height: AppSpace.s16),
              AdmissionsNextUp(
                lead: next,
                others: [
                  for (final lead in ref.watch(visibleAdmissionsLeadsProvider))
                    if ((lead.overdue || lead.dueToday) && lead.id != next.id)
                      lead,
                ],
                today: overview.date,
                wide: wide,
                onOpen: (lead) => _open(lead.id),
              ),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
              child: AppRule(),
            ),
            _Columns(
              wide: wide,
              main: _main(overview, filter, teacher),
              side: AdmissionsSidePanel(overview: overview),
            ),
          ],
        ],
      ),
    );
  }

  Widget _main(
    AdmissionsOverview overview,
    AdmissionsFilter filter,
    bool teacher,
  ) {
    final rows = ref.watch(visibleAdmissionsLeadsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!teacher && overview.owners.isNotEmpty) ...[
          const AppSectionTitle(title: '招生老师', note: '沟通次数按近 7 天统计'),
          const SizedBox(height: AppSpace.s4),
          AdmissionsOwnerTable(owners: overview.owners),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
            child: AppRule(),
          ),
        ],
        AppSectionTitle(
          title: '线索',
          note: rows.isEmpty
              ? ''
              : '${rows.length} 条 · 按跟进时间排列，点一条查看沟通记录',
        ),
        const SizedBox(height: AppSpace.s4),
        if (rows.isEmpty)
          _empty(overview, filter, teacher)
        else ...[
          for (final lead in rows) ...[
            const AppRule(),
            AdmissionsLeadRow(
              lead: lead,
              today: overview.date,
              onTap: () => _open(lead.id),
            ),
          ],
          const AppRule(),
          const SizedBox(height: AppSpace.s16),
          Text('已显示全部 ${rows.length} 条线索', style: AppText.caption12),
        ],
      ],
    );
  }

  Widget _empty(
    AdmissionsOverview overview,
    AdmissionsFilter filter,
    bool teacher,
  ) {
    final keyword = filter.keyword.trim();
    final stageLabel = filter.stage == 'due'
        ? '待跟进'
        : admissionsStageLabel(filter.stage);
    final (title, description, action, onAction) = keyword.isNotEmpty
        ? (
            '没有找到与「$keyword」相关的线索',
            '换个学生姓名、家长称呼或手机号再搜。',
            '清除搜索',
            _clearSearch,
          )
        : filter.stage.isNotEmpty && overview.total > 0
        ? (
            filter.stage == 'due' ? '今天要跟进的都跟进完了' : '没有「$stageLabel」的线索',
            filter.stage == 'due' ? '新的线索和到期的回访会出现在这里。' : '换个阶段看看。',
            '查看全部线索',
            () => _filter.setStage(''),
          )
        : (
            '还没有线索',
            teacher ? '开放日、线上咨询收到的名单，录入后会出现在这里。' : '招生老师录入的线索会出现在这里。',
            teacher ? '新增线索' : null,
            teacher ? _create : null,
          );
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

/// 阶段筛选：全部、待跟进（只有招生老师）和每个阶段，后面跟数量。
class _StageFilter extends ConsumerWidget {
  const _StageFilter({required this.overview, required this.filter});

  final AdmissionsOverview overview;
  final AdmissionsFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final due = overview.overdueCount + overview.dueTodayCount;
    const always = {'new', 'following', 'visit', 'won'};
    return AppFilterBar<String>(
      items: [
        AppFilterItem(value: '', label: '全部 ${overview.total}'),
        if (overview.canEdit) AppFilterItem(value: 'due', label: '待跟进 $due'),
        for (final (stage, label) in admissionsStages)
          if (always.contains(stage) || (overview.byStage[stage] ?? 0) > 0)
            AppFilterItem(
              value: stage,
              label: '$label ${overview.byStage[stage] ?? 0}',
            ),
      ],
      value: filter.stage,
      onChanged: ref.read(admissionsFilterProvider.notifier).setStage,
    );
  }
}

/// 主栏加侧栏；主栏不足 480 时上下排。
class _Columns extends StatelessWidget {
  const _Columns({required this.wide, required this.main, required this.side});

  final bool wide;
  final Widget main;
  final Widget side;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final gap = AppPageBody.columnGap(wide);
        final width = AppPageBody.sideWidth(wide);
        if (box.maxWidth - gap - width < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              main,
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
                child: AppRule(),
              ),
              side,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: main),
            SizedBox(width: gap),
            SizedBox(width: width, child: side),
          ],
        );
      },
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const AppSkeleton(width: 420, height: 36, radius: 18),
      const SizedBox(height: AppSpace.s24),
      for (var i = 0; i < 5; i++) ...[
        const AppRule(),
        const AdmissionsLeadRowSkeleton(),
      ],
    ],
  );
}
