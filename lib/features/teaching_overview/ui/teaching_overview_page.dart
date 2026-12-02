import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import '../state/teaching_overview_controller.dart';
import '../state/teaching_report_stats.dart';
import '../state/teaching_student_query.dart';
import 'artwork_sync_note.dart';
import 'report_attendance.dart';
import 'report_classes.dart';
import 'report_headline.dart';
import 'report_parts.dart';
import 'report_review_chain.dart';
import 'report_teachers.dart';
import 'teaching_student_list.dart';

TeachingRequest _request(
  TeachingReport report,
  String campus, [
  String parameter = '',
]) => (report: report, campus: campus, parameter: parameter);

Future<void> openTeachingReport(
  BuildContext context,
  TeachingReport report, {
  String campus = '',
  String parameter = '',
}) async {
  await Navigator.of(context).pushNamed(
    RoutePaths.teachingOverview,
    arguments: _request(report, campus, parameter),
  );
}

/// 页头上的报表名称，和入口上的叫法一致（全校学情里的「班级学情」「学生到校」「老师在岗」）。
String teachingReportTitle(TeachingRequest request) => switch (request.report) {
  TeachingReport.classes => '班级学情',
  TeachingReport.attendance => switch (request.parameter) {
    'students' => '学生到校',
    'teachers' => '老师在岗',
    _ => request.report.title,
  },
  _ => request.report.title,
};

const _peopleReports = [
  TeachingReport.attention,
  TeachingReport.myAttention,
  TeachingReport.myStudents,
];

/// 教学报告：校长、组长和老师的各张报表共用的页面，铺在外壳底色上。
/// 页头是返回、报表名、学校 · 校区，右侧是名单的搜索框和刷新；页头下面一行口径说明。
/// 再下面是这张报表的关键数字卡（最多四张），白卡片按报表排：履职表、老师档案、
/// 各班成绩、学生名单、点评链、到校与在岗。长名单和点评链按需构建。
class TeachingReportPage extends ConsumerStatefulWidget {
  const TeachingReportPage({this.initial, super.key});

  final TeachingRequest? initial;

  @override
  ConsumerState<TeachingReportPage> createState() => _TeachingReportPageState();
}

class _TeachingReportPageState extends ConsumerState<TeachingReportPage> {
  TeachingRequest? _base;
  String? _date;
  int _page = 1;

