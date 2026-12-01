import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../artworks/ui/widgets/voice_record_overlay.dart';
import '../../../artworks/ui/widgets/voice_record_session.dart';
import '../../data/ai_chat_repository.dart';
import '../../state/ai_voice_input_state.dart';

/// 小美同学共用的语音转文字按钮；转写完成后只回填文字，不自动发送。
class AiVoiceInputButton extends ConsumerStatefulWidget {
  const AiVoiceInputButton({
    required this.onText,
    this.enabled = true,
    this.size = 32,
    this.borderRadius = 6,
    super.key,
  });

  final ValueChanged<String> onText;
  final bool enabled;
  final double size;
  final double borderRadius;

  @override
  ConsumerState<AiVoiceInputButton> createState() => _AiVoiceInputButtonState();
}

class _AiVoiceInputButtonState extends ConsumerState<AiVoiceInputButton> {
  late final VoiceRecordSession _session = VoiceRecordSession(maxSeconds: 60);
  final Object _owner = Object();
  bool _transcribing = false;
  String? _uploadError;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    _session.removeListener(_onSessionChanged);
    _session.dispose();
    super.dispose();
  }

  void _onSessionChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  bool get _busy =>
      _transcribing || _session.phase == VoiceRecordPhase.uploading;

  Future<String?> _upload(Uint8List bytes, String filename) async {
    final response = await ref
        .read(aiChatRepositoryProvider)
        .uploadAttachment(bytes: bytes, filename: filename);
    if (!response.isSuccess) {
      _uploadError = response.displayMsg;
      return null;
    }
    final data = response.data;
    if (data is String) {
      final trimmed = data.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    if (data is Map) {
      final path = '${data['path'] ?? data['url'] ?? data['fileUrl'] ?? ''}'
          .trim();
      return path.isEmpty ? null : path;
    }
    return null;
  }

  void _start(LongPressStartDetails details) {
    if (!widget.enabled || _busy) {
      return;
    }
    _uploadError = null;
    startVoiceRecording(
      context,
      session: _session,
      owner: _owner,
      upload: _upload,
      origin: details.globalPosition,
      title: '语音提问',
      onSaved: (path, _) => unawaited(_transcribe(path)),
      onDiscarded: (end) {
        if (end == VoiceRecordEnd.uploadFailed &&
            _uploadError != null &&
            _uploadError!.isNotEmpty &&
            mounted) {
          AppToast.showError(context, _uploadError!);
        }
      },
    );
  }

  Future<void> _transcribe(String path) async {
    if (!mounted) {
      return;
    }
    setState(() => _transcribing = true);
    try {
      final text = await ref.read(aiChatRepositoryProvider).transcribe(path);
      if (mounted) {
        widget.onText(text);
      }
    } catch (error) {
      if (mounted) {
        final message = error is AiChatRepositoryException
            ? error.message
            : '语音转写失败，请稍后重试';
        AppToast.showError(context, message);
        if (error is AiChatRepositoryException && error.voiceInputClosed) {
          ref.read(aiVoiceInputClosedProvider.notifier).state = true;
        }
      }
    } finally {
      if (mounted) {
        setState(() => _transcribing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(aiVoiceInputClosedProvider)) {
      return const SizedBox.shrink();
    }
    final busy = _busy;
    final canInteract = widget.enabled && !busy;
    return Semantics(
      button: true,
      enabled: canInteract,
      label: busy ? '正在转写语音' : '按住说话',
      excludeSemantics: true,
      child: MouseRegion(
        cursor: canInteract
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canInteract && !_session.holding
              ? () => AppToast.showInfo(context, '按住话筒说话，松开结束')
              : null,
          onLongPressStart: canInteract ? _start : null,
          onLongPressMoveUpdate: (details) {
            _session.move(details.offsetFromOrigin.dy);
          },
          onLongPressEnd: (_) => _session.release(),
          onLongPressCancel: _session.release,
          child: Container(
            width: widget.size,
            height: widget.size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(color: AppColors.lineSoft),
            ),
            child: busy
                ? const AppLoadingIndicator(size: 16)
                : Icon(
                    Icons.mic_none_rounded,
                    size: 20,
                    color: widget.enabled
                        ? AppColors.textSecondary
                        : AppColors.textTertiary,
                  ),
          ),
        ),
      ),
    );
  }
}
