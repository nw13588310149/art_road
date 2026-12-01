import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/today_models.dart';
import '../../state/today_controller.dart';
import '../today_clock.dart';
import '../today_select.dart';
import '../today_style.dart';

/// 今日清单：一条从早到晚的时间线，做完一件勾一件。
///
/// 每行左边是时间，然后是状态（要自己打勾的是圆圈，跟着业务数据自动完成的是圆点），
/// 中间是这件事和说明，行尾是去做这件事的文字按钮。当前时段里有一条「现在」的线。
/// 整行点开看「怎么做」。「下一步」已经提到清单上面，这里不再列一遍。
///
/// 每一段各自订阅自己的内容：打勾只重建那一段，走时只重建「现在」所在的那一段。
class TodayChecklist extends StatelessWidget {
  const TodayChecklist({
    required this.onToggle,
    required this.onAct,
    required this.onShow,
    required this.onDismissTip,
    super.key,
  });

  /// 点圆圈：打勾或取消。
  final ValueChanged<TodayStep> onToggle;

  /// 点行尾的文字按钮：去做这件事。
  final ValueChanged<TodayStep> onAct;

  /// 点整行：看详情和怎么做。
  final ValueChanged<TodayStep> onShow;
  final VoidCallback onDismissTip;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Semantics(
              header: true,
              child: Text('今日清单', style: AppText.title16),
            ),
            const SizedBox(width: AppSpace.s24),
            const Flexible(child: _FilterTabs()),
          ],
        ),
        _Tip(onDismiss: onDismissTip),
        _Groups(onToggle: onToggle, onAct: onAct, onShow: onShow),
      ],
    );
  }
}

typedef _Counts = ({TodayFilter filter, int all, int open, int done});

class _FilterTabs extends ConsumerWidget {
  const _FilterTabs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref
        .watch(
          todaySlice<_Counts>((state) {
            final steps = state.board?.steps.toList() ?? const <TodayStep>[];
            int count(TodayFilter f) => steps.where(f.accepts).length;
            return (
              filter: state.filter,
              all: count(TodayFilter.all),
              open: count(TodayFilter.open),
              done: count(TodayFilter.done),
            );
          }, (a, b) => a == b),
        )
        .value;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: AppViewTabs<TodayFilter>(
        dense: true,
        value: counts.filter,
        onChanged: ref.read(todayControllerProvider.notifier).setFilter,
        items: [
          AppViewTab(
            value: TodayFilter.all,
            label: TodayFilter.all.label,
            count: counts.all,
          ),
          AppViewTab(
            value: TodayFilter.open,
            label: TodayFilter.open.label,
            count: counts.open,
          ),
          AppViewTab(
            value: TodayFilter.done,
            label: TodayFilter.done.label,
            count: counts.done,
          ),
        ],
      ),
    );
  }
}

/// 第一次来时的用法提示，看过就不再出现。
class _Tip extends ConsumerWidget {
  const _Tip({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seen = ref.watch(
      todayControllerProvider.select((s) => s.board?.tipSeen ?? true),
    );
    if (seen) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '从上往下做，做完一件点一下圆圈打勾。标着「建议」的可以按自己的时间来，'
              '点开任意一行看怎么做。',
              style: AppText.body13,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: AppPlainButton(label: '知道了', onTap: onDismiss),
          ),
        ],
      ),
    );
  }
}

typedef _Layout = ({
  TodayFilter filter,
  List<String> groups,
  bool hasFocus,
  bool focusOverdue,
});

bool _sameLayout(_Layout a, _Layout b) =>
    a.filter == b.filter &&
    a.hasFocus == b.hasFocus &&
    a.focusOverdue == b.focusOverdue &&
    a.groups.length == b.groups.length &&
    Iterable<int>.generate(
      a.groups.length,
    ).every((i) => a.groups[i] == b.groups[i]);

/// 有内容的几段。只有段落的增减会让它重建；每一段的内容由段落自己订阅。
class _Groups extends ConsumerWidget {
  const _Groups({
    required this.onToggle,
    required this.onAct,
    required this.onShow,
  });

