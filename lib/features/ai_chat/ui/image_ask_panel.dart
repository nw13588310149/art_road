import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/theme/app_font.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/image_ask_layer.dart';
import '../../../core/widgets/image_viewer_page.dart';
import '../../wallet/ui/wallet_drawer.dart';
import '../data/image_ask_models.dart';
import '../state/ai_voice_input_state.dart';
import '../state/image_ask_controller.dart';
import 'ai_chat_page.dart';
import 'widgets/ai_voice_input_button.dart';

Object? _imageAskPanelToken;
NavigatorState? _imageAskPanelNavigator;

Future<void> showImageAskPanel(
  BuildContext context,
  ImageAskRequest request,
) async {
  if (_imageAskPanelToken != null && _imageAskPanelNavigator?.mounted == true) {
    request.dispose();
    return;
  }
  final token = Object();
  _imageAskPanelToken = token;
  _imageAskPanelNavigator = Navigator.of(context, rootNavigator: true);
  try {
    await showAppDrawer<void>(
      context: context,
      barrierColor: Colors.transparent,
      builder: (_) => ImageAskPanel(request: request),
    );
  } finally {
    if (identical(_imageAskPanelToken, token)) {
      _imageAskPanelToken = null;
      _imageAskPanelNavigator = null;
    }
    request.dispose();
  }
}

class ImageAskPanel extends ConsumerStatefulWidget {
  const ImageAskPanel({required this.request, super.key});

  final ImageAskRequest request;

  @override
  ConsumerState<ImageAskPanel> createState() => _ImageAskPanelState();
}

