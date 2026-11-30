import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../state/artwork_voice_player.dart';

/// 语音时长的短写法：`12″`、`1′05″`。
String artworkVoiceLength(int seconds) {
  if (seconds < 60) {
    return '$seconds″';
  }
  return '${seconds ~/ 60}′${(seconds % 60).toString().padLeft(2, '0')}″';
}

/// 图上有语音的那一处，编号旁边接出来的语音标签：三根声波条加时长，白底墨字，
/// 深浅的画上都看得清。左端压在编号下面，看起来是从编号里伸出来的。
///
/// 这段语音在播时换成品牌紫底、白字，声波条起伏，时长变成剩余秒数的倒计时；
/// 播完回到原样。
class ArtworkMarkVoiceTag extends ConsumerWidget {
  const ArtworkMarkVoiceTag({
    required this.playKey,
    required this.seconds,
    this.flip = false,
    super.key,
  });

  /// 这段语音在页面共用播放器里的键。
  final String playKey;

  /// 录的时候记下的时长；0 表示不知道，只画声波条。
  final int seconds;

  /// 标签在编号左边（编号靠近画的右边时）。
  final bool flip;

  static const double height = 22;

  /// 压在编号下面的那一段：编号半径加一点间隙。
  static const double _under = 18;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (playing, remaining) = ref.watch(
      artworkVoicePlayerProvider.select((playback) {
        if (!playback.isActive(playKey) || !playback.playing) {
          return (false, 0);
        }
        final left = playback.durationMs - playback.positionMs;
        return (true, (left / 1000).ceil().clamp(0, 5999));
      }),
    );
    final front = playing ? AppColors.onBrand : AppColors.ink;
    final shown = playing && remaining > 0 ? remaining : seconds;
    final content = <Widget>[
      _VoiceBars(color: front, moving: playing),
      if (shown > 0) ...[
        const SizedBox(width: 4),
        Text(
          artworkVoiceLength(shown),
          maxLines: 1,
          softWrap: false,
          style: AppText.number(size: 12, color: front).copyWith(height: 1),
        ),
      ],
    ];
    const outer = Radius.circular(height / 2);
    return Container(
      height: height,
      alignment: Alignment.center,
      padding: EdgeInsets.only(
        left: flip ? 8 : _under,
        right: flip ? _under : 8,
      ),
      decoration: BoxDecoration(
        color: playing ? AppColors.brand : AppColors.surface,
        borderRadius: flip
            ? const BorderRadius.horizontal(left: outer)
            : const BorderRadius.horizontal(right: outer),
        // 浅色的画纸上白底不显，描一圈很淡的边。
        border: playing ? null : Border.all(color: const Color(0x24000000)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: flip ? content.reversed.toList() : content,
      ),
    );
  }
}

/// 三根声波条。[moving] 时起伏（正在播），否则静止。
class _VoiceBars extends StatefulWidget {
  const _VoiceBars({required this.color, required this.moving});

  final Color color;
  final bool moving;

  @override
  State<_VoiceBars> createState() => _VoiceBarsState();
}

class _VoiceBarsState extends State<_VoiceBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _VoiceBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moving != widget.moving) {
      _sync();
    }
  }

  void _sync() {
    if (widget.moving) {
      _beat.repeat();
    } else {
      _beat
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(10, 12),
      painter: _VoiceBarsPainter(
        beat: _beat,
        color: widget.color,
        moving: widget.moving,
      ),
    );
  }
}

class _VoiceBarsPainter extends CustomPainter {
  _VoiceBarsPainter({
    required this.beat,
    required this.color,
    required this.moving,
  }) : super(repaint: beat);

  final Animation<double> beat;
  final Color color;
  final bool moving;

  static const _rest = <double>[5, 11, 7];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final tall = moving
          ? 4 + 7 * math.sin(math.pi * ((beat.value + i / 3) % 1.0)).abs()
          : _rest[i];
      final x = 1 + i * 4.0;
      // 线帽各占 1，画出来的高度正好是 tall。
      canvas.drawLine(
        Offset(x, size.height / 2 - tall / 2 + 1),
        Offset(x, size.height / 2 + tall / 2 - 1),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_VoiceBarsPainter old) =>
      old.color != color || old.moving != moving;
}
