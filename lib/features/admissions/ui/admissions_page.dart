import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../data/admissions_models.dart';
import '../state/admissions_controller.dart';
import 'admissions_hero.dart';
import 'admissions_lead_drawer.dart';
import 'admissions_lead_list.dart';
import 'admissions_new_lead_drawer.dart';
import 'admissions_side_panel.dart';

/// 招生（`/admissions`）：招生老师的「招生工作台」，校长和管理员看到只读的「招生数据」。
///
/// 招生老师有真实的「下一位要联系」，保留「今日工作」那样的渐变头图；只读的招生数据
/// 用普通页头（名称 + 刷新）。两者下面都是四张数字卡、左栏线索列表、右栏规则与漏斗。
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
  static const double _gap = AppSpace.s16;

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

  Future<void> _refresh() =>
      ref.read(admissionsControllerProvider.notifier).load();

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

  List<AppDataTile> _tiles(AdmissionsOverview overview, bool teacher) {
    final due = overview.overdueCount + overview.dueTodayCount;
    return [
      AppDataTile(
        label: '今天要联系',
        value: '$due',
        unit: '位',
        caption: overview.overdueCount > 0
            ? '含 ${overview.overdueCount} 位已超时'
            : '约好今天联系的',
        icon: Icons.event_available_outlined,
        tint: AppDataTint.purple,
        onTap: teacher ? () => _setTab(_Tab.due) : null,
      ),
      AppDataTile(
        label: '已超时',
        value: '${overview.overdueCount}',
        unit: '位',
        caption: '原定联系时间已过',
        icon: Icons.error_outline_rounded,
        tint: AppDataTint.amber,
        onTap: teacher ? () => _setTab(_Tab.due) : null,
      ),
      AppDataTile(
        label: '公共池',
        value: '${overview.poolCount}',
        unit: '条',
        caption: '等待认领',
        icon: Icons.groups_outlined,
        tint: AppDataTint.blue,
        onTap: () => _setTab(_Tab.pool),
      ),
      AppDataTile(
        label: '近 7 日成交',
        value: '${overview.weekWon}',
        unit: '人',
        caption: '转化率 ${overview.conversionRate}%',
        icon: Icons.handshake_outlined,
        tint: AppDataTint.teal,
      ),
    ];
  }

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
    // 「今天要联系」页签里，下一位单独在头图焦点卡，列表里不再重复。
    final hero = teacher && tab == _Tab.due && next != null &&
            filter.keyword.trim().isEmpty
        ? next
        : null;

    final Widget body;
    if (overview == null) {
      body = async.hasError
          ? AppCard(
              child: SizedBox(
                height: 320,
                child: isForbiddenError(async.error)
                    ? const AppForbiddenState()
                    : AppErrorState(
                        title: '招生数据加载失败',
                        description: '${async.error}',
                        onRetry: _refresh,
                      ),
              ),
            )
          : _Skeleton(hero: teacher);
    } else {
      final currentTab = teacher || tab != _Tab.due ? tab : _Tab.all;
      body = Opacity(
        opacity: async.isLoading ? AppOpacity.disabled : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (teacher) ...[
              AdmissionsHero(
                overview: overview,
                next: next,
                refreshing: async.isLoading,
                onRefresh: _refresh,
                onOpen: _open,
              ),
              const SizedBox(height: _gap),
            ],
            AppDataTiles(items: _tiles(overview, teacher)),
            const SizedBox(height: _gap),
            LayoutBuilder(
              builder: (context, box) {
                final sideWidth = box.maxWidth >= 900 ? 340.0 : 300.0;
                final toolbar = _Toolbar(
                  teacher: teacher,
                  overview: overview,
                  tab: currentTab,
                  heroOnDue: hero != null,
                  search: _search,
                  onKeyword: _filter.setKeyword,
                  onClearSearch: _clearSearch,
                  onCreate: _create,
                  onTab: _setTab,
                );
                final main = AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      toolbar,
                      const SizedBox(height: AppSpace.s12),
                      AdmissionsLeadList(
                        overview: overview,
                        filter: filter,
                        teacher: teacher,
                        hero: hero,
                        onOpen: _open,
                        onCreate: _create,
                        onClearSearch: _clearSearch,
                        onShowAll: () => _setTab(_Tab.all),
                      ),
                    ],
                  ),
                );
                final side = AppCard(
                  child: AdmissionsSidePanel(overview: overview),
                );
                if (box.maxWidth - _gap - sideWidth < 480) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      main,
                      const SizedBox(height: _gap),
                      side,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: main),
                    const SizedBox(width: _gap),
                    SizedBox(width: sideWidth, child: side),
                  ],
                );
              },
            ),
          ],
        ),
      );
    }

    return AppDataPageScaffold(
      onRefresh: overview == null && async.hasError ? null : _refresh,
      gap: _gap,
      children: [
        // 只读的招生数据没有「下一位」，不用头图：页头写名称，右侧刷新。
        if (!teacher)
          AppTitleBar(
            title: '招生数据',
            caption: '只读，线索由招生老师跟进',
            actions: [
              // 图标在 44 见方的点击区域中间，右移 12 让它和下面卡片的右边缘对齐。
              Transform.translate(
                offset: const Offset(AppSpace.s12, 0),
                child: AppIconAction(
                  icon: Icons.refresh_rounded,
                  semanticLabel: '刷新招生数据',
                  onTap: async.isLoading ? null : _refresh,
                ),
              ),
            ],
          ),
        body,
      ],
    );
  }
}