  final ValueChanged<TodayStep> onToggle;
  final ValueChanged<TodayStep> onAct;
  final ValueChanged<TodayStep> onShow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref
        .watch(
          todaySlice<_Layout>((state) {
            final board = state.board;
            final focus = board?.focus;
            return (
              filter: state.filter,
              groups: [
                for (final group in board?.groups ?? const <TodayGroup>[])
                  if (group.steps.any(
                    (s) => s.id != focus?.id && state.filter.accepts(s),
                  ))
                    group.id,
              ],
              hasFocus: focus != null,
              focusOverdue: focus?.status == TodayStepStatus.overdue,
            );
          }, _sameLayout),
        )
        .value;
    if (layout.groups.isEmpty) {
      final onlyFocus = layout.hasFocus && layout.filter != TodayFilter.done;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s32),
        child: AppEmptyState(
          icon: layout.filter == TodayFilter.open || onlyFocus
              ? Icons.check_circle_outline_rounded
              : Icons.inbox_outlined,
          title: onlyFocus
              ? '只剩上面这一件'
              : switch (layout.filter) {
                  TodayFilter.open => '没有未完成的事了',
                  TodayFilter.done => '还没有做完的事',
                  TodayFilter.all => '今天没有安排',
                },
          description: onlyFocus
              ? '做完它，今天的安排就都完成了。'
              : switch (layout.filter) {
                  TodayFilter.open => '今天的安排都做完了。',
                  TodayFilter.done => '做完一件，这里就多一件。',
                  TodayFilter.all => '可以点「添加安排」给自己安排几件事。',
                },
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final id in layout.groups)
          _Group(
            key: ValueKey(id),
            id: id,
            showOverdue: !layout.focusOverdue,
            onToggle: onToggle,
            onAct: onAct,
            onShow: onShow,
          ),
      ],
    );
  }
}

typedef _GroupView = ({
  TodayGroup group,
  TodayFilter filter,
  String focusId,
  List<String> busy,
});

bool _sameGroupView(_GroupView a, _GroupView b) =>
    a.filter == b.filter &&
    a.focusId == b.focusId &&
    a.busy.join('|') == b.busy.join('|') &&
    sameTodayGroup(a.group, b.group);

int? _minutes(String clock) {
  final parts = clock.split(':');
  if (parts.length < 2) return null;
  final hour = int.tryParse(parts[0]);
  final minute = int.tryParse(parts[1]);
  return hour == null || minute == null ? null : hour * 60 + minute;
}

/// 「现在」画在哪一段：上午、下午、晚上。
String _slotOf(DateTime now) =>
    now.hour < 12 ? 'morning' : (now.hour < 18 ? 'afternoon' : 'evening');

class _Group extends ConsumerStatefulWidget {
  const _Group({
    required this.id,
    required this.showOverdue,
    required this.onToggle,
    required this.onAct,
    required this.onShow,
    super.key,
  });

  final String id;

  /// 这一段里有超时的事时，在段名旁写一处红色的「已超时」。下一步已经是超时的
  /// 那件时由下一步写，这里不再写，一屏只有一处红色。
  final bool showOverdue;
  final ValueChanged<TodayStep> onToggle;
  final ValueChanged<TodayStep> onAct;
  final ValueChanged<TodayStep> onShow;

  @override
  ConsumerState<_Group> createState() => _GroupState();
}

