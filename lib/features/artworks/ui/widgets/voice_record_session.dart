import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/audio/recording/recording_bytes_loader.dart';
import '../../../../core/audio/recording/recording_capture.dart';

/// 上传一段语音，返回可保存的路径；失败返回 null。
typedef ArtworkVoiceUpload =
    Future<String?> Function(Uint8List bytes, String filename);

enum VoiceRecordPhase {
  idle,

  /// 手指已经按下，正在问麦克风权限、启动录音。
  starting,
  recording,
  uploading,
}

/// 一次按住说话是怎么结束的。
enum VoiceRecordEnd {
  saved,

  /// 上滑后松手。
  cancelled,
  tooShort,

  /// 没有麦克风权限。
  denied,

  /// 录音没能开始。
  failed,
  uploadFailed,
}

/// 一次「按住说话」：从手指按下到语音上传完。页面上同一时间只有一段在录，
/// 所以一个页面共用一个；[owner] 记着这一段是给谁录的（哪一处定点点评、哪一个
/// 语音输入条），界面据此显示「上传中」。
///
/// 这里只管录音和上传，不碰界面：整屏的录音画面在 `voice_record_overlay.dart`，
/// 提示语由调用方按 [VoiceRecordEnd] 给。
class VoiceRecordSession extends ChangeNotifier {
  VoiceRecordSession({int maxSeconds = VoiceRecordSession.maxSeconds})
    : limitSeconds = maxSeconds > 0
          ? maxSeconds
          : VoiceRecordSession.maxSeconds;

  /// 一段语音最长多少秒，到时自动结束并上传。
  static const maxSeconds = 120;

  /// 当前这一个录音会话采用的秒数上限。
  final int limitSeconds;

  /// 手指从按下的位置向上移动超过这么多，松手就取消。
  static const cancelDistance = 72.0;

  /// 测试和页面预览里换成不碰麦克风的替身。
  @visibleForTesting
  static RecordingCapture Function()? debugCreateCapture;

  /// 测试和页面预览里换成不读文件的替身。
  @visibleForTesting
  static Future<Uint8List> Function(String path)? debugLoadBytes;

  /// 实时音量，0–1。录音画面按它起伏。
  final ValueNotifier<double> level = ValueNotifier<double>(0);

  RecordingCapture? _capture;
  StreamSubscription<double>? _amplitudes;
  Timer? _timer;
  ArtworkVoiceUpload? _upload;
  void Function(VoiceRecordEnd end, String path, int seconds)? _onEnd;
  bool _released = false;
  bool _disposed = false;

  VoiceRecordPhase _phase = VoiceRecordPhase.idle;
  Object? _owner;
  int _seconds = 0;
  bool _willCancel = false;

  VoiceRecordPhase get phase => _phase;
  int get seconds => _seconds;

  /// 手指已经滑到取消的位置，这时松手不保存。
  bool get willCancel => _willCancel;
  bool get busy => _phase != VoiceRecordPhase.idle;

  /// 手指还按着（录音画面亮着）。
  bool get holding =>
      _phase == VoiceRecordPhase.starting ||
      _phase == VoiceRecordPhase.recording;

  int get remainingSeconds => (limitSeconds - _seconds).clamp(0, limitSeconds);

  /// 这一段是不是给 [owner] 录的。
  bool isFor(Object owner) => busy && _owner == owner;

  /// 手指按下：开始录。已经有一段在录或在上传时返回 false。
  /// 结束时（无论怎么结束）回调一次 [onEnd]，只有 [VoiceRecordEnd.saved] 带路径和秒数。
  bool begin({
    required Object owner,
    required ArtworkVoiceUpload upload,
    required void Function(VoiceRecordEnd end, String path, int seconds) onEnd,
  }) {
    if (busy || _disposed) {
      return false;
    }
    _owner = owner;
    _upload = upload;
    _onEnd = onEnd;
    _released = false;
    _willCancel = false;
    _seconds = 0;
    level.value = 0;
    _phase = VoiceRecordPhase.starting;
    notifyListeners();
    unawaited(_start());
    return true;
  }

