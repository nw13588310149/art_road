import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../admissions/state/admissions_controller.dart';
import '../../learning_issues/state/learning_issue_controller.dart';
import '../../smart_campus/state/smart_campus_controller.dart';
import '../../today/ui/today_page.dart' show todayDateLabel;
import '../../today/ui/today_style.dart';
import '../data/teaching_overview_repository.dart';
import '../state/teaching_overview_controller.dart';
import 'artwork_sync_note.dart';
import 'principal_overview_hero.dart';
import 'principal_overview_parts.dart';
import 'principal_trend_section.dart';
import 'teaching_overview_page.dart';

/// 校长的「全校学情」，和「今日工作」同一套版式：渐变头图（校区、今日到校、先处理的事）、
/// 四张数字卡，左栏教学趋势与近期作品，右栏教学报表和常用管理。
///
/// 这里只放数据与报表。校长当天要处理的事（超时督办、校长信箱、审批、教学跟进）
/// 在「今日工作」里。
class PrincipalOverview extends ConsumerStatefulWidget {
  const PrincipalOverview({required this.name, super.key});
  final String name;

  @override
  ConsumerState<PrincipalOverview> createState() => _PrincipalOverviewState();
}

class _PrincipalOverviewState extends ConsumerState<PrincipalOverview> {
  static const double _gap = AppSpace.s16;

  String _campus = '';
  String _metric = 'submissions';
  List<TeachingRow> _campuses = const [];

  TeachingRequest _request(TeachingReport report, [String parameter = '']) =>
      (report: report, campus: _campus, parameter: parameter);

  Future<void> _refresh() => Future.wait([
    ref
        .read(
          teachingOverviewProvider(_request(TeachingReport.overview)).notifier,
        )
        .refresh(),
    ref
        .read(
          teachingOverviewProvider(
            _request(TeachingReport.trend, _metric),
          ).notifier,
        )
        .refresh(),
  ]);

  Future<void> _open(TeachingReport report, [String parameter = '']) async {
    await openTeachingReport(
      context,
      report,
      campus: _campus,
      parameter: parameter,
    );
    if (mounted) await _refresh();
  }

  Future<void> _artwork(String id) async {
    await Navigator.of(
      context,
    ).pushNamed(RoutePaths.artworks, arguments: {'artworkId': id});
    if (mounted) await _refresh();
  }

  void _campusView(void Function(SmartCampusController) open) {
    open(ref.read(smartCampusControllerProvider.notifier));
    Navigator.of(context).pushNamed(RoutePaths.smartCampus);
  }

  PrincipalFocus _focus(TeachingRow data) {
    final overdue = data['overdueReviews'];
    final attention = data['attentionCount'];
    if (overdue is num && overdue > 0) {
      return PrincipalFocus(
        tag: '先处理',
        title: '作品点评超时',
        reason: '超时 ${principalNumber(overdue)} 份，督促对应老师点评',
        actionLabel: '去督办',
        icon: Icons.notification_important_outlined,
        tint: TodayTint.pink,
        urgent: true,
        onAct: () => _open(TeachingReport.reviewChain),
      );
    }
    if (attention is num && attention > 0) {
      return PrincipalFocus(
        tag: '值得关注',
        title: '关注学生 ${principalNumber(attention)} 人',
        reason: '成绩下滑、缺勤或长时间未交作品',
        actionLabel: '去查看',
        icon: Icons.person_search_outlined,
        tint: TodayTint.teal,
        onAct: () => _open(TeachingReport.attention),
      );
    }
    return PrincipalFocus(
      tag: '一切正常',
      title: '没有超时的点评',
      reason: '可以看看近期作品和教学趋势',
      actionLabel: '看作品',
      icon: Icons.check_rounded,
      tint: TodayTint.teal,
      onAct: () => _open(TeachingReport.reviewChain),
    );
  }

