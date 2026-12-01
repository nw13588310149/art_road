import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../../shell/state/shell_state.dart';
import '../data/today_models.dart';
import '../state/today_controller.dart';
import 'today_actions.dart';
import 'today_clock.dart';
import 'widgets/today_charts.dart';
import 'widgets/today_checklist.dart';
import 'widgets/today_focus.dart';
import 'widgets/today_people.dart';
import 'widgets/today_side.dart';
import 'widgets/today_step_sheet.dart';

/// 今日（`/today`）：学生「今日学习」，教职「今日工作」。
///
/// 一屏回答三个问题：下一步做什么、还有哪些没做、今天做到哪了。外壳给的白色底板上
/// 分两栏，不用卡片：
/// - 主栏：「下一步」（这一屏唯一的主按钮），下面是从早到晚的时间线清单，再往下是
///   需要跟进的人和快捷入口；
/// - 侧栏：今日进度、这个身份最该知道的几个数，以及当天要看的图表。
///
/// 内容全部来自 `/app/today/board`，页面不自己拼数据。每一块各自订阅自己用到的那
/// 一部分，打勾、走时只重建受影响的那一块。
class TodayPage extends ConsumerStatefulWidget {
  const TodayPage({this.now, super.key});

  /// 取当前时间；测试里传固定的时刻。
  final DateTime Function()? now;

