import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// 今日页的时钟：每到整分钟走一次。
///
/// 只有用到时间的地方（页头的问候、时间线上「现在」所在的那一段）听它，
/// 走时不会让整页重建。
class TodayClock extends StatefulWidget {
  const TodayClock({required this.child, this.now, super.key});

  final Widget child;

  /// 取当前时间；测试里传固定的时刻。
  final DateTime Function()? now;

  /// 当前时间；页面外（单独渲染的部件）用真实时间。
  static ValueListenable<DateTime> of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<_TodayClockScope>();
    return scope?.time ?? ValueNotifier<DateTime>(DateTime.now());
  }

  @override
  State<TodayClock> createState() => _TodayClockState();
}

class _TodayClockState extends State<TodayClock> {
  late final ValueNotifier<DateTime> _time = ValueNotifier(_read());
  Timer? _timer;

  DateTime _read() => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final now = _read();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(const Duration(minutes: 1));
    _timer = Timer(next.difference(now), () {
      if (!mounted) return;
      _time.value = _read();
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _TodayClockScope(time: _time, child: widget.child);
}

class _TodayClockScope extends InheritedWidget {
  const _TodayClockScope({required this.time, required super.child});

  final ValueNotifier<DateTime> time;

  @override
  bool updateShouldNotify(_TodayClockScope oldWidget) => oldWidget.time != time;
}