/// 左卡顶部：页签 + 搜索 + 新增。
class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.teacher,
    required this.overview,
    required this.tab,
    required this.heroOnDue,
    required this.search,
    required this.onKeyword,
    required this.onClearSearch,
    required this.onCreate,
    required this.onTab,
  });

  final bool teacher;
  final AdmissionsOverview overview;
  final _Tab tab;
  final bool heroOnDue;
  final TextEditingController search;
  final ValueChanged<String> onKeyword;
  final VoidCallback onClearSearch;
  final VoidCallback onCreate;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final tabs = AppViewTabs<_Tab>(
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
          value: tab,
          onChanged: onTab,
        );
        final actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (overview.total > 0)
              SizedBox(
                width: box.maxWidth >= 640 ? 220 : 180,
                child: AppSearchField(
                  controller: search,
                  hint: '搜索学生、家长、电话',
                  onChanged: onKeyword,
                  onCleared: onClearSearch,
                ),
              ),
            if (teacher) ...[
              const SizedBox(width: AppSpace.s8),
              // 「今天要联系」且头图已有主按钮时，新增用次按钮，保证整页只有一个主按钮。
              if (heroOnDue)
                AppPlainButton(
                  label: '新增线索',
                  icon: Icons.add_rounded,
                  onTap: onCreate,
                )
              else
                AppButton(
                  label: '新增线索',
                  icon: Icons.add_rounded,
                  onTap: onCreate,
                ),
            ],
          ],
        );
        // 页签文字较长，和搜索、新增并排时容易挤爆；宽卡才横排。
        if (box.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: tabs,
              ),
              const SizedBox(height: AppSpace.s8),
              Align(alignment: Alignment.centerRight, child: actions),
            ],
          );
        }
        return Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: tabs,
              ),
            ),
            const SizedBox(width: AppSpace.s12),
            actions,
          ],
        );
      },
    );
  }
}

/// 首次加载的占位：和正式版式同样的结构。[hero] 为 true 时（招生老师）多一块头图。
class _Skeleton extends StatelessWidget {
  const _Skeleton({required this.hero});

  final bool hero;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hero) ...const [
          AppSkeleton(height: 168, radius: AppRadius.card),
          SizedBox(height: AppSpace.s16),
        ],
        const Row(
          children: [
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
          ],
        ),
        SizedBox(height: AppSpace.s16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: AppCard(child: AppSkeleton(height: 260))),
            SizedBox(width: AppSpace.s16),
            SizedBox(
              width: 300,
              child: AppCard(child: AppSkeletonText(lines: 8, lineHeight: 20)),
            ),
          ],
        ),
      ],
    );
  }
}