  List<PrincipalTile> _tiles(TeachingRow data, List<TeachingRow> trend) {
    final timely = data['timelyReviewRate'];
    final leadOverdue = data['overdueLeadReviews'];
    return [
      PrincipalTile(
        label: '今日新交作品',
        value: principalNumber(data['todaySubmissions']),
        unit: '份',
        caption: '昨日 ${principalNumber(data['yesterdaySubmissions'])} 份',
        icon: Icons.brush_outlined,
        tint: TodayTint.pink,
        trend: _metric == 'submissions'
            ? [
                for (final row in trend)
                  if (row['value'] is num) (row['value'] as num).toDouble(),
              ]
            : const [],
        onTap: () => _open(TeachingReport.reviewChain, 'date=${data['date']}'),
      ),
      PrincipalTile(
        label: '点评及时率',
        value: principalNumber(timely),
        unit: timely is num ? '%' : '',
        caption: '近 7 天',
        icon: Icons.speed_rounded,
        tint: TodayTint.teal,
        ratio: timely is num ? (timely / 100).clamp(0.0, 1.0).toDouble() : null,
        onTap: () => _open(TeachingReport.teachers),
      ),
      PrincipalTile(
        label: '模考均分',
        value: principalNumber(data['examMean']),
        caption: data['examChange'] == null
            ? '暂无对比数据'
            : '较上次 ${principalChange(data['examChange'])}',
        icon: Icons.flag_outlined,
        tint: TodayTint.purple,
        onTap: () => _open(TeachingReport.classes),
      ),
      PrincipalTile(
        label: '点评超时',
        value: principalNumber(data['overdueReviews']),
        unit: '份',
        caption: leadOverdue is num
            ? '组长复核超时 ${principalNumber(leadOverdue)} 份'
            : '超过期限还没有点评',
        icon: Icons.notification_important_outlined,
        tint: TodayTint.amber,
        onTap: () => _open(TeachingReport.reviewChain),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final overview = ref.watch(
      teachingOverviewProvider(_request(TeachingReport.overview)),
    );
    final data = teachingRow(overview.asData?.value);
    if (data.isNotEmpty) _campuses = teachingRows(data['campuses']);
    final trend = ref.watch(
      teachingOverviewProvider(_request(TeachingReport.trend, _metric)),
    );
    final admissions = ref.watch(admissionsControllerProvider).valueOrNull;
    final learningIssues = ref.watch(learningIssueSummaryProvider).valueOrNull;

    final Widget content;
    if (overview.hasError && data.isEmpty) {
      content = AppCard(
        child: SizedBox(
          height: 320,
          child: AppErrorState(
            title: '教学数据加载失败',
            description: '${overview.error}',
            onRetry: _refresh,
          ),
        ),
      );
    } else if (data.isEmpty) {
      content = const _Skeleton();
    } else {
      final attendance = teachingRow(data['attendance']);
      final submissions = principalNumber(data['todaySubmissions']);
      final timely = principalNumber(data['timelyReviewRate'], suffix: '%');
      content = Opacity(
        opacity: overview.isLoading ? AppOpacity.disabled : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PrincipalOverviewHero(
              dateLabel: todayDateLabel(
                DateTime.tryParse(teachingText(data['date'])) ?? DateTime.now(),
              ),
              line: '今日新交 $submissions 份作品，近 7 天点评及时率 $timely。',
              note: principalOverviewSyncNote(
                ArtworkSyncStatus.tryParse(data['artworkSync']),
              ),
              campuses: principalCampusOptions(_campuses),
              campus: _campus,
              onCampus: (value) => setState(() => _campus = value),
              present: attendance['studentPresent'] as num?,
              expected: attendance['studentExpected'] as num?,
              focus: _focus(data),
              refreshing: overview.isLoading,
              onRefresh: _refresh,
              secondaryLabel: '查看作品',
              onSecondary: () => _open(TeachingReport.reviewChain),
            ),
            const SizedBox(height: _gap),
            PrincipalTiles(
              items: _tiles(data, teachingRows(trend.asData?.value)),
            ),
            const SizedBox(height: _gap),
            LayoutBuilder(
              builder: (context, box) {
                final sideWidth = box.maxWidth >= 900 ? 340.0 : 300.0;
                final main = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppCard(
                      child: PrincipalTrendSection(
                        metric: _metric,
                        onMetricChanged: (value) =>
                            setState(() => _metric = value),
                        trend: trend,
                        onRetry: _refresh,
                      ),
                    ),
                    const SizedBox(height: _gap),
                    AppCard(
                      child: PrincipalRecentWorks(
                        works: teachingRows(
                          data['recentArtworks'],
                        ).take(3).toList(),
                        wide: box.maxWidth >= 900,
                        onOpen: _artwork,
                      ),
                    ),
                  ],
                );
                final side = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppCard(
                      child: PrincipalReportList(
                        data: data,
                        admissions: admissions,
                        learningIssues: learningIssues,
                        onOpen: _open,
                        onAdmissions: () => Navigator.of(
                          context,
                        ).pushNamed(RoutePaths.admissions),
                        onLearningIssues: () => Navigator.of(
                          context,
                        ).pushNamed(RoutePaths.learningIssues),
                      ),
                    ),
                    const SizedBox(height: _gap),
                    PrincipalShortcuts(
                      entries: [
                        (
                          '优秀作品墙',
                          Icons.workspace_premium_outlined,
                          () => Navigator.of(context).pushNamed(
                            RoutePaths.excellentArtworks,
                            arguments: {'campusId': _campus},
                          ),
                        ),
                        (
                          '通知管理',
                          Icons.campaign_outlined,
                          () => _campusView(
                            (c) => c.openNotificationManagement(),
                          ),
                        ),
                        (
                          '学生管理',
                          Icons.groups_outlined,
                          () => _campusView((c) => c.openStudentManagement()),
                        ),
                        (
                          '教师管理',
                          Icons.badge_outlined,
                          () => _campusView((c) => c.openTeacherManagement()),
                        ),
                      ],
                    ),
                  ],
                );
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: main),
                    const SizedBox(width: _gap),
                    SizedBox(width: sideWidth, child: side),
                  ],
                );
              },
            ),
            const SizedBox(height: _gap),
          ],
        ),
      );
    }

    // 和「今日工作」一样直接铺在外壳的底色上，不再套白色面板。
    return ColoredBox(
      color: AppColors.page,
      child: AppRefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: ClampingScrollPhysics(),
          ),
          child: content,
        ),
      ),
    );
  }
}

/// 首次加载的占位：和正式版式同样的结构。
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSkeleton(height: 168, radius: AppRadius.card),
        const SizedBox(height: AppSpace.s16),
        const Row(
          children: [
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
            SizedBox(width: AppSpace.s12),
            Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(child: AppCard(child: AppSkeleton(height: 260))),
            const SizedBox(width: AppSpace.s16),
            SizedBox(
              width: 300,
              child: AppCard(
                child: const AppSkeletonText(lines: 8, lineHeight: 20),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
