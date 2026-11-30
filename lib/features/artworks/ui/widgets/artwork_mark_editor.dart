import 'package:flutter/material.dart';

import '../../../../core/ui/ui.dart';
import '../../data/artwork_models.dart';
import '../../data/artwork_rules.dart';
import 'artwork_mark_layer.dart';
import 'artwork_mark_list.dart';
import 'artwork_mark_response.dart';
import 'artwork_voice_comment_field.dart';
import 'voice_record_session.dart';

/// 一处定点点评在页面共用录音里的归属：长按画面直接说和右栏的话筒给同一处
/// 录音时用同一个值。
String artworkMarkVoiceOwner(String markId) => 'mark-voice:$markId';

/// 点评工作台「定点点评」模式下的右栏：选中一处时编辑它的文字和语音，没选中时
/// 说明两种加法（点一下写字、长按直接说），下面列出我在这份作品上的全部定点
/// 点评。改动随点评一起保存。
class ArtworkMarkEditorPanel extends StatelessWidget {
  const ArtworkMarkEditorPanel({
    required this.marks,
    required this.selected,
    required this.textController,
    required this.textFocus,
    required this.onTextChanged,
    required this.onVoiceChanged,
    required this.onUpload,
    required this.onDelete,
    required this.onSelect,
    this.voiceSession,
    this.voiceSpot,
    super.key,
  });

  final List<NumberedArtworkMark> marks;
  final NumberedArtworkMark? selected;
  final TextEditingController textController;
  final FocusNode textFocus;
  final ValueChanged<String> onTextChanged;
  final void Function(String path, int seconds) onVoiceChanged;
  final ArtworkVoiceUpload onUpload;
  final VoidCallback onDelete;
  final ValueChanged<NumberedArtworkMark> onSelect;

  /// 页面共用的录音：长按画面直接说的那一段在这里显示「上传中」。
  final VoiceRecordSession? voiceSession;

  /// 选中的那一处在屏幕上的位置；按住话筒说话时录音画面在那里留一圈亮的。
  final Offset? Function()? voiceSpot;

  @override
  Widget build(BuildContext context) {
    final current = selected;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSectionHeader(
            title: '定点点评',
            titleStyle: AppText.title16,
            subtitle: marks.isEmpty
                ? null
                : ArtworkRules.markCount(marks.map((m) => m.mark)),
          ),
          if (current == null) ...[
            const SizedBox(height: AppSpace.s8),
            const _GestureGuide(
              icon: Icons.mic_none_rounded,
              gesture: '长按画面',
              result: '在那里加一处，直接说话，松开结束',
            ),
            const _GestureGuide(
              icon: Icons.touch_app_outlined,
              gesture: '点一下画面',
              result: '在那里加一处，写一句话',
            ),
            const SizedBox(height: AppSpace.s8),
            Text(
              marks.isEmpty
                  ? '每张图最多 ${ArtworkRules.marksPerImage} 处，随点评一起保存。'
                  : '按住编号可以拖动，点下面的一处可以修改或删除。'
                        '每张图最多 ${ArtworkRules.marksPerImage} 处，随点评一起保存。',
              style: AppText.caption12,
            ),
          ],
          const SizedBox(height: AppSpace.s16),
          if (current != null) ...[
            Row(
              children: [
                ArtworkMarkDot(number: current.number, size: 24),
                const SizedBox(width: AppSpace.s8),
                Text('第 ${current.number} 处', style: AppText.title16),
                const SizedBox(width: AppSpace.s12),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: switch (current.mark.response?.status) {
                      final status? => ArtworkMarkResponseLabel(status: status),
                      null => const SizedBox.shrink(),
                    },
                  ),
                ),
                AppIconAction(
                  icon: Icons.delete_outline_rounded,
                  semanticLabel: '删除第 ${current.number} 处点评',
                  onTap: onDelete,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            AppInputField(
              controller: textController,
              focusNode: textFocus,
              hint: '这一处的问题，例如：三大面区分不够，亮面和灰面要拉开',
              multiline: true,
              minLines: 3,
              maxLines: 5,
              maxLength: ArtworkRules.markTextLimit,
              onChanged: onTextChanged,
            ),
            const SizedBox(height: AppSpace.s12),
            Text('语音（可选）', style: AppText.caption12Strong),
            const SizedBox(height: AppSpace.s8),
            ArtworkVoiceCommentField(
              key: ValueKey<String>('mark-voice-${current.mark.id}'),
              path: current.mark.voiceUrl,
              seconds: current.mark.voiceSeconds,
              onUpload: onUpload,
              onChanged: onVoiceChanged,
              session: voiceSession,
              owner: artworkMarkVoiceOwner(current.mark.id),
              playKey: artworkMarkPlayKey(current),
              title: '第 ${current.number} 处',
              spot: voiceSpot,
            ),
            const SizedBox(height: AppSpace.s16),
            const AppRule(),
          ] else if (marks.isNotEmpty)
            const AppRule(),
          if (marks.isNotEmpty)
            ArtworkMarkList(
              marks: marks,
              selectedKey: current?.key,
              maxLines: 2,
              showResponse: true,
              onSelect: onSelect,
            ),
        ],
      ),
    );
  }
}

/// 一种加法：图标、手势、结果。
class _GestureGuide extends StatelessWidget {
  const _GestureGuide({
    required this.icon,
    required this.gesture,
    required this.result,
  });

  final IconData icon;
  final String gesture;
  final String result;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.surfaceSubtle,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: AppColors.ink),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(gesture, style: AppText.body14Strong),
                Text(result, style: AppText.body13),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
