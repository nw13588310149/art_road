import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../../core/ui/ui.dart';
import 'voice_record_session.dart';

/// 按住说话：亮起整屏的录音画面并开始录。手指的移动和抬起由调用方转给
/// [VoiceRecordSession.move] / [VoiceRecordSession.release]。
///
/// - [origin]：手指按下的位置（整屏坐标），取消键出现在它上方；
/// - [spot]：正在说的那一处在画上的位置（整屏坐标），那里留一圈亮的；
/// - [title]：说的是什么，例如「第 3 处」。
///
/// 录好并上传后回调 [onSaved]；其他结局给出提示后回调 [onDiscarded]。
/// 已经有一段在录或在上传时返回 false。
bool startVoiceRecording(
  BuildContext context, {
  required VoiceRecordSession session,
  required Object owner,
  required ArtworkVoiceUpload upload,
  required void Function(String path, int seconds) onSaved,
  void Function(VoiceRecordEnd end)? onDiscarded,
  Offset? origin,
  Offset? spot,
  String title = '',
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final started = session.begin(
    owner: owner,
    upload: upload,
    onEnd: (end, path, seconds) {
      if (end == VoiceRecordEnd.saved) {
        HapticFeedback.lightImpact();
        onSaved(path, seconds);
        return;
      }
      if (context.mounted) {
        final message = voiceRecordEndMessage(end);
        if (end == VoiceRecordEnd.cancelled || end == VoiceRecordEnd.tooShort) {
          AppToast.showInfo(context, message);
        } else {
          AppToast.showError(context, message);
        }
      }
      onDiscarded?.call(end);
    },
  );
  if (!started) {
    return false;
  }
  HapticFeedback.mediumImpact();
  if (overlay != null) {
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => VoiceRecordOverlay(
        session: session,
        origin: origin,
        spot: spot,
        title: title,
        onClosed: () {
          if (entry.mounted) {
            entry.remove();
          }
          entry.dispose();
        },
      ),
    );
    overlay.insert(entry);
  }
  return true;
}

/// 一段语音没有保存下来时给用户的话。
String voiceRecordEndMessage(VoiceRecordEnd end) => switch (end) {
  VoiceRecordEnd.saved => '',
  VoiceRecordEnd.cancelled => '已取消，这段语音没有保存',
  VoiceRecordEnd.tooShort => '说话时间太短，按住多说一会儿',
  VoiceRecordEnd.denied => '请允许使用麦克风后重试',
  VoiceRecordEnd.failed => '无法开始录制，请检查麦克风权限',
  VoiceRecordEnd.uploadFailed => '语音上传失败，请重试',
};

const _scrim = Color(0xFF0D0A24);
const _scrimCancel = Color(0xFF26090F);
const _glow = <Color>[
  Color(0xFF715EFE),
  Color(0xFFA99BFF),
  Color(0xFF5E8BFE),
  Color(0xFFC8A5FF),
  Color(0xFF715EFE),
];
const _glowCancel = <Color>[
  Color(0xFFE5484D),
  Color(0xFFFF9A9A),
  Color(0xFFE5484D),
];
const _wave = Color(0xFFB9AEFF);
const _waveCancel = Color(0xFFFFA8A8);

/// 整屏的录音画面：画面压暗，说的那一处留一圈亮的并向外泛起波纹，屏幕四边
/// 一圈随音量呼吸的光，中间一组声波、计时和提示。手指上滑到取消键时整屏转红。
///
/// 淡入淡出 180 毫秒；声波、波纹和光是录音状态本身的显示，随音量变化。系统
/// 设置了「减弱动态效果」时不流动，只随音量起伏。
class VoiceRecordOverlay extends StatefulWidget {
  const VoiceRecordOverlay({
    required this.session,
    required this.onClosed,
    this.origin,
    this.spot,
    this.title = '',
    super.key,
  });

  final VoiceRecordSession session;
  final VoidCallback onClosed;
  final Offset? origin;
  final Offset? spot;
  final String title;

  @override
  State<VoiceRecordOverlay> createState() => _VoiceRecordOverlayState();
}