class _ImageAskPanelState extends ConsumerState<ImageAskPanel> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  static const _prompts = <(String, String)>[
    ('技法解读', '请解读这张画使用的主要技法，并说明我练习时要注意什么。'),
    ('加强点', '这张画有哪些地方可以加强？请按优先顺序说，并给出具体的练习办法。'),
    ('构图与空间', '请分析这张画的构图和空间关系，并指出可以调整的地方。'),
    ('明暗或色彩', '请分析这张画的明暗或色彩关系，并给出具体的调整建议。'),
    ('怎么临摹', '如果我要临摹这张画，应该按什么步骤进行？请列出每一步的观察重点。'),
  ];

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send(String text) async {
    final value = text.trim();
    if (value.isEmpty) {
      return;
    }
    final state = ref.read(imageAskControllerProvider(widget.request));
    if (state.sending) {
      return;
    }
    _input.clear();
    setState(() {});
    _scrollToBottom();
    await ref
        .read(imageAskControllerProvider(widget.request).notifier)
        .ask(value);
    if (!mounted) {
      return;
    }
    final rejected =
        ref.read(imageAskControllerProvider(widget.request)).insufficientBalance !=
        null;
    if (rejected && _input.text.trim().isEmpty) {
      _input.text = value;
      _input.selection = TextSelection.collapsed(offset: value.length);
      setState(() {});
    }
    _scrollToBottom();
  }

  void _appendTranscription(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final current = _input.text;
    _input.text = current.trim().isEmpty ? trimmed : '$current$trimmed';
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
    setState(() {});
  }

  void _continueInAi(String sessionId) {
    final navigator = Navigator.of(context, rootNavigator: true);
    navigator.pop();
    scheduleMicrotask(() {
      navigator.pushNamed(
        RoutePaths.personalAi,
        arguments: <String, dynamic>{'sessionId': sessionId},
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ImageAskState>(imageAskControllerProvider(widget.request), (
      previous,
      next,
    ) {
      if (previous?.messages.length != next.messages.length ||
          (previous?.messages.lastOrNull?.text !=
              next.messages.lastOrNull?.text)) {
        _scrollToBottom();
      }
    });
    final state = ref.watch(imageAskControllerProvider(widget.request));
    final width = MediaQuery.sizeOf(context).width <= 1024 ? 380.0 : 440.0;
    return ImageAskOptOut(
      child: AppDrawer(
        title: '问小美',
        width: width,
        padding: EdgeInsets.zero,
        scrollable: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ImageSummary(request: widget.request),
            const AppRule(),
            Expanded(
              child: state.hasAsked
                  ? _Conversation(
                      state: state,
                      controller: ref.read(
                        imageAskControllerProvider(widget.request).notifier,
                      ),
                      scrollController: _scroll,
                    )
                  : _QuickPrompts(onSelected: _send, prompts: _prompts),
            ),
            if (state.insufficientBalance != null)
              _InsufficientNotice(
                message: state.insufficientBalance!,
                onWallet: () => showWalletDrawer(context),
              ),
            if (state.hasAsked && state.sessionId != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpace.s20,
                    AppSpace.s4,
                    AppSpace.s20,
                    AppSpace.s4,
                  ),
                  child: AppPressable(
                    onTap: () => _continueInAi(state.sessionId!),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.s4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '在小美同学中继续',
                            style: AppText.body13.copyWith(
                              color: AppColors.brand,
                              fontWeight: AppFont.w500,
                            ),
                          ),
                          const SizedBox(width: AppSpace.s4),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 12,
                            color: AppColors.brand,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            _Composer(
              controller: _input,
              sending: state.sending,
              onChanged: () => setState(() {}),
              onSend: () => _send(_input.text),
              onVoiceText: _appendTranscription,
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageSummary extends StatelessWidget {
  const _ImageSummary({required this.request});

  final ImageAskRequest request;

  @override
  Widget build(BuildContext context) {
    final snapshot = request.snapshot;
    final image = snapshot != null
        ? RawImage(image: snapshot, fit: BoxFit.contain)
        : request.src.trim().isEmpty
        ? const Icon(
            Icons.image_outlined,
            size: 28,
            color: AppColors.textTertiary,
          )
        : Image(
            image: imageViewerProvider(request.src, headers: request.headers),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Center(
              child: Icon(
                Icons.image_not_supported_outlined,
                color: AppColors.textTertiary,
              ),
            ),
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s20,
        AppSpace.s12,
        AppSpace.s20,
        AppSpace.s12,
      ),
      child: Row(
        children: [
          Container(
            width: 128,
            height: 104,
            constraints: const BoxConstraints(maxHeight: 160),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.canvas,
              borderRadius: AppRadius.br12,
            ),
            child: image,
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (request.title.trim().isNotEmpty) ...[
                  Text(
                    request.title.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body14Strong,
                  ),
                  const SizedBox(height: AppSpace.s4),
                ],
                Text('小美会针对这张图回答', style: AppText.body13),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickPrompts extends StatelessWidget {
  const _QuickPrompts({required this.onSelected, required this.prompts});

  final ValueChanged<String> onSelected;
  final List<(String, String)> prompts;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.s20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('可以这样问', style: AppText.body14Strong),
          const SizedBox(height: AppSpace.s12),
          for (var i = 0; i < prompts.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.s8),
            AppPressable(
              onTap: () => onSelected(prompts[i].$2),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: AppSpace.s12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: AppRadius.br12,
                  border: Border.all(color: AppColors.lineSoft),
                ),
                child: Row(
                  children: [
                    Expanded(child: Text(prompts[i].$1, style: AppText.body14)),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: AppColors.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Conversation extends StatelessWidget {
  const _Conversation({
    required this.state,
    required this.controller,
    required this.scrollController,
  });

  final ImageAskState state;
  final ImageAskController controller;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s20,
        AppSpace.s16,
        AppSpace.s20,
        AppSpace.s12,
      ),
      itemCount: state.messages.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpace.s12),
      itemBuilder: (context, index) {
        final message = state.messages[index];
        if (message.role == ImageAskMessageRole.user) {
          return Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 320),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.brandWash,
                borderRadius: AppRadius.br12,
                border: Border.all(color: AppColors.brandTint),
              ),
              child: Text(message.text, style: AppText.body14),
            ),
          );
        }
        return Container(
          padding: const EdgeInsets.all(AppSpace.s12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.br12,
            border: Border.all(color: AppColors.lineSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AiChatAnswerText(
                message.text,
                streaming: message.streaming,
                placeholder: '正在回复',
              ),
              if (!message.streaming && !message.failed) ...[
                const SizedBox(height: AppSpace.s8),
                Text(aiGeneratedNotice, style: AppText.caption12),
                if (message.cost != null || message.balance != null) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    '本次消耗 ${message.cost ?? 0} 算力 · 剩余 ${message.balance ?? 0}',
                    style: AppText.caption12,
                  ),
                ],
              ],
              if (message.refunded) ...[
                const SizedBox(height: AppSpace.s8),
                Text('没有生成成功，算力已退回', style: AppText.caption12),
              ],
              if (message.failed) ...[
                const SizedBox(height: AppSpace.s12),
                AppButton(
                  label: '重试',
                  size: AppButtonSize.sm,
                  variant: AppButtonVariant.secondary,
                  onTap: () => controller.retry(message.retryText ?? ''),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// 算力不足时压在输入框上方的一行提示，问题已经退回输入框。
class _InsufficientNotice extends StatelessWidget {
  const _InsufficientNotice({required this.message, required this.onWallet});

  final String message;
  final VoidCallback onWallet;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s4,
        AppSpace.s16,
        AppSpace.s8,
      ),
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s12,
        AppSpace.s8,
        AppSpace.s8,
        AppSpace.s8,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: AppRadius.br12,
        border: Border.all(color: AppColors.lineSoft),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$message，问题已留在输入框',
              style: AppText.body13,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          AppButton(
            label: '去钱包',
            size: AppButtonSize.sm,
            onTap: onWallet,
          ),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.onChanged,
    required this.onSend,
    required this.onVoiceText,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onChanged;
  final VoidCallback onSend;
  final ValueChanged<String> onVoiceText;

  @override
  Widget build(BuildContext context) {
    final canSend = !sending && controller.text.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s16,
        AppSpace.s12,
        AppSpace.s16,
        AppSpace.s12,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.lineSoft)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) {
                if (canSend) {
                  onSend();
                }
              },
              style: AppText.body14,
              decoration: InputDecoration(
                hintText: '问问这张画…',
                hintStyle: AppText.body14.copyWith(
                  color: AppColors.textPlaceholder,
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s12,
                  vertical: 9,
                ),
                border: const OutlineInputBorder(
                  borderRadius: AppRadius.br12,
                  borderSide: BorderSide(color: AppColors.line),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: AppRadius.br12,
                  borderSide: BorderSide(color: AppColors.line),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: AppRadius.br12,
                  borderSide: BorderSide(color: AppColors.brand),
                ),
              ),
              onChanged: (_) => onChanged(),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Consumer(
            builder: (context, ref, _) {
              if (ref.watch(aiVoiceInputClosedProvider)) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(right: AppSpace.s8),
                child: AiVoiceInputButton(
                  enabled: !sending,
                  size: AppSize.iconButton,
                  borderRadius: 12,
                  onText: onVoiceText,
                ),
              );
            },
          ),
          AppIconButton(
            icon: Icons.arrow_upward_rounded,
            semanticLabel: '发送',
            color: canSend ? AppColors.onBrand : AppColors.textTertiary,
            background: canSend ? AppColors.brand : AppColors.surfaceSubtle,
            enabled: canSend,
            onTap: canSend ? onSend : null,
          ),
        ],
      ),
    );
  }
}
