import 'package:flutter/material.dart';

import '../../../core/ui/ui.dart';

/// 今日页图表与状态的用色。
///
/// 一个系列一种颜色：非重点用中性灰，重点（今天、最新）才用品牌紫。好 / 需注意 /
/// 有问题三种状态用绿、琥珀、红，只在旁边写着文字时用（琥珀色与白底对比度不足
/// 3:1，所以每处都带文字和数字）。三科的科目色不用来区分系列，靠文字标注。
abstract final class TodayPalette {
  static const brand = AppColors.brand;

  /// 非重点的柱子、折线。
  static const muted = Color(0xFFC7CAD3);
  static const good = AppColors.success;
  static const caution = Color(0xFFE8A317);
  static const bad = AppColors.danger;
  static const neutral = Color(0xFFC7CAD3);

  /// 进度条里的「量」：墨色，不带好坏。
  static const ink = AppColors.textSecondary;

  /// 没有填充的底：进度条、计划量。
  static const track = Color(0xFFEEF0F6);

  /// 状态色；`brand` 和不认识的按中性的「量」处理。
  static Color tone(String name) => switch (name) {
    'good' => good,
    'caution' => caution,
    'bad' => bad,
    'neutral' => neutral,
    _ => ink,
  };

  /// 是不是表示好坏的状态色（要带文字）。
  static bool isStatus(String name) =>
      name == 'good' || name == 'caution' || name == 'bad';

  /// 色块上的文字：深色块用白字，浅色块用墨色。
  static Color onTone(String name) => switch (name) {
    'caution' || 'neutral' => AppColors.ink,
    _ => AppColors.onBrand,
  };
}

/// 一件事的类型名，给不熟悉的人看的说法。
String todayStepKindLabel(String kind) => switch (kind) {
  'lesson' => '课程',
  'homework' => '交作品',
  'revise' => '改画',
  'practice' => '练习',
  'reading' => '阅读',
  'critique' => '讲评',
  'issue' => '老师的建议',
  'dorm' => '查寝',
  'review' => '点评',
  'lead' => '复核',
  'approval' => '审批',
  'supervise' => '督办',
  'follow' => '跟进',
  'message' => '回复',
  'patrol' => '巡查',
  'punch' => '打卡',
  'note' => '安排',
  _ => '自己的安排',
};

/// 常用入口的图标，按名字取。
IconData todayIcon(String name) => switch (name) {
  'lesson' => Icons.class_outlined,
  'homework' => Icons.brush_outlined,
  'practice' => Icons.timer_outlined,
  'exam' => Icons.flag_outlined,
  'review' => Icons.rate_review_outlined,
  'timely' => Icons.speed_rounded,
  'follow' => Icons.person_search_outlined,
  'approval' => Icons.task_alt_rounded,
  'supervise' => Icons.notification_important_outlined,
  'schedule' => Icons.calendar_month_outlined,
  'upload' => Icons.add_photo_alternate_outlined,
  'leave' => Icons.event_busy_outlined,
  'notes' => Icons.sticky_note_2_outlined,
  'favorite' => Icons.favorite_border_rounded,
  'students' => Icons.groups_outlined,
  'teachers' => Icons.badge_outlined,
  'classes' => Icons.meeting_room_outlined,
  'performance' => Icons.insights_outlined,
  'chart' => Icons.show_chart_rounded,
  'dashboard' => Icons.dashboard_outlined,
  'message' => Icons.forum_outlined,
  'dorm' => Icons.bedtime_outlined,
  'notice' => Icons.campaign_outlined,
  'face' => Icons.face_retouching_natural_outlined,
  'chain' => Icons.account_tree_outlined,
  'history' => Icons.history_rounded,
  'audit' => Icons.edit_calendar_outlined,
  'mail' => Icons.mail_outline_rounded,
  'leads' => Icons.person_add_alt_outlined,
  'issues' => Icons.track_changes_outlined,
  _ => Icons.arrow_outward_rounded,
};

/// 时间写法：08:30。
String todayClockLabel(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

/// 状态圆点：8 的实心圆点加文字，红绿琥珀只在这里出现。
class TodayStatusDot extends StatelessWidget {
  const TodayStatusDot({required this.color, required this.label, super.key});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}
