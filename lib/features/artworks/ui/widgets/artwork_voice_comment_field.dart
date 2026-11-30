import 'package:flutter/material.dart';

import '../../../../core/constants/app_assets.dart';
import '../../../../core/theme/app_font.dart';
import '../../../../core/ui/ui.dart';
import '../../../smart_campus/ui/widgets/homework_asset_icon.dart';
import '../../../smart_campus/ui/widgets/homework_voice_comment.dart';
import 'artwork_voice_note.dart';
import 'voice_record_overlay.dart';
import 'voice_record_session.dart';

export 'voice_record_session.dart' show ArtworkVoiceUpload;

/// 语音评语：按住右侧话筒说话，整屏亮起录音画面，松开后上传，上滑取消；已有
/// 语音显示为可播放的气泡，可以重录或删除。话筒和气泡的尺寸、图标照原版作品
/// 点评抽屉里的语音点评（R `teacher_homework_review_view.dart` 3425–3800）。
class ArtworkVoiceCommentField extends StatefulWidget {
  const ArtworkVoiceCommentField({
    required this.path,
    required this.seconds,
    required this.onUpload,
    required this.onChanged,
    this.session,
    this.owner,
    this.playKey,
    this.title = '',
    this.spot,
    super.key,
  });

  /// 已上传语音的路径；没有时为空。
  final String path;
  final int seconds;
  final ArtworkVoiceUpload onUpload;
  final void Function(String path, int seconds) onChanged;

  /// 页面共用的录音；不传时自己建一个。和 [owner] 一起传时，别处给同一个
  /// [owner] 录的语音（长按画面直接说）在这里也显示「上传中」。
  final VoiceRecordSession? session;
  final Object? owner;

  /// 传入时已有的语音走页面共用的播放器（[ArtworkVoiceNoteBar]），和页面上
  /// 其他语音不会同时响。
  final String? playKey;

  /// 录音画面上写的是给什么录的，例如「第 3 处」。
  final String title;

  /// 说的那一处在屏幕上的位置；录音画面在那里留一圈亮的。
  final Offset? Function()? spot;

  @override
  State<ArtworkVoiceCommentField> createState() =>
      _ArtworkVoiceCommentFieldState();
}

class _ArtworkVoiceCommentFieldState extends State<ArtworkVoiceCommentField> {
  VoiceRecordSession? _own;
  late VoiceRecordSession _session;

  /// 已有语音时点了「重录」：先回到按住说话的样子，录好才替换。
  bool _rerecord = false;