  /// 换日期、翻页时新的一页还没到，先留着上一页并压暗。
  ReviewChainPage? _lastChain;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    _base ??=
        widget.initial ??
        (args is TeachingRequest ? args : _request(TeachingReport.classes, ''));
  }

  /// 点评链的超时筛选；改过之后取代入口带进来的筛选（连同指定的老师）。
  String? _filter;

  Map<String, String> get _chainFilter {
    final filter = _filter;
    if (filter != null) return {if (filter.isNotEmpty) 'filter': filter};
    final parameter = _base!.parameter;
    return parameter.isEmpty ? {} : Uri.splitQueryString(parameter);
  }

  TeachingRequest get _current {
    final base = _base!;
    if (base.report != TeachingReport.reviewChain) return base;
    final filter = _chainFilter;
    return _request(
      base.report,
      base.campus,
      Uri(
        queryParameters: {...filter, 'date': ?_date, 'current': '$_page'},
      ).query,
    );
  }

  Future<void> _openTeacher(String id) => openTeachingReport(
    context,
    TeachingReport.teacher,
    campus: _base!.campus,
    parameter: id,
  );

  Future<void> _openWork(String id) async {
    await Navigator.of(
      context,
    ).pushNamed(RoutePaths.artworks, arguments: {'artworkId': id});
    if (mounted) ref.invalidate(teachingOverviewProvider);
  }

  @override
  Widget build(BuildContext context) {
    final base = _base!;
    final request = _current;
    final provider = teachingOverviewProvider(request);
    final state = ref.watch(provider);
    final schoolName = ref.watch(
      shellControllerProvider.select((s) => s.schoolName),
    );
    final scope = (request: request, classId: '');
    final report = base.report;
    final people = _peopleReports.contains(report);
    final raw = state.valueOrNull;
    final hasData = state.hasValue && !state.hasError;
    final canPop = ModalRoute.of(context)?.canPop ?? false;

    final chain = report == TeachingReport.reviewChain
        ? ref.watch(reviewChainProvider(request))
        : null;
    if (chain != null) _lastChain = chain;
    final shownChain = chain ?? (state.isLoading ? _lastChain : null);

    final profile =
        report == TeachingReport.teacher ||
            report == TeachingReport.myPerformance
        ? ref.watch(teacherProfileProvider(request))
        : null;

    var title = teachingReportTitle(base);
    var caption = [
      if (schoolName.isNotEmpty) schoolName,
      base.campus.isEmpty ? '全部校区' : '当前校区',
    ].join(' · ');
    if (profile != null) {
      final who = [
        profile.subject,
        profile.campus,
      ].where((part) => part.isNotEmpty).join(' · ');
      if (report == TeachingReport.teacher) {
        title = profile.name.isEmpty ? title : profile.name;
        caption = who;
      } else {
        caption = [profile.name, who].where((p) => p.isNotEmpty).join(' · ');
      }
    }
    if (report == TeachingReport.reviewChain) {
      final only = switch (_chainFilter['filter']) {
        'overdue' => '只看点评超时',
        'leadOverdue' => '只看复核超时',
        _ => '',
      };
      if (only.isNotEmpty) caption = '$caption · $only';
    }

    final syncNote = hasData && report != TeachingReport.attendance
        ? teachingReportSyncNote(
            raw is Map && raw.containsKey('artworkSync')
                ? ArtworkSyncStatus.tryParse(raw['artworkSync'])
                : ref.watch(artworkSyncStatusProvider).valueOrNull,
          )
        : null;

    final tiles = state.hasError
        ? null
        : reportTiles(
            context,
            ref,
            request: request,
            scope: scope,
            chain: shownChain,
            profile: profile,
            chainFilter: _chainFilter['filter'] ?? '',
            actions: (
              openTeacher: _openTeacher,
              setChainFilter: _setChainFilter,
            ),
          );
    final loading = state.isLoading && !state.hasValue;
    final scopeLine = reportScopeLine(base, profile: profile);

    return ColoredBox(
      color: AppColors.page,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= AppPageBody.wideBreakpoint;
          final header = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppTitleBar(
                title: title,
                caption: caption,
                onBack: canPop ? () => Navigator.of(context).maybePop() : null,
                actions: [
                  if (people && hasData) ...[
                    TeachingStudentSearch(scope: scope, wide: wide),
                    const SizedBox(width: AppSpace.s8),
                  ],
                  // 图标的点击区域比图标宽，右移 12 让图标贴着内容右边线。
                  Transform.translate(
                    offset: const Offset(AppSpace.s12, 0),
                    child: AppIconAction(
                      icon: Icons.refresh_rounded,
                      semanticLabel: '刷新报表',
                      onTap: state.isLoading
                          ? null
                          : () => ref.read(provider.notifier).refresh(),
                    ),
                  ),
                ],
              ),
              if (scopeLine.isNotEmpty)
                Text(
                  scopeLine,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption12,
                ),
              if (syncNote != null) ...[
                const SizedBox(height: 2),
                Text(
                  syncNote,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.caption12,
                ),
              ],
            ],
          );
          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: ClampingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(child: header),
              reportGap,
              if (tiles != null && tiles.isNotEmpty) ...[
                SliverToBoxAdapter(child: AppDataTiles(items: tiles)),
                reportGap,
              ] else if (loading) ...[
                const SliverToBoxAdapter(child: _TilesSkeleton()),
                reportGap,
              ],
              ..._body(
                context,
                state: state,
                request: request,
                scope: scope,
                wide: wide,
                chain: shownChain,
                profile: profile,
                canPop: canPop,
                people: people && hasData,
              ),
              reportGap,
            ],
          );
        },
      ),
    );
  }

  void _setChainFilter(String filter) => setState(() {
    _filter = filter;
    _page = 1;
  });

  List<Widget> _body(
    BuildContext context, {
    required AsyncValue<Object?> state,
    required TeachingRequest request,
    required TeachingStudentScope scope,
    required bool wide,
    required ReviewChainPage? chain,
    required TeacherProfile? profile,
    required bool canPop,
    required bool people,
  }) {
    final report = request.report;
    final refresh = ref
        .read(teachingOverviewProvider(request).notifier)
        .refresh;
    if (state.hasError) {
      final error = state.error;
      return [
        SliverToBoxAdapter(
          child: AppCard(
            child: SizedBox(
              height: 320,
              child: isForbiddenError(error)
                  ? AppEmptyState(
                      icon: Icons.lock_outline_rounded,
                      title: '没有查看这份报表的权限',
                      description: '$error',
                      actionLabel: canPop ? '返回' : null,
                      onAction: canPop
                          ? () => Navigator.of(context).maybePop()
                          : null,
                    )
                  : AppErrorState(
                      title: '数据加载失败',
                      description: '$error',
                      onRetry: refresh,
                    ),
            ),
          ),
        ),
      ];
    }
    if (report == TeachingReport.reviewChain && chain != null) {
      return [
        SliverOpacity(
          opacity: state.isLoading ? AppOpacity.disabled : 1,
          sliver: ReportSliverCard(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s12),
                  child: ReviewChainDateFilter(
                    dates: chain.dates,
                    value: _date ?? '',
                    onChanged: (date) => setState(() {
                      _date = date;
                      _page = 1;
                    }),
                  ),
                ),
              ),
              ReviewChainListSliver(
                page: chain,
                onOpen: (work) => _openWork(work.id),
                onPage: (page) => setState(() => _page = page),
              ),
            ],
          ),
        ),
      ];
    }
    if (!state.hasValue || state.isLoading) {
      return const [
        SliverToBoxAdapter(
          child: AppCard(child: AppSkeletonText(lines: 8, lineHeight: 20)),
        ),
      ];
    }
    switch (report) {
      case TeachingReport.attendance:
        final attendance = ref.watch(teachingAttendanceProvider(request));
        if (attendance == null) return const [];
        final category = request.parameter;
        return [
          if (category != 'teachers')
            ReportSliverCard(
              slivers: [
                SliverToBoxAdapter(
                  child: TeachingStudentHeading(scope: scope, title: '未到校学生'),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: AppSpace.s4)),
                TeachingStudentListSliver(
                  scope: scope,
                  allowFollowUp: false,
                  emptyTitle: '今天应到的学生都已签到',
                  emptyDescription: '老师签课时标为缺勤的学生会列在这里',
                ),
              ],
            ),
          if (category == '') reportGap,
          if (category != 'students')
            SliverToBoxAdapter(
              child: AppCard(
                child: AbsentTeacherList(
                  teachers: attendance.teachers,
                  onOpen: _openTeacher,
                ),
              ),
            ),
        ];
      case TeachingReport.teachers || TeachingReport.groupTeachers:
        return [
          ReportSliverCard(
            slivers: [
              SliverToBoxAdapter(child: TeacherSubjectFilter(request: request)),
              TeacherTableSliver(
                request: request,
                onOpenTeacher: report == TeachingReport.teachers
                    ? _openTeacher
                    : null,
              ),
            ],
          ),
        ];
      case TeachingReport.teacher || TeachingReport.myPerformance:
        if (profile == null) return const [];
        return [
          SliverToBoxAdapter(
            child: TeacherProfileView(
              profile: profile,
              wide: wide,
              onOpenWork: (work) => _openWork(work.id),
            ),
          ),
        ];
      case TeachingReport.classes || TeachingReport.groupClasses:
        return [
          SliverToBoxAdapter(
            child: TeachingClassesView(
              classes: ref.watch(teachingClassesProvider(request)) ?? const [],
              request: request,
              wide: wide,
            ),
          ),
        ];
      case TeachingReport.attention ||
          TeachingReport.myAttention ||
          TeachingReport.myStudents:
        return [
          ReportSliverCard(
            slivers: [
              if (people)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: AppSpace.s12),
                    child: TeachingFollowFilter(scope: scope),
                  ),
                ),
              SliverToBoxAdapter(
                child: TeachingStudentHeading(scope: scope, title: '学生'),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: AppSpace.s4)),
              TeachingStudentListSliver(
                scope: scope,
                allowFollowUp: true,
                emptyTitle: report == TeachingReport.myStudents
                    ? '还没有分到你班上的学生'
                    : '目前没有需要关注的学生',
                emptyDescription: report == TeachingReport.myStudents
                    ? '学生分进你任课的班级后会列在这里'
                    : '成绩下滑、缺勤或长时间未交作品的学生会列在这里',
              ),
            ],
          ),
        ];
      default:
        return const [];
    }
  }
}

/// 数字卡还没到时的占位。
class _TilesSkeleton extends StatelessWidget {
  const _TilesSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
        SizedBox(width: AppSpace.s12),
        Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
        SizedBox(width: AppSpace.s12),
        Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
        SizedBox(width: AppSpace.s12),
        Expanded(child: AppSkeleton(height: 104, radius: AppRadius.card)),
      ],
    );
  }
}
