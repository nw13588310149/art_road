import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../admissions/state/admissions_controller.dart';
import '../../learning_issues/state/learning_issue_controller.dart';
import '../../smart_campus/state/smart_campus_controller.dart';
import '../data/teaching_overview_repository.dart';
import '../state/teaching_overview_controller.dart';
import 'artwork_sync_note.dart';
import 'principal_overview_parts.dart';
import 'principal_trend_section.dart';
import 'teaching_overview_page.dart';

/// 校长的「全校学情」：教学指标与近七天趋势、近期作品，侧栏是教学报表和常用管理。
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

    return AppRefreshIndicator(
      onRefresh: _refresh,
      child: AppPageBody.slivers(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: (context, wide) {
          final Widget body;
          if (overview.hasError && data.isEmpty) {
            body = SizedBox(
              height: 360,
              child: AppErrorState(
                title: '教学数据加载失败',
                description: '${overview.error}',
                onRetry: _refresh,
              ),
            );
          } else if (data.isEmpty) {
            body = _Columns(
              wide: wide,
              main: const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppSkeleton(height: 72),
                  PrincipalSectionGap(),
                  AppSkeleton(height: 220),
                ],
              ),
              side: const AppSkeletonText(lines: 8, lineHeight: 20),
            );
          } else {
            body = _Columns(
              wide: wide,
              main: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PrincipalMetrics(
                    items: [
                      PrincipalMetric(
                        label: '今日新交作品',
                        value: principalNumber(data['todaySubmissions']),
                        caption:
                            '昨日 ${principalNumber(data['yesterdaySubmissions'])}',
                        onTap: () => _open(
                          TeachingReport.reviewChain,
                          'date=${data['date']}',
                        ),
                      ),
                      PrincipalMetric(
                        label: '点评及时率',
                        value: principalNumber(
                          data['timelyReviewRate'],
                          suffix: '%',
                        ),
                        caption: '近 7 天',
                        onTap: () => _open(TeachingReport.teachers),
                      ),
                      PrincipalMetric(
                        label: '模考均分',
                        value: principalNumber(data['examMean']),
                        caption: data['examChange'] == null
                            ? '暂无对比数据'
                            : '较上次 ${principalChange(data['examChange'])}',
                        onTap: () => _open(TeachingReport.classes),
                      ),
                    ],
                  ),
                  const PrincipalSectionGap(),
                  PrincipalTrendSection(
                    metric: _metric,
                    onMetricChanged: (value) => setState(() => _metric = value),
                    trend: trend,
                    onRetry: _refresh,
                  ),
                  const PrincipalSectionGap(),
                  PrincipalRecentWorks(
                    works: teachingRows(
                      data['recentArtworks'],
                    ).take(3).toList(),
                    wide: wide,
                    onOpen: _artwork,
                  ),
                ],
              ),
              side: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PrincipalReportList(
                    data: data,
                    admissions: admissions,
                    learningIssues: learningIssues,
                    onOpen: _open,
                    onAdmissions: () =>
                        Navigator.of(context).pushNamed(RoutePaths.admissions),
                    onLearningIssues: () => Navigator.of(
                      context,
                    ).pushNamed(RoutePaths.learningIssues),
                  ),
                  const PrincipalSectionGap(),
                  PrincipalManagementList(
                    entries: [
                      (
                        '优秀作品墙',
                        () => Navigator.of(context).pushNamed(
                          RoutePaths.excellentArtworks,
                          arguments: {'campusId': _campus},
                        ),
                      ),
                      (
                        '通知管理',
                        () =>
                            _campusView((c) => c.openNotificationManagement()),
                      ),
                      (
                        '学生管理',
                        () => _campusView((c) => c.openStudentManagement()),
                      ),
                      (
                        '教师管理',
                        () => _campusView((c) => c.openTeacherManagement()),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }
          return [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTitleBar(
                    title: '全校学情',
                    caption: principalDate(data['date']),
                    actions: [
                      AppIconAction(
                        icon: Icons.refresh_rounded,
                        semanticLabel: '刷新教学数据',
                        onTap: _refresh,
                      ),
                      Transform.translate(
                        offset: const Offset(AppSpace.s12, 0),
                        child: AppPlainButton(
                          label: '查看作品',
                          semanticLabel: '查看作品点评链',
                          onTap: () => _open(TeachingReport.reviewChain),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s12),
                  AppFilterBar<String>(
                    items: [
                      const AppFilterItem(value: '', label: '全部校区'),
                      for (final campus in _campuses)
                        AppFilterItem(
                          value: teachingText(campus['id']),
                          label: teachingText(campus['name']),
                        ),
                    ],
                    value: _campus,
                    onChanged: (value) => setState(() => _campus = value),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    principalOverviewSyncNote(
                      ArtworkSyncStatus.tryParse(data['artworkSync']),
                    ),
                    style: AppText.caption12,
                  ),
                  const SizedBox(height: AppSpace.s24),
                  Opacity(
                    opacity: overview.isLoading && data.isNotEmpty
                        ? AppOpacity.disabled
                        : 1,
                    child: body,
                  ),
                ],
              ),
            ),
          ];
        },
      ),
    );
  }
}

/// 主栏加侧栏；主栏不足 480 时上下排。
class _Columns extends StatelessWidget {
  const _Columns({required this.wide, required this.main, required this.side});

  final bool wide;
  final Widget main;
  final Widget side;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final gap = AppPageBody.columnGap(wide);
        final sideWidth = AppPageBody.sideWidth(wide);
        if (box.maxWidth - gap - sideWidth < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [main, const PrincipalSectionGap(), side],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: main),
            SizedBox(width: gap),
            SizedBox(width: sideWidth, child: side),
          ],
        );
      },
    );
  }
}
