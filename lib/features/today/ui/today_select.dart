import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/today_models.dart';
import '../state/today_controller.dart';

/// 页面按区块订阅看板。
///
/// 每次写操作接口都返回一份新解析的看板，模型没有按值比较，所以这里给每个区块取出
/// 它要用的那一部分，按内容比较：内容没变的区块不重建。
@immutable
class TodaySlice<T> {
  const TodaySlice(this.value, this._equals);

  final T value;
  final bool Function(T a, T b) _equals;

  @override
  bool operator ==(Object other) =>
      other is TodaySlice<T> && _equals(value, other.value);

  @override
  int get hashCode => 0;
}

/// 页面状态里一个区块要用的部分（看板之外还要筛选、提交中的事项时用它）。
ProviderListenable<TodaySlice<T>> todaySlice<T>(
  T Function(TodayState state) pick,
  bool Function(T a, T b) equals,
) => todayControllerProvider.select(
  (state) => TodaySlice<T>(pick(state), equals),
);

/// 看板里一个区块的内容；看板还没取到时为 null。
ProviderListenable<TodaySlice<T>?> todayBoardSlice<T>(
  T Function(TodayBoard board) pick,
  bool Function(T a, T b) equals,
) => todayControllerProvider.select((state) {
  final board = state.board;
  return board == null ? null : TodaySlice<T>(pick(board), equals);
});

// ───────────────────────── 按值比较 ─────────────────────────

bool _list<T>(List<T> a, List<T> b, bool Function(T a, T b) equals) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!equals(a[i], b[i])) return false;
  }
  return true;
}

bool _nullable<T>(T? a, T? b, bool Function(T a, T b) equals) {
  if (a == null || b == null) return a == null && b == null;
  return equals(a, b);
}

bool _deep(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_deep(a[key], b[key])) return false;
    }
    return true;
  }
  if (a is List && b is List) return _list<Object?>(a, b, _deep);
  return a == b;
}

bool sameTodayAction(TodayAction a, TodayAction b) =>
    a.label == b.label &&
    a.type == b.type &&
    a.route == b.route &&
    _deep(a.arguments, b.arguments) &&
    a.entry == b.entry &&
    a.report == b.report &&
    a.parameter == b.parameter &&
    a.campus == b.campus &&
    a.taskId == b.taskId &&
    a.parentId == b.parentId &&
    a.title == b.title &&
    a.subject == b.subject &&
    a.tool == b.tool &&
    a.keyword == b.keyword;

bool _action(TodayAction? a, TodayAction? b) =>
    _nullable(a, b, sameTodayAction);

bool _progress(TodayProgress? a, TodayProgress? b) => _nullable(
  a,
  b,
  (a, b) => a.done == b.done && a.total == b.total && a.unit == b.unit,
);

bool sameTodayStep(TodayStep a, TodayStep b) =>
    a.id == b.id &&
    a.kind == b.kind &&
    a.title == b.title &&
    a.detail == b.detail &&
    a.time == b.time &&
    a.endTime == b.endTime &&
    a.status == b.status &&
    a.required == b.required &&
    a.manual == b.manual &&
    a.tag == b.tag &&
    a.tagTone == b.tagTone &&
    a.subject == b.subject &&
    a.source == b.source &&
    a.minutes == b.minutes &&
    _progress(a.progress, b.progress) &&
    listEquals(a.guide, b.guide) &&
    _action(a.action, b.action) &&
    a.custom == b.custom &&
    a.snoozed == b.snoozed;

bool sameTodayGroup(TodayGroup a, TodayGroup b) =>
    a.id == b.id &&
    a.title == b.title &&
    a.caption == b.caption &&
    _list(a.steps, b.steps, sameTodayStep);

bool sameTodayGroups(List<TodayGroup> a, List<TodayGroup> b) =>
    _list(a, b, sameTodayGroup);

bool sameTodaySummary(TodaySummary a, TodaySummary b) =>
    a.total == b.total &&
    a.done == b.done &&
    a.remaining == b.remaining &&
    a.overdue == b.overdue &&
    a.streakDays == b.streakDays &&
    a.streakLabel == b.streakLabel;

