/// 学生实名的本地校验，规则与后端 `app/user/realName` 一致：
/// 姓名 2 到 20 个字（去首尾空格）且不含数字；身份证 18 位，出生日期真实，校验位正确。
library;

const realNameNameMessage = '请输入 2 到 20 个字的姓名';
const realNameIdCardMessage = '请输入有效的 18 位身份证号';

String normalizeRealName(String raw) => raw.trim();

/// 去掉空格，末位 x 统一成大写。
String normalizeIdCard(String raw) =>
    raw.replaceAll(RegExp(r'\s'), '').toUpperCase();

String? realNameNameError(String raw) {
  final name = normalizeRealName(raw);
  final length = name.runes.length;
  if (length < 2 || length > 20 || RegExp(r'\d').hasMatch(name)) {
    return realNameNameMessage;
  }
  return null;
}

String? realNameIdCardError(String raw, {DateTime? today}) {
  final id = normalizeIdCard(raw);
  if (!RegExp(r'^\d{17}[\dX]$').hasMatch(id)) return realNameIdCardMessage;
  final year = int.parse(id.substring(6, 10));
  final month = int.parse(id.substring(10, 12));
  final day = int.parse(id.substring(12, 14));
  final birth = DateTime(year, month, day);
  final now = today ?? DateTime.now();
  if (year < 1900 ||
      birth.month != month ||
      birth.day != day ||
      birth.isAfter(now)) {
    return realNameIdCardMessage;
  }
  const weights = [7, 9, 10, 5, 8, 4, 2, 1, 6, 3, 7, 9, 10, 5, 8, 4, 2];
  const codes = '10X98765432';
  var sum = 0;
  for (var i = 0; i < 17; i++) {
    sum += int.parse(id[i]) * weights[i];
  }
  return codes[sum % 11] == id[17] ? null : realNameIdCardMessage;
}