class _GroupState extends ConsumerState<_Group> {
  ValueListenable<DateTime>? _clock;
  DateTime? _now;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final clock = TodayClock.of(context);
    if (!identical(clock, _clock)) {
      _clock?.removeListener(_onTick);
      _clock = clock..addListener(_onTick);
      _now = clock.value;
    }
  }

  /// 只有「现在」在这一段（或刚离开这一段）时才重建。
  void _onTick() {
    final next = _clock!.value;
    final previous = _now;
    _now = next;
    if (_slotOf(next) == widget.id ||
        (previous != null && _slotOf(previous) == widget.id)) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _clock?.removeListener(_onTick);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final view = ref
        .watch(
          todaySlice<_GroupView?>((state) {
            final board = state.board;
            if (board == null) return null;
            for (final group in board.groups) {
              if (group.id != widget.id) continue;
              return (
                group: group,
                filter: state.filter,
                focusId: board.focusStepId,
                busy: [
                  for (final step in group.steps)
                    if (state.busy.contains(step.id)) step.id,
                ],
              );
            }
            return null;
          }, (a, b) => a == null || b == null ? a == b : _sameGroupView(a, b)),
        )
        .value;
    if (view == null) return const SizedBox.shrink();
    final group = view.group;
    final steps = [
      for (final step in group.steps)
        if (step.id != view.focusId && view.filter.accepts(step)) step,
    ];
    final counted = [
      for (final step in group.steps)
        if (step.status != TodayStepStatus.skipped) step,
    ];
    final done = counted.where((step) => step.done).length;
    final overdue = steps
        .where((s) => s.status == TodayStepStatus.overdue)
        .length;
    final now = _now ?? DateTime.now();
    final current = _slotOf(now) == group.id && view.filter != TodayFilter.done
        ? now
        : null;
    // 「现在」排在第一件还没到点的事前面；都过了点就排在最后。
    var nowIndex = -1;
    if (current != null) {
      final minutes = current.hour * 60 + current.minute;
      nowIndex = steps.indexWhere((step) {
        final start = _minutes(step.time);
        return start != null && start > minutes;
      });
      if (nowIndex < 0) nowIndex = steps.length;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: AppSpace.s24,
            bottom: AppSpace.s4,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(group.title, style: AppText.body14Strong),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  group.caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption12,
                ),
              ),
              if (overdue > 0 && widget.showOverdue) ...[
                TodayStatusDot(
                  color: TodayPalette.bad,
                  label: '已超时 $overdue 件',
                ),
                const SizedBox(width: AppSpace.s12),
              ],
              Text(
                '$done / ${counted.length}',
                style: AppText.number(size: 12, color: AppColors.textTertiary),
              ),
            ],
          ),
        ),
        for (var i = 0; i < steps.length; i++) ...[
          if (i == nowIndex && current != null)
            _NowLine(now: current)
          else
            const AppRule(),
          TodayStepRow(
            step: steps[i],
            busy: view.busy.contains(steps[i].id),
            onToggle: () => widget.onToggle(steps[i]),
            onAct: () => widget.onAct(steps[i]),
            onShow: () => widget.onShow(steps[i]),
          ),
        ],
        if (nowIndex == steps.length && current != null && steps.isNotEmpty)
          _NowLine(now: current),
      ],
    );
  }
}

const double _timeWidth = 44;
const double _markWidth = 44;

