// 流水时间在界面上的写法：`今天 17:58`、`昨天 09:12`、`11 月 24 日 18:00`，往年的带年份。
// 这里只管显示，不改数据。

/// 接口给的时间是 `yyyy-MM-dd HH:mm:ss`；读不出来时返回 null。
DateTime? parseWalletTime(String raw) {
  final text = raw.trim();
  if (text.isEmpty) {
    return null;
  }
  return DateTime.tryParse(text.replaceFirst(' ', 'T'));
}

/// 哪一天：今天、昨天、同一年的「12 月 1 日」、往年的「2025 年 12 月 1 日」。
String walletDayLabel(DateTime time, DateTime now) {
  bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  if (sameDay(time, now)) {
    return '今天';
  }
  if (sameDay(time, DateTime(now.year, now.month, now.day - 1))) {
    return '昨天';
  }
  final date = '${time.month} 月 ${time.day} 日';
  return time.year == now.year ? date : '${time.year} 年 $date';
}

/// 钟点：`17:58`。
String walletClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

/// 一笔流水的时间。读不出来的照接口给的原样显示。
String walletTimeText(String raw, DateTime now) {
  final time = parseWalletTime(raw);
  if (time == null) {
    return raw.trim();
  }
  return '${walletDayLabel(time, now)} ${walletClock(time)}';
}