  Future<void> _start() async {
    final capture =
        _capture ??
        (_capture = (debugCreateCapture ?? createRecordingCapture)());
    bool allowed;
    try {
      allowed = await capture.hasPermission();
    } catch (_) {
      allowed = false;
    }
    if (_disposed) {
      return;
    }
    if (!allowed) {
      _finish(VoiceRecordEnd.denied);
      return;
    }
    try {
      await capture.start(path: buildTemporaryRecordingPath());
    } catch (_) {
      if (!_disposed) {
        _finish(VoiceRecordEnd.failed);
      }
      return;
    }
    if (_disposed) {
      unawaited(capture.cancel());
      return;
    }
    // 权限弹窗还没关、录音还没起来时手指已经抬起：这一段不算。
    if (_released) {
      unawaited(capture.cancel());
      _finish(_willCancel ? VoiceRecordEnd.cancelled : VoiceRecordEnd.tooShort);
      return;
    }
    _phase = VoiceRecordPhase.recording;
    notifyListeners();
    _amplitudes = capture.amplitudes.listen((amplitude) {
      if (_phase == VoiceRecordPhase.recording) {
        level.value = _normalize(amplitude);
      }
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_phase != VoiceRecordPhase.recording) {
        return;
      }
      _seconds++;
      notifyListeners();
      if (_seconds >= limitSeconds) {
        unawaited(_stopAndUpload());
      }
    });
  }

  /// 有的平台给 0–1，有的给分贝（约 -50 到 0）。
  static double _normalize(double amplitude) {
    if (amplitude >= 0.0 && amplitude <= 1.0) {
      return amplitude;
    }
    return ((amplitude + 50.0) / 50.0).clamp(0.0, 1.0);
  }

  /// 手指移动：[dy] 是相对按下位置的纵向位移，向上为负。
  void move(double dy) {
    if (!holding) {
      return;
    }
    final cancel = dy < -cancelDistance;
    if (cancel != _willCancel) {
      _willCancel = cancel;
      notifyListeners();
    }
  }

  /// 手指抬起：够一秒就上传，上滑过了取消线或太短就丢掉。
  void release() {
    switch (_phase) {
      case VoiceRecordPhase.starting:
        _released = true;
      case VoiceRecordPhase.recording:
        if (_willCancel) {
          _discard(VoiceRecordEnd.cancelled);
        } else if (_seconds < 1) {
          _discard(VoiceRecordEnd.tooShort);
        } else {
          unawaited(_stopAndUpload());
        }
      case VoiceRecordPhase.idle:
      case VoiceRecordPhase.uploading:
        break;
    }
  }

  void _stopListening() {
    unawaited(_amplitudes?.cancel());
    _amplitudes = null;
    _timer?.cancel();
    _timer = null;
  }

  void _discard(VoiceRecordEnd end) {
    _stopListening();
    unawaited(_capture?.cancel());
    _finish(end);
  }

  Future<void> _stopAndUpload() async {
    if (_phase != VoiceRecordPhase.recording) {
      return;
    }
    final seconds = _seconds;
    _stopListening();
    _phase = VoiceRecordPhase.uploading;
    _willCancel = false;
    level.value = 0;
    notifyListeners();
    String? recorded;
    try {
      recorded = await _capture?.stop();
    } catch (_) {
      recorded = null;
    }
    if (_disposed) {
      return;
    }
    if (recorded == null || recorded.isEmpty) {
      _finish(VoiceRecordEnd.tooShort);
      return;
    }
    String? saved;
    try {
      final bytes = await (debugLoadBytes ?? loadRecordedBytes)(recorded);
      final webm = recorded.contains('.webm') || recorded.startsWith('blob:');
      final stamp = DateTime.now().millisecondsSinceEpoch;
      saved = await _upload?.call(
        bytes,
        'artwork_voice_$stamp.${webm ? 'webm' : 'm4a'}',
      );
    } catch (_) {
      saved = null;
    }
    if (_disposed) {
      return;
    }
    if (saved == null || saved.isEmpty) {
      _finish(VoiceRecordEnd.uploadFailed);
    } else {
      _finish(VoiceRecordEnd.saved, path: saved, seconds: seconds);
    }
  }

  void _finish(VoiceRecordEnd end, {String path = '', int seconds = 0}) {
    final onEnd = _onEnd;
    _onEnd = null;
    _upload = null;
    _owner = null;
    _phase = VoiceRecordPhase.idle;
    _willCancel = false;
    level.value = 0;
    notifyListeners();
    onEnd?.call(end, path, seconds);
  }

  @override
  void dispose() {
    _disposed = true;
    _stopListening();
    final capture = _capture;
    if (capture != null) {
      if (holding) {
        unawaited(capture.cancel());
      }
      unawaited(capture.dispose());
    }
    if (busy) {
      // 页面先走了：让还亮着的录音画面收起来，这一段不再回调。
      _onEnd = null;
      _phase = VoiceRecordPhase.idle;
      notifyListeners();
    }
    level.dispose();
    super.dispose();
  }
}