/// 时间线上的「现在」：墨色的一条细线，不用品牌紫。
class _NowLine extends StatelessWidget {
  const _NowLine({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final clock = todayClockLabel(now);
    return Semantics(
      container: true,
      label: '现在 $clock',
      child: ExcludeSemantics(
        child: SizedBox(
          height: 20,
          child: Row(
            children: [
              SizedBox(
                width: _timeWidth,
                child: Text(clock, style: AppText.number(size: 12)),
              ),
              SizedBox(
                width: _markWidth,
                child: Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: AppColors.ink,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              Expanded(child: Container(height: 1, color: AppColors.ink)),
              const SizedBox(width: AppSpace.s8),
              Text(
                '现在',
                style: AppText.caption12Strong.copyWith(color: AppColors.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 清单里的一行。
class TodayStepRow extends StatelessWidget {
  const TodayStepRow({
    required this.step,
    required this.busy,
    required this.onToggle,
    required this.onAct,
    required this.onShow,
    super.key,
  });

  final TodayStep step;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onAct;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final closed = !step.status.open;
    final skipped = step.status == TodayStepStatus.skipped;
    final progress = step.progress;
    final action = step.action;
    final detail = [
      step.detail,
      if (step.minutes > 0 && !closed) '约 ${step.minutes} 分钟',
    ].where((t) => t.isNotEmpty).join(' · ');
    final button = action != null && !skipped;
    final meta = [
      if (skipped) '今天不做',
      if (step.snoozed && !closed) '已推迟到晚上',
      if (step.tag.isNotEmpty && !closed) step.tag,
    ];

    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: _timeWidth,
            padding: const EdgeInsets.only(top: 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  step.time,
                  style: AppText.number(
                    size: 13,
                    color: closed ? AppColors.textTertiary : AppColors.ink,
                  ),
                ),
                if (step.endTime.isNotEmpty)
                  Text(
                    step.endTime,
                    style: AppText.number(
                      size: 12,
                      color: AppColors.textTertiary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: _markWidth),
          Expanded(
            // 这一行的文字已经写进整行的无障碍标签里，这里不再重复念一遍。
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          step.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: closed
                              ? AppText.body14.copyWith(
                                  color: AppColors.textSecondary,
                                )
                              : AppText.body14Strong,
                        ),
                      ),
                      if (!step.required && step.status.open) ...[
                        const SizedBox(width: AppSpace.s8),
                        Text('建议', style: AppText.caption12),
                      ],
                    ],
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body13,
                    ),
                  if (meta.isNotEmpty || progress != null)
                    Text.rich(
                      TextSpan(
                        children: [
                          if (meta.isNotEmpty) TextSpan(text: meta.join(' · ')),
                          if (meta.isNotEmpty && progress != null)
                            const TextSpan(text: ' · '),
                          if (progress != null) ...[
                            TextSpan(
                              text: '${progress.done} / ${progress.total}',
                              style: AppText.number(
                                size: 12,
                                color: AppColors.textTertiary,
                              ),
                            ),
                            TextSpan(text: ' ${progress.unit}'),
                          ],
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption12,
                    ),
                ],
              ),
            ),
          ),
          if (button)
            // 给行尾的文字按钮让出宽度；按钮本身盖在上面，不撑高这一行。
            ExcludeSemantics(
              child: Opacity(
                opacity: 0,
                child: Padding(
                  padding: const EdgeInsets.only(left: AppSpace.s12),
                  child: Text(action.label, style: AppText.body14Strong),
                ),
              ),
            )
          else ...[
            const SizedBox(width: AppSpace.s8),
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AppPressable(
            onTap: onShow,
            semanticLabel: [
              step.status.label,
              if (step.time.isNotEmpty) step.timeRange,
              step.title,
              if (!step.required && step.status.open) '建议',
              detail,
              ...meta,
              if (progress != null)
                '已完成 ${progress.done} ${progress.unit}，'
                    '共 ${progress.total} ${progress.unit}',
            ].where((t) => t.isNotEmpty).join('，'),
            child: body,
          ),
          // 状态标记盖在整行上面，要本人打勾的自己接点击。
          Positioned(
            left: _timeWidth,
            top: AppSpace.s12 - 11,
            width: _markWidth,
            height: _markWidth,
            child: TodayStatusMark(step: step, enabled: !busy, onTap: onToggle),
          ),
          if (button)
            Positioned(
              right: -AppSpace.s12,
              top: AppSpace.s12 - 11,
              height: AppPlainButton.height,
              child: AppPlainButton(
                label: action.label,
                color: closed ? AppColors.textTertiary : AppColors.ink,
                enabled: !busy,
                onTap: onAct,
              ),
            ),
        ],
      ),
    );
  }
}

/// 状态标记。要本人打勾的事是 22 的圆圈，点它打勾；跟着业务数据自动完成的事是
/// 8 的圆点，只表示状态。做完是绿色，进行中是品牌紫，其余是灰色；超时由段名旁
/// 或「下一步」上的文字说明，不在每一行标红。
class TodayStatusMark extends StatelessWidget {
  const TodayStatusMark({
    required this.step,
    required this.onTap,
    this.enabled = true,
    super.key,
  });

  final TodayStep step;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    if (!step.manual) {
      final color = switch (step.status) {
        TodayStepStatus.done => TodayPalette.good,
        TodayStepStatus.doing => TodayPalette.brand,
        TodayStepStatus.skipped => AppColors.line,
        _ => AppColors.textPlaceholder,
      };
      return ExcludeSemantics(
        child: Center(
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      );
    }
    final Widget mark = switch (step.status) {
      TodayStepStatus.done => const _Circle(
        fill: TodayPalette.good,
        icon: Icons.check_rounded,
        iconColor: AppColors.onBrand,
      ),
      TodayStepStatus.doing => const _Circle(
        border: TodayPalette.brand,
        dot: TodayPalette.brand,
      ),
      TodayStepStatus.skipped => const _Circle(
        fill: AppColors.surfaceSubtle,
        icon: Icons.remove_rounded,
        iconColor: AppColors.textTertiary,
      ),
      _ => const _Circle(border: AppColors.textTertiary),
    };
    if (step.status == TodayStepStatus.skipped) {
      return ExcludeSemantics(child: Center(child: mark));
    }
    return AppPressable(
      enabled: enabled,
      semanticLabel: step.done ? '取消打勾：${step.title}' : '打勾：${step.title}',
      onTap: onTap,
      child: SizedBox.expand(child: Center(child: mark)),
    );
  }
}

class _Circle extends StatelessWidget {
  const _Circle({this.fill, this.border, this.icon, this.iconColor, this.dot});

  final Color? fill;
  final Color? border;
  final IconData? icon;
  final Color? iconColor;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final glyph = icon;
    final center = dot;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill ?? AppColors.surface,
        border: border == null ? null : Border.all(color: border!, width: 1.5),
      ),
      child: glyph != null
          ? Icon(glyph, size: 14, color: iconColor)
          : (center == null
                ? null
                : Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: center,
                      shape: BoxShape.circle,
                    ),
                  )),
    );
  }
}