class _VoiceRecordOverlayState extends State<VoiceRecordOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  late final Ticker _ticker = createTicker(_onTick);

  /// 画面的时间（秒）和平滑后的音量，每帧更新，只触发重画。
  final _frame = ValueNotifier<_Frame>(const _Frame(0, 0));
  double _level = 0;
  bool _closing = false;
  bool _cancel = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
    _fade.forward();
    _ticker.start();
    if (!widget.session.holding) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    _ticker.dispose();
    _fade.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final target = widget.session.level.value;
    // 起得快、落得慢，声波不抖。
    _level += (target - _level) * (target > _level ? 0.4 : 0.08);
    _frame.value = _Frame(
      elapsed.inMicroseconds / Duration.microsecondsPerSecond,
      _level,
    );
  }

  void _onSession() {
    if (!mounted) {
      return;
    }
    final session = widget.session;
    if (!session.holding) {
      _close();
      return;
    }
    if (session.willCancel != _cancel) {
      _cancel = session.willCancel;
      HapticFeedback.selectionClick();
    }
    setState(() {});
  }

  void _close() {
    if (_closing || !mounted) {
      return;
    }
    _closing = true;
    _ticker.stop();
    _fade.reverse().whenComplete(widget.onClosed);
  }

  static String _clock(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final size = MediaQuery.sizeOf(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final cancel = _cancel;
    final spot = widget.spot;
    final origin = widget.origin;
    // 说的那一处在屏幕下半部时，声波和计时放到上面，不压住它。
    final atTop = spot != null && spot.dy > size.height * 0.52;
    final remaining = session.remainingSeconds;
    final hint = cancel
        ? '松开手指，这段语音不保存'
        : (remaining <= 10 ? '还可以说 $remaining 秒 · 松开结束' : '松开结束 · 上滑取消');
    final title = widget.title.isEmpty ? '正在录音' : '${widget.title} · 正在录音';
    final soft = AppColors.onBrand.withValues(alpha: 0.72);
    return AbsorbPointer(
      child: FadeTransition(
        opacity: _fade,
        child: Material(
          type: MaterialType.transparency,
          child: Semantics(
            container: true,
            liveRegion: true,
            label: '$title，$hint',
            child: ExcludeSemantics(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _StagePainter(
                        frame: _frame,
                        spot: spot,
                        cancel: cancel,
                        still: still,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: atTop ? 44 : null,
                    bottom: atTop ? null : 44,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: AppText.body14.copyWith(color: soft),
                        ),
                        RepaintBoundary(
                          child: CustomPaint(
                            size: Size(math.min(size.width * 0.72, 840), 132),
                            painter: _WavePainter(
                              frame: _frame,
                              cancel: cancel,
                              still: still,
                            ),
                          ),
                        ),
                        Text(
                          _clock(session.seconds),
                          style: AppText.number(
                            size: 32,
                            color: AppColors.onBrand,
                          ),
                        ),
                        const SizedBox(height: AppSpace.s4),
                        Text(
                          hint,
                          style: AppText.body14.copyWith(
                            color: cancel ? AppColors.onBrand : soft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (origin != null)
                    Positioned(
                      left: (origin.dx - _CancelKey.extent / 2).clamp(
                        16.0,
                        math.max(16.0, size.width - _CancelKey.extent - 16),
                      ),
                      top:
                          (origin.dy -
                                  VoiceRecordSession.cancelDistance -
                                  _CancelKey.extent -
                                  12)
                              .clamp(
                                16.0,
                                math.max(
                                  16.0,
                                  size.height - _CancelKey.extent - 16,
                                ),
                              ),
                      child: _CancelKey(active: cancel),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@immutable
class _Frame {
  const _Frame(this.time, this.level);

  final double time;
  final double level;
}

/// 手指上方的取消键：滑到它上面变红，这时松手不保存。
class _CancelKey extends StatelessWidget {
  const _CancelKey({required this.active});

  final bool active;

  static const extent = 56.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: extent,
      height: extent,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active
            ? AppColors.danger
            : AppColors.onBrand.withValues(alpha: 0.14),
        border: Border.all(
          color: AppColors.onBrand.withValues(alpha: active ? 0.9 : 0.36),
          width: active ? 2 : 1,
        ),
      ),
      child: Icon(
        Icons.close_rounded,
        size: active ? 28 : 24,
        color: AppColors.onBrand,
      ),
    );
  }
}

/// 压暗的画面、说的那一处的亮圈和波纹、屏幕四边的光。
class _StagePainter extends CustomPainter {
  _StagePainter({
    required this.frame,
    required this.spot,
    required this.cancel,
    required this.still,
  }) : super(repaint: frame);

  final ValueNotifier<_Frame> frame;
  final Offset? spot;
  final bool cancel;
  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final level = frame.value.level;
    final time = still ? 0.0 : frame.value.time;
    final center = spot;

    // 压暗，说的那一处挖出一圈渐隐的亮区。
    canvas.saveLayer(rect, Paint());
    canvas.drawRect(
      rect,
      Paint()..color = (cancel ? _scrimCancel : _scrim).withValues(alpha: 0.7),
    );
    if (center != null) {
      final radius = 104 + 24 * level;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = const RadialGradient(
            colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
            stops: [0, 0.5, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
    canvas.restore();

    // 从那一处向外泛开的三圈波纹，声音越大越清楚。
    if (center != null) {
      final color = cancel ? _waveCancel : AppColors.onBrand;
      for (var i = 0; i < 3; i++) {
        final phase = still ? (i + 1) / 4 : (time * 0.5 + i / 3) % 1.0;
        final fade = (1 - phase) * (1 - phase);
        canvas.drawCircle(
          center,
          26 + phase * (96 + 56 * level),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 + 1.5 * level
            ..color = color.withValues(alpha: fade * (0.22 + 0.5 * level)),
        );
      }
    }

    // 屏幕四边一圈随音量呼吸的光，颜色慢慢绕着转。
    canvas.save();
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 20 + 44 * level
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 24 + 16 * level)
        ..color = Color.fromRGBO(255, 255, 255, 0.62 + 0.38 * level)
        ..shader = SweepGradient(
          colors: cancel ? _glowCancel : _glow,
          transform: GradientRotation(time * 0.7),
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.spot != spot || old.cancel != cancel || old.still != still;
}

/// 声波：几条相位、频率不同的正弦线叠在一起，两头收细，振幅跟着音量。
class _WavePainter extends CustomPainter {
  _WavePainter({required this.frame, required this.cancel, required this.still})
    : super(repaint: frame);

  final ValueNotifier<_Frame> frame;
  final bool cancel;
  final bool still;

  /// 每条线：振幅比例、频率、流动速度、不透明度、线宽。
  static const _lines = <(double, double, double, double, double)>[
    (0.34, 5.4, -6.0, 0.28, 1.0),
    (-0.86, 1.7, 2.9, 0.32, 1.5),
    (0.52, 4.2, 4.4, 0.42, 1.5),
    (0.74, 3.0, -3.6, 0.6, 2.0),
    (1.0, 2.2, 5.0, 1.0, 2.5),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final level = frame.value.level;
    final time = still ? 0.0 : frame.value.time;
    final color = cancel ? _waveCancel : _wave;
    final mid = size.height / 2;
    final amplitude = (size.height / 2 - 6) * (0.1 + 0.9 * level);

    canvas.drawLine(
      Offset(0, mid),
      Offset(size.width, mid),
      Paint()
        ..strokeWidth = 1
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: 0.32),
            color.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );

    const steps = 120;
    for (var index = 0; index < _lines.length; index++) {
      final (gain, frequency, speed, alpha, width) = _lines[index];
      final path = Path();
      for (var i = 0; i <= steps; i++) {
        final x = i / steps * 2 - 1;
        final envelope = math.pow(4 / (4 + math.pow(x * 2.4, 4)), 2);
        final y =
            math.sin(frequency * math.pi * x - time * speed + index) *
            amplitude *
            gain *
            envelope;
        final dx = i / steps * size.width;
        if (i == 0) {
          path.moveTo(dx, mid + y);
        } else {
          path.lineTo(dx, mid + y);
        }
      }
      final main = index == _lines.length - 1;
      if (main) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
            ..color = color.withValues(alpha: 0.55),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = (main ? AppColors.onBrand : color).withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.cancel != cancel || old.still != still;
}
