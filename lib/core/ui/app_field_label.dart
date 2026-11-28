import 'package:flutter/widgets.dart';

import 'app_colors.dart';
import 'app_text.dart';

/// 表单字段的名称：和 `AppInputField` 自带的标题同样的字号、颜色和必填星号。
///
/// 用在不是输入框的字段上面（一组胶囊选项、下拉框），让整张表单的字段名对齐、一致。
class AppFieldLabel extends StatelessWidget {
  const AppFieldLabel(this.label, {this.required = false, super.key});

  final String label;
  final bool required;

  /// 名称和下面控件之间的距离，与 `AppInputField` 一致。
  static const double gap = 6;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: gap),
      child: Text.rich(
        TextSpan(
          children: [
            if (required)
              TextSpan(
                text: '* ',
                style: AppText.body14.copyWith(color: AppColors.danger),
              ),
            TextSpan(text: label, style: AppText.body14),
          ],
        ),
      ),
    );
  }
}
