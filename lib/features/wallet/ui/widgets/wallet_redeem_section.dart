import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/ui/ui.dart';
import '../../../../core/widgets/app_text_field.dart';

/// 头图白卡里的兑换码：输入框加这一屏唯一的主按钮，下面一行说明兑换码从哪来、
/// 哪里填错了，或者刚到账多少。
class WalletRedeemSection extends StatelessWidget {
  const WalletRedeemSection({
    required this.controller,
    required this.redeeming,
    required this.onSubmit,
    required this.onPaste,
    this.errorText,
    this.granted,
    super.key,
  });

  final TextEditingController controller;
  final bool redeeming;
  final VoidCallback onSubmit;
  final VoidCallback onPaste;

  /// 接口退回的原因，原样显示在输入框下面。
  final String? errorText;

  /// 上一次兑换到账的算力；开始填下一个兑换码后由外面清掉。
  final int? granted;

  @override
  Widget build(BuildContext context) {
    final error = errorText;
    final hasError = error != null && error.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const AppSectionTitle(title: '兑换算力'),
        const SizedBox(height: AppSpace.s12),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final canSubmit = value.text.trim().isNotEmpty && !redeeming;
            return Row(
              children: [
                Expanded(
                  child: WalletCodeField(
                    controller: controller,
                    hasError: hasError,
                    readOnly: redeeming,
                    onPaste: onPaste,
                    onSubmitted: canSubmit ? onSubmit : null,
                  ),
                ),
                const SizedBox(width: AppSpace.s12),
                AppButton(
                  label: '兑换',
                  loading: redeeming,
                  enabled: canSubmit,
                  onTap: canSubmit ? onSubmit : null,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: AppSpace.s8),
        if (hasError)
          Text(error, style: AppText.body13.copyWith(color: AppColors.danger))
        else if (granted case final points?)
          Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                size: 16,
                color: AppColors.success,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '兑换成功，到账 $points 算力',
                  style: AppText.body13.copyWith(color: AppColors.success),
                ),
              ),
            ],
          )
        else
          Text('兑换码由画室或美育集客服发放', style: AppText.body13),
      ],
    );
  }
}

/// 兑换码输入框：和主按钮一样高，字母自动转大写，空着时右边是「粘贴」，填了以后
/// 换成清空。
class WalletCodeField extends StatefulWidget {
  const WalletCodeField({
    required this.controller,
    required this.onPaste,
    this.onSubmitted,
    this.hasError = false,
    this.readOnly = false,
    super.key,
  });

  final TextEditingController controller;
  final VoidCallback onPaste;

  /// 键盘上按「完成」；为 null 时不提交。
  final VoidCallback? onSubmitted;
  final bool hasError;

  /// 兑换进行中：不能改，底色变浅灰。
  final bool readOnly;

  /// 兑换码最长位数，和原来的输入框一致。
  static const int maxLength = 32;

  @override
  State<WalletCodeField> createState() => _WalletCodeFieldState();
}

class _WalletCodeFieldState extends State<WalletCodeField> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_refresh);
    widget.controller.addListener(_refresh);
  }

  @override
  void didUpdateWidget(covariant WalletCodeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    _focusNode
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final empty = widget.controller.text.isEmpty;
    final focused = _focusNode.hasFocus && !widget.readOnly;
    final borderColor = widget.hasError
        ? AppColors.danger
        : (focused ? AppColors.brand : AppColors.line);
    final style = AppText.body16.copyWith(letterSpacing: 1);
    return Container(
      height: AppSize.buttonMd,
      padding: const EdgeInsets.only(left: AppSpace.s16),
      decoration: BoxDecoration(
        color: widget.readOnly ? AppColors.surfaceSubtle : AppColors.surface,
        borderRadius: AppRadius.br12,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Expanded(
            child: AppTextField(
              controller: widget.controller,
              focusNode: _focusNode,
              readOnly: widget.readOnly,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: <TextInputFormatter>[
                const _UpperCaseTextFormatter(),
                LengthLimitingTextInputFormatter(WalletCodeField.maxLength),
              ],
              onSubmitted: (_) => widget.onSubmitted?.call(),
              maxLines: 1,
              style: style,
              cursorColor: AppColors.brand,
              cursorWidth: 1.5,
              cursorHeight: 18,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration.collapsed(
                hintText: '输入兑换码',
                hintStyle: style.copyWith(
                  color: AppColors.textPlaceholder,
                  letterSpacing: 0,
                ),
                hintFadeDuration: Duration.zero,
              ),
            ),
          ),
          if (empty)
            AppPlainButton(
              label: '粘贴',
              semanticLabel: '粘贴兑换码',
              enabled: !widget.readOnly,
              onTap: widget.onPaste,
            )
          else
            AppIconAction(
              icon: Icons.close_rounded,
              size: 18,
              semanticLabel: '清空兑换码',
              onTap: widget.readOnly ? null : widget.controller.clear,
            ),
        ],
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  const _UpperCaseTextFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final upper = newValue.text.toUpperCase();
    if (upper == newValue.text) {
      return newValue;
    }
    return newValue.copyWith(text: upper);
  }
}
