import '../data/teaching_overview_repository.dart';

/// 教学报表上方的统计口径说明。
String teachingReportSyncNote(ArtworkSyncStatus? sync) {
  if (sync == null || !sync.complete) {
    return '作品数量、点评超时、点评及时率及批改率仅统计已同步作品；复核超时按复核池记录统计，签到按课堂记录统计。';
  }
  return '${_syncedLead(sync, withTime: false)}；复核超时按复核池记录统计，签到按课堂记录统计。';
}

/// 全校学情首屏的统计口径说明。
String principalOverviewSyncNote(ArtworkSyncStatus? sync) {
  if (sync == null || !sync.complete) {
    return '作品提交、点评超时、点评及时率及批改率仅统计已同步作品；复核池按实际复核记录统计。';
  }
  return '${_syncedLead(sync, withTime: true)}；复核池按实际复核记录统计。';
}

String _syncedLead(ArtworkSyncStatus sync, {required bool withTime}) {
  final parts = [
    if (sync.windowDays > 0) '最近 ${sync.windowDays} 天',
    if (withTime && sync.syncedAt != null) '${_minute(sync.syncedAt!)} 更新',
  ];
  return parts.isEmpty
      ? '作品数据已与机构端同步'
      : '作品数据已与机构端同步（${parts.join('，')}）';
}

/// `2026-11-19 09:30:00` 显示到分钟。
String _minute(String time) {
  final match = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}').firstMatch(time);
  return match?.group(0) ?? time;
}