  @override
  ConsumerState<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends ConsumerState<TodayPage> {
  TodayController get _controller => ref.read(todayControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    // 看板由外壳一直持有（侧栏角标要用），进入页面时隔得久了就重新取一次。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.refreshIfStale();
    });
  }

  void _toast(String message, {bool error = false}) {
    if (!mounted || message.isEmpty) return;
    if (error) {
      AppToast.showError(context, message);
    } else {
      AppToast.showSuccess(context, message);
    }
  }

  /// 打勾或取消。跟着业务数据自动完成的事不能手动打勾。
  Future<void> _toggle(TodayStep step) async {
    if (!step.manual) {
      _toast('完成对应的操作后会自动打勾', error: true);
      return;
    }
    final wasDone = step.done;
    final message = await _controller.toggle(step);
    if (message.isNotEmpty) {
      _toast(message, error: true);
      return;
    }
    final summary = ref.read(todayControllerProvider).board?.summary;
    if (!wasDone && summary != null) {
      _toast(
        summary.allDone
            ? '今天的安排都完成了'
            : '已打勾，今天完成 ${summary.done} / ${summary.total} 件',
      );
    }
  }

  /// 去做一件事；没有对应页面的事直接打勾。回来后重新取数。
  Future<void> _act(TodayStep step) async {
    final action = step.action;
    if (action == null) {
      await _toggle(step);
      return;
    }
    final saved = await openTodayAction(context, ref, action);
    if (!mounted) return;
    if (saved) {
      _toast(action.parentId.isEmpty ? '作品已提交' : '改画已提交');
      // 改画重交这类要本人确认的事，提交成功就替他打勾。
      if (step.manual && !step.done) {
        await _controller.complete(step);
        return;
      }
    }
    await _controller.refresh();
  }

  Future<void> _show(TodayStep step) async {
    final choice = await showTodayStepSheet(context, step);
    if (!mounted || choice == null) return;
    switch (choice) {
      case TodayStepChoice.act:
        await _act(step);
      case TodayStepChoice.toggle:
        await _toggle(step);
      case TodayStepChoice.snooze:
        final message = await _controller.snooze(step);
        _toast(
          message.isNotEmpty ? message : (step.snoozed ? '已取消推迟' : '已推迟到晚上'),
          error: message.isNotEmpty,
        );
      case TodayStepChoice.skip:
        final restoring = step.status == TodayStepStatus.skipped;
        final message = await _controller.skip(step);
        _toast(
          message.isNotEmpty ? message : (restoring ? '已恢复到清单' : '今天不做这件事'),
          error: message.isNotEmpty,
        );
      case TodayStepChoice.delete:
        final confirmed = await showAppConfirm(
          context: context,
          title: '删除这件安排？',
          message: step.title,
          confirmLabel: '删除',
          danger: true,
        );
        if (!confirmed) return;
        final message = await _controller.deleteStep(step);
        _toast(message.isNotEmpty ? message : '已删除', error: message.isNotEmpty);
    }
  }

  Future<void> _add() async {
    final input = await showTodayAddStepDialog(context);
    if (input == null) return;
    final message = await _controller.addStep(
      title: input.title,
      slot: input.slot,
      detail: input.detail,
    );
    _toast(
      message.isNotEmpty ? message : '已添加到今天的清单',
      error: message.isNotEmpty,
    );
  }

  /// 图表、数字、快捷入口和跟进列表里的动作。
  Future<void> _open(TodayAction action) async {
    if (action.type == 'practiceLog') {
      final minutes = await showTodayPracticeDialog(context);
      if (minutes == null) return;
      final message = await _controller.logPractice(minutes);
      _toast(
        message.isNotEmpty ? message : '已记录 $minutes 分钟',
        error: message.isNotEmpty,
      );
      return;
    }
    await openTodayAction(context, ref, action);
    if (mounted) await _controller.refresh();
  }

  Future<void> _follow(TodayPerson person) async {
    final message = await _controller.follow(person);
    if (message.isNotEmpty) _toast(message, error: true);
  }

  @override
  Widget build(BuildContext context) {
    // 页面本身只在「有没有看板、首次加载有没有失败」变化时重建。
    final status = ref.watch(
      todayControllerProvider.select(
        (s) => (
          ready: s.board != null,
          error: s.board == null ? s.errorMessage : '',
        ),
      ),
    );
    return TodayClock(
      now: widget.now,
      child: AppPageBody(
        builder: (context, wide) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(onAdd: _add, enabled: status.ready),
            const SizedBox(height: AppSpace.s24),
            if (!status.ready)
              status.error.isNotEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: AppErrorState(
                        title: '今日内容加载失败',
                        description: status.error,
                        onRetry: _controller.refresh,
                      ),
                    )
                  : _TodaySkeleton(wide: wide)
            else ...[
              const _StaleNotice(),
              _Columns(
                wide: wide,
                main: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TodayFocus(onAct: _act, onShow: _show, onToggle: _toggle),
                    const SizedBox(height: AppSpace.s24),
                    const AppRule(),
                    const SizedBox(height: AppSpace.s16),
                    TodayChecklist(
                      onToggle: _toggle,
                      onAct: _act,
                      onShow: _show,
                      onDismissTip: _controller.dismissTip,
                    ),
                    TodayPeopleSection(onOpen: _open, onFollow: _follow),
                    TodayShortcuts(onOpen: _open),
                  ],
                ),
                side: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const TodayProgressSummary(),
                    const SizedBox(height: AppSpace.s16),
                    TodayHighlights(onOpen: _open),
                    TodayCharts(onOpen: _open),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 页头：名称（和导航里的叫法一致）、日期和问候；右边是刷新和「添加安排」。
///
/// 日期和问候跟着时钟走，只有换了说法（早上好 → 中午好、过了零点）才重建。
class _Header extends ConsumerStatefulWidget {
  const _Header({required this.onAdd, required this.enabled});

  final VoidCallback onAdd;
  final bool enabled;

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  ValueListenable<DateTime>? _clock;
  String _when = '';

  static String _compose(DateTime now) =>
      '${todayDateLabel(now)} · ${todayGreeting(now)}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final clock = TodayClock.of(context);
    if (!identical(clock, _clock)) {
      _clock?.removeListener(_onTick);
      _clock = clock..addListener(_onTick);
      _when = _compose(clock.value);
    }
  }

  void _onTick() {
    final next = _compose(_clock!.value);
    if (next != _when) setState(() => _when = next);
  }

  @override
  void dispose() {
    _clock?.removeListener(_onTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(todayRoleProvider);
    final name = ref.watch(
      shellControllerProvider.select((s) => s.user.displayName),
    );
    final loading = ref.watch(todayControllerProvider.select((s) => s.loading));
    return AppTitleBar(
      title: todayNavLabel(role),
      caption: name.isEmpty ? _when : '$_when，$name',
      actions: [
        AppIconAction(
          icon: Icons.refresh_rounded,
          semanticLabel: '刷新今日内容',
          onTap: loading
              ? null
              : ref.read(todayControllerProvider.notifier).refresh,
        ),
        Transform.translate(
          offset: const Offset(AppSpace.s12, 0),
          child: AppPlainButton(
            label: '添加安排',
            icon: Icons.add_rounded,
            enabled: widget.enabled,
            onTap: widget.onAdd,
          ),
        ),
      ],
    );
  }
}

/// 刷新失败但还有上一次的看板时，提示一行。
class _StaleNotice extends ConsumerWidget {
  const _StaleNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = ref.watch(
      todayControllerProvider.select((s) => s.errorMessage),
    );
    if (error.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s16),
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: AppColors.textSecondary,
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(child: Text('刷新没有成功，下面是上一次的内容。', style: AppText.body13)),
          AppPlainButton(
            label: '重试',
            onTap: ref.read(todayControllerProvider.notifier).refresh,
          ),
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

/// 页头问候语：按时间段。
String todayGreeting(DateTime now) {
  final hour = now.hour;
  if (hour < 5) return '夜深了';
  if (hour < 11) return '早上好';
  if (hour < 13) return '中午好';
  if (hour < 18) return '下午好';
  return '晚上好';
}

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

/// 页头日期：11月16日 周一。
String todayDateLabel(DateTime now) =>
    '${now.month}月${now.day}日 ${_weekdays[now.weekday - 1]}';

/// 首次加载的占位：和正式版式同样的两栏。
class _TodaySkeleton extends StatelessWidget {
  const _TodaySkeleton({required this.wide});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    return _Columns(
      wide: wide,
      main: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppSkeleton(width: 64, height: 14),
          const SizedBox(height: AppSpace.s12),
          const AppSkeleton(width: 240, height: 28),
          const SizedBox(height: AppSpace.s12),
          const AppSkeleton(width: 320, height: 16),
          const SizedBox(height: AppSpace.s16),
          const AppSkeleton(width: 120, height: 44),
          const SizedBox(height: AppSpace.s24),
          const AppRule(),
          for (var i = 0; i < 4; i++) ...[
            const SizedBox(height: AppSpace.s16),
            const Row(
              children: [
                AppSkeleton(width: 36, height: 14),
                SizedBox(width: 52),
                Expanded(child: AppSkeletonText(lines: 2)),
              ],
            ),
          ],
        ],
      ),
      side: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSkeleton(width: 56, height: 14),
          SizedBox(height: AppSpace.s12),
          Row(
            children: [
              AppSkeleton(width: 56, height: 56, radius: 28),
              SizedBox(width: AppSpace.s16),
              AppSkeleton(width: 80, height: 32),
            ],
          ),
          SizedBox(height: AppSpace.s24),
          AppSkeletonText(lines: 4),
        ],
      ),
    );
  }
}