  Object get _owner => widget.owner ?? this;
  bool get _hasVoice => widget.path.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    _session = widget.session ?? (_own ??= VoiceRecordSession());
    _session.addListener(_onSession);
  }

  @override
  void didUpdateWidget(covariant ArtworkVoiceCommentField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      _session.removeListener(_onSession);
      _attach();
    }
    if (oldWidget.path != widget.path) {
      _rerecord = false;
    }
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    _own?.dispose();
    super.dispose();
  }

  void _onSession() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onPressStart(Offset origin) {
    startVoiceRecording(
      context,
      session: _session,
      owner: _owner,
      upload: widget.onUpload,
      origin: origin,
      spot: widget.spot?.call(),
      title: widget.title,
      onSaved: (path, seconds) {
        if (mounted) {
          setState(() => _rerecord = false);
          widget.onChanged(path, seconds);
        }
      },
    );
  }

  void _delete() {
    setState(() => _rerecord = false);
    widget.onChanged('', 0);
  }

  @override
  Widget build(BuildContext context) {
    final mine = _session.isFor(_owner);
    if (mine && _session.phase == VoiceRecordPhase.uploading) {
      return _buildBar(
        left: const _HintBar(text: '语音上传中…', loading: true),
        enabled: false,
      );
    }
    if (mine) {
      return _buildBar(
        left: const _HintBar(text: '正在录音…'),
        enabled: true,
        recording: true,
      );
    }
    if (_hasVoice && !_rerecord) {
      final playKey = widget.playKey;
      return Row(
        children: [
          Expanded(
            child: playKey == null
                ? HomeworkVoiceCommentBubble(
                    key: ValueKey('${widget.path}-${widget.seconds}'),
                    relativePath: widget.path,
                    durationSec: widget.seconds,
                    accent: AppColors.brand,
                    background: AppColors.brandWash,
                  )
                : ArtworkVoiceNoteBar(
                    playKey: playKey,
                    source: widget.path,
                    seconds: widget.seconds,
                  ),
          ),
          const SizedBox(width: 8),
          _MiniAction(
            asset: AppAssets.homeworkReviewVoiceIcon,
            semanticLabel: '重新录制语音评语',
            onTap: () => setState(() => _rerecord = true),
          ),
          const SizedBox(width: 6),
          _MiniAction(
            asset: AppAssets.homeworkReviewDeleteIcon,
            semanticLabel: '删除语音评语',
            onTap: _delete,
          ),
        ],
      );
    }
    return _buildBar(
      left: _HintBar(text: _hasVoice ? '按住话筒重新说，松开后替换原来的语音' : '按住话筒说话，松开结束'),
      // 别处正在录或上传时先不接新的一段。
      enabled: !_session.busy,
    );
  }

  Widget _buildBar({
    required Widget left,
    required bool enabled,
    bool recording = false,
  }) {
    return SizedBox(
      height: 48,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 8),
          _HoldButton(
            recording: recording,
            enabled: enabled,
            onTap: () => AppToast.showInfo(context, '按住话筒说话，松开结束'),
            onPressStart: _onPressStart,
            onPressMove: _session.move,
            onPressEnd: _session.release,
          ),
        ],
      ),
    );
  }
}

/// 话筒按钮左侧的灰底说明条，与按钮等高。
class _HintBar extends StatelessWidget {
  const _HintBar({required this.text, this.loading = false});

  final String text;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: const BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
      child: Row(
        children: [
          if (loading) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.brand,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.2,
                color: loading
                    ? AppColors.textSecondary
                    : AppColors.textPlaceholder,
                fontFamily: 'PingFang SC',
                fontWeight: AppFont.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 48×48 的按住说话按钮。点一下只给提示：要按住才录。
class _HoldButton extends StatelessWidget {
  const _HoldButton({
    required this.recording,
    required this.enabled,
    required this.onTap,
    required this.onPressStart,
    required this.onPressMove,
    required this.onPressEnd,
  });

  final bool recording;
  final bool enabled;
  final VoidCallback onTap;

  /// 手指按下的位置（整屏坐标）。
  final ValueChanged<Offset> onPressStart;

  /// 相对按下位置的纵向位移，向上为负。
  final ValueChanged<double> onPressMove;
  final VoidCallback onPressEnd;

  static const _size = 48.0;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: '按住说话，录制语音评语',
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled && !recording ? onTap : null,
          onLongPressStart: enabled
              ? (details) => onPressStart(details.globalPosition)
              : null,
          onLongPressMoveUpdate: enabled
              ? (details) => onPressMove(details.offsetFromOrigin.dy)
              : null,
          onLongPressEnd: enabled ? (_) => onPressEnd() : null,
          onLongPressCancel: enabled ? onPressEnd : null,
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(10)),
            child: SizedBox(
              width: _size,
              height: _size,
              child: ExcludeSemantics(
                child: HomeworkAssetIcon(
                  recording
                      ? AppAssets.homeworkReviewVoiceActiveIcon
                      : AppAssets.homeworkReviewVoiceIcon,
                  size: _size,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 36×36 的图标按钮（重录、删除），用原版作品点评的图标。
class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.asset,
    required this.semanticLabel,
    required this.onTap,
  });

  final String asset;
  final String semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppPressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: SizedBox(
        width: 36,
        height: 36,
        child: ExcludeSemantics(child: HomeworkAssetIcon(asset, size: 36)),
      ),
    );
  }
}