bool _highlight(TodayHighlight a, TodayHighlight b) =>
    a.id == b.id &&
    a.label == b.label &&
    a.value == b.value &&
    a.unit == b.unit &&
    a.caption == b.caption &&
    a.icon == b.icon &&
    a.tone == b.tone &&
    a.ratio == b.ratio &&
    listEquals(a.trend, b.trend) &&
    _action(a.action, b.action);

bool sameTodayHighlights(List<TodayHighlight> a, List<TodayHighlight> b) =>
    _list(a, b, _highlight);

bool _headline(TodayHeadline? a, TodayHeadline? b) => _nullable(
  a,
  b,
  (a, b) =>
      a.value == b.value &&
      a.unit == b.unit &&
      a.label == b.label &&
      a.delta == b.delta &&
      a.deltaGood == b.deltaGood,
);

bool sameTodayChart(TodayChart a, TodayChart b) {
  if (identical(a, b)) return true;
  if (a.runtimeType != b.runtimeType ||
      a.id != b.id ||
      a.title != b.title ||
      a.subtitle != b.subtitle ||
      a.caption != b.caption ||
      a.empty != b.empty ||
      !_action(a.action, b.action) ||
      !_headline(a.headline, b.headline)) {
    return false;
  }
  return switch ((a, b)) {
    (TodayMetersChart a, TodayMetersChart b) => _list(
      a.rows,
      b.rows,
      (x, y) =>
          x.label == y.label &&
          x.value == y.value &&
          x.max == y.max &&
          x.text == y.text &&
          x.caption == y.caption &&
          x.tone == y.tone &&
          x.tag == y.tag,
    ),
    (TodayColumnsChart a, TodayColumnsChart b) =>
      a.unit == b.unit &&
          _list(
            a.items,
            b.items,
            (x, y) =>
                x.label == y.label &&
                x.value == y.value &&
                x.total == y.total &&
                x.emphasis == y.emphasis &&
                x.note == y.note,
          ),
    (TodayLineChart a, TodayLineChart b) =>
      a.unit == b.unit &&
          a.target == b.target &&
          a.targetLabel == b.targetLabel &&
          _list(
            a.points,
            b.points,
            (x, y) =>
                x.label == y.label && x.value == y.value && x.note == y.note,
          ),
    (TodayPartsChart a, TodayPartsChart b) =>
      a.unit == b.unit &&
          _list(
            a.parts,
            b.parts,
            (x, y) =>
                x.label == y.label && x.value == y.value && x.tone == y.tone,
          ),
    (TodayRoomsChart a, TodayRoomsChart b) => _list(
      a.rooms,
      b.rooms,
      (x, y) =>
          x.building == y.building &&
          x.name == y.name &&
          x.checked == y.checked &&
          x.total == y.total &&
          x.state == y.state,
    ),
    (TodayCompareChart a, TodayCompareChart b) =>
      listEquals(a.columns, b.columns) &&
          _list(
            a.rows,
            b.rows,
            (x, y) =>
                x.label == y.label &&
                _list(
                  x.cells,
                  y.cells,
                  (p, q) =>
                      p.value == q.value && p.max == q.max && p.text == q.text,
                ),
          ),
    _ => false,
  };
}

bool sameTodayPeople(TodayPeople? a, TodayPeople? b) => _nullable(
  a,
  b,
  (a, b) =>
      a.title == b.title &&
      a.empty == b.empty &&
      a.followLabel == b.followLabel &&
      _list(
        a.rows,
        b.rows,
        (x, y) =>
            x.id == y.id &&
            x.name == y.name &&
            x.detail == y.detail &&
            x.value == y.value &&
            x.followed == y.followed &&
            _action(x.action, y.action),
      ),
);

bool sameTodayShortcuts(List<TodayShortcut> a, List<TodayShortcut> b) => _list(
  a,
  b,
  (x, y) =>
      x.label == y.label &&
      x.icon == y.icon &&
      sameTodayAction(x.action, y.action),
);
