import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:the_road_of_art_flutter/core/ui/ui.dart';

import '../../../core/validation/real_name_rules.dart';

/// 提交实名：成功返回提示文案，失败返回接口原话。
typedef RealNameSubmit =
    Future<({bool ok, String message})> Function(String name, String idCard);

/// 学生实名表单：姓名、身份证号，本地先校验格式。
///
/// 身份证号只留在输入框里，提交后（不论成败）立即清空，不进状态、日志或本地存储。
/// 成功时关闭并返回接口给的提示。
Future<String?> showRealNameDialog(
  BuildContext context, {
  required RealNameSubmit onSubmit,
}) {
  return showAppDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => RealNameDialog(onSubmit: onSubmit),
  );
}

class RealNameDialog extends StatefulWidget {
  const RealNameDialog({super.key, required this.onSubmit});

  final RealNameSubmit onSubmit;

  @override
  State<RealNameDialog> createState() => _RealNameDialogState();
}

class _RealNameDialogState extends State<RealNameDialog> {
  final _name = TextEditingController();
  final _idCard = TextEditingController();
  String? _nameError;
  String? _idCardError;
  bool _submitting = false;

  @override
  void dispose() {
    _idCard.clear();
    _name.dispose();
    _idCard.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final nameError = realNameNameError(_name.text);
    final idCardError = realNameIdCardError(_idCard.text);
    setState(() {
      _nameError = nameError;
      _idCardError = idCardError;
    });
    if (nameError != null || idCardError != null) return;

    setState(() => _submitting = true);
    final idCard = _idCard.text;
    _idCard.clear();
    final result = await widget.onSubmit(_name.text, idCard);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (result.ok) {
      Navigator.of(context).pop(result.message);
      return;
    }
    AppToast.showError(context, result.message);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: '实名认证',
      message: '填写与学籍档案一致的姓名和身份证号，核对通过后会按档案自动加入画室。',
      actions: [
        AppButton(
          label: '取消',
          variant: AppButtonVariant.secondary,
          onTap: _submitting ? null : () => Navigator.of(context).pop(),
        ),
        AppButton(label: '提交认证', loading: _submitting, onTap: _submit),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppInputField(
            controller: _name,
            label: '真实姓名',
            hint: '请输入姓名',
            required: true,
            errorText: _nameError,
            enabled: !_submitting,
            textInputAction: TextInputAction.next,
            inputFormatters: [LengthLimitingTextInputFormatter(20)],
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
          ),
          const SizedBox(height: AppSpace.s16),
          AppInputField(
            controller: _idCard,
            label: '身份证号',
            hint: '请输入 18 位身份证号',
            required: true,
            errorText: _idCardError,
            enabled: !_submitting,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9xX]')),
              LengthLimitingTextInputFormatter(18),
            ],
            onSubmitted: (_) => _submit(),
            onChanged: (_) {
              if (_idCardError != null) setState(() => _idCardError = null);
            },
          ),
          const SizedBox(height: AppSpace.s8),
          Text('身份证号只用于核对学籍档案。', style: AppText.caption12),
        ],
      ),
    );
  }
}
