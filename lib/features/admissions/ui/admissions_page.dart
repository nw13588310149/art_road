import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';
import 'admissions_lead_drawer.dart';
import 'admissions_lead_list.dart';
import 'admissions_new_lead_drawer.dart';
import 'admissions_parts.dart';
import 'admissions_side_panel.dart';

/// 招生（`/admissions`）：招生老师的「招生工作台」，校长和管理员看到只读的「招生数据」。
///
/// 三个页签：今天要联系（招生老师有待联系的人时默认打开）、全部线索（按该什么时候联系分组，
/// 可按阶段细分）、公共池。路由参数（都可省略）：`leadId` 打开这条线索，`stage` 先按阶段
/// 筛选（`due` 是今天要联系和已超时的），`create: true` 直接打开新增线索。
class AdmissionsPage extends ConsumerStatefulWidget {
  const AdmissionsPage({super.key});

  @override
  ConsumerState<AdmissionsPage> createState() => _AdmissionsPageState();
}

/// 页签：今天要联系、全部线索、公共池。
enum _Tab { due, all, pool }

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

  /// 第一次拿到数据后按路由参数筛选、打开线索或新增表单；没有指定阶段时，
  /// 招生老师今天有要联系的人就先打开「今天要联系」。
  void _handleArgs(AdmissionsOverview overview) {
    if (_argsHandled) return;
    _argsHandled = true;
    final args = _args ?? const {};
    final stage = '${args['stage'] ?? ''}';
    final leadId = '${args['leadId'] ?? ''}';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (stage.isNotEmpty) {
        _filter.setStage(stage);
      } else if (overview.canEdit &&
          overview.overdueCount + overview.dueTodayCount > 0) {
        _filter.setStage('due');
      }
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

  _Tab _tabOf(AdmissionsFilter filter) => switch (filter.stage) {
    'due' => _Tab.due,
    'pool' => _Tab.pool,
    _ => _Tab.all,
  };

  void _setTab(_Tab tab) => _filter.setStage(switch (tab) {
    _Tab.due => 'due',
    _Tab.pool => 'pool',
    _Tab.all => '',
  });

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(admissionsControllerProvider);
    final overview = async.valueOrNull;
    if (overview != null) _handleArgs(overview);
    final filter = ref.watch(admissionsFilterProvider);
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final teacher = overview?.canEdit ?? role == 'admissionsTeacher';
    final tab = _tabOf(filter);
    final next = ref.watch(nextAdmissionsLeadProvider);
    final hero = teacher && tab == _Tab.due && next != null &&
        filter.keyword.trim().isEmpty
        ? next
        : null;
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
                if (hero != null)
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
                    child: isForbiddenError(async.error)
                        ? const AppForbiddenState()
                        : AppErrorState(
                            title: '招生数据加载失败',
                            description: '${async.error}',
                            onRetry: ref
                                .read(admissionsControllerProvider.notifier)
                                .load,
                          ),
                  )
                : const _Skeleton()
          else ...[
            AppViewTabs<_Tab>(
              items: [
                if (teacher)
                  AppViewTab(
                    value: _Tab.due,
                    label: '今天要联系',
                    count: overview.overdueCount + overview.dueTodayCount,
                  ),
                AppViewTab(
                  value: _Tab.all,
                  label: '全部线索',
                  count: overview.total,
                ),
                AppViewTab(
                  value: _Tab.pool,
                  label: '公共池',
                  count: overview.poolCount,
                ),
              ],
              value: teacher || tab != _Tab.due ? tab : _Tab.all,
              onChanged: _setTab,
            ),
            const SizedBox(height: AppSpace.s24),
            _Columns(
              wide: wide,
              main: AdmissionsLeadList(
                overview: overview,
                filter: filter,
                teacher: teacher,
                hero: hero,
                onOpen: _open,
                onCreate: _create,
                onClearSearch: _clearSearch,
                onShowAll: () => _setTab(_Tab.all),
              ),
              side: AdmissionsSidePanel(overview: overview),
            ),
          ],
        ],
      ),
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
      const AppSkeleton(width: 320, height: 36, radius: 18),
      const SizedBox(height: AppSpace.s24),
      for (var i = 0; i < 5; i++) ...[
        const AppRule(),
        const AdmissionsLeadRowSkeleton(),
      ],
    ],
  );
}
