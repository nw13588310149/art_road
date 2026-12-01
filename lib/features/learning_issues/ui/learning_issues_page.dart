import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/ui/ui.dart';
import '../../../core/widgets/app_refresh_indicator.dart';
import '../../shell/state/shell_controller.dart';
import '../../today/ui/today_page.dart' show todayDateLabel;
import '../data/learning_issue_models.dart';
import '../state/learning_issue_controller.dart';
import 'learning_issue_drawer.dart';
import 'learning_issue_parts.dart';

/// 学生问题（`/learning-issues`）：老师看自己提出的、校长看全校的，学生看「老师提出的问题」。
///
/// 版式与校长端「今日工作 / 全校学情」同一套数据页：渐变头图（解决率环 + 焦点卡）、
/// 四张数字卡，左栏「问题清单」（页签 + 搜索），右栏说明与入口。解决率只在头图出现。
/// 问题在作品点评和月考讲评里提出。
class LearningIssuesPage extends ConsumerStatefulWidget {
  const LearningIssuesPage({super.key});

  @override
  ConsumerState<LearningIssuesPage> createState() => _LearningIssuesPageState();
}

class _LearningIssuesPageState extends ConsumerState<LearningIssuesPage> {
  static const double _gap = AppSpace.s16;

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  LearningIssueFilterController get _filter =>
      ref.read(learningIssueFilterProvider.notifier);

  void _clearSearch() {
    _search.clear();
    _filter.setKeyword('');
  }

  Future<void> _refresh() async {
    ref.invalidate(learningIssueSummaryProvider);
    try {
      await ref.read(learningIssueSummaryProvider.future);
    } catch (_) {}
  }

  void _open(LearningIssue issue, {required bool student}) {
    showLearningIssueDrawer(context, issueId: issue.id, student: student);
  }

  /// 头图右侧焦点：有到期复查先复查，否则下一条待解决。
  LearningIssue? _focusIssue(LearningIssueSummary summary) {
    LearningIssue? due;
    LearningIssue? open;
    for (final issue in summary.issues) {
      if (issue.resolved) continue;
      if (issue.due) {
        due ??= issue;
      } else {
        open ??= issue;
      }
      if (due != null) break;
    }
    return due ?? open;
  }

  String _summaryLine(LearningIssueSummary summary, {required bool student}) {
    if (summary.total == 0) {
      return student ? '老师还没有给你提出问题。' : '还没有提出过问题。';
    }
    if (summary.openCount == 0) {
      return '提出的 ${summary.total} 个问题都已解决。';
    }
    final due = summary.dueCount;
    if (due > 0) {
      return '待解决 ${summary.openCount} 个，其中 $due 个到了复查时间。';
    }
    return '待解决 ${summary.openCount} 个，都还没到复查时间。';
  }

  /// 第四张卡：校长看提出老师；老师看涉及几位学生；学生看全部问题来自几位老师。
  AppDataTile _fourthTile(
    LearningIssueSummary summary, {
    required bool student,
    required bool school,
  }) {
    void openAll() => _filter.setView('all');
    if (school) {
      LearningIssueTeacherStat? top;
      for (final teacher in summary.teachers) {
        if (top == null || teacher.total > top.total) top = teacher;
      }
      return AppDataTile(
        label: '提出老师',
        value: '${summary.teachers.length}',
        unit: '位',
        caption: top == null ? '暂无老师提出' : '最多：${top.name} ${top.total} 个',
        icon: Icons.groups_outlined,
        tint: AppDataTint.purple,
        onTap: openAll,
      );
    }
    if (student) {
      final teachers = {
        for (final issue in summary.issues)
          if (issue.teacherName.isNotEmpty) issue.teacherName,
      };
      return AppDataTile(
        label: '全部问题',
        value: '${summary.total}',
        unit: '个',
        caption: teachers.isEmpty ? '暂无老师提出' : '来自 ${teachers.length} 位老师',
        icon: Icons.format_list_bulleted_rounded,
        tint: AppDataTint.purple,
        onTap: openAll,
      );
    }
    String key(LearningIssue issue) =>
        issue.studentId.isNotEmpty ? issue.studentId : issue.studentName;
    final students = {for (final issue in summary.issues) key(issue)};
    final waiting = {
      for (final issue in summary.issues)
        if (!issue.resolved) key(issue),
    };
    return AppDataTile(
      label: '涉及学生',
      value: '${students.length}',
      unit: '位',
      caption: students.isEmpty
          ? '还没有提出过问题'
          : (waiting.isEmpty ? '问题都已解决' : '${waiting.length} 位还有待解决'),
      icon: Icons.people_outline_rounded,
      tint: AppDataTint.purple,
      onTap: openAll,
    );
  }

  List<AppDataTile> _tiles(
    LearningIssueSummary summary, {
    required bool student,
    required bool school,
  }) {
    return [
      AppDataTile(
        label: '待解决',
        value: '${summary.openCount}',
        unit: '个',
        caption: summary.dueCount > 0
            ? '其中 ${summary.dueCount} 个到复查'
            : '都还没到复查时间',
        icon: Icons.track_changes_outlined,
        tint: AppDataTint.pink,
        onTap: () => _filter.setView('open'),
      ),
      AppDataTile(
        label: '到复查',
        value: '${summary.dueCount}',
        unit: '个',
        caption: summary.dueCount > 0 ? '优先复查这些' : '暂无到期',
        icon: Icons.event_available_outlined,
        tint: AppDataTint.amber,
        onTap: () => _filter.setView('open'),
      ),
      AppDataTile(
        label: '已解决',
        value: '${summary.resolvedCount}',
        unit: '个',
        caption: '复查后标记解决',
        icon: Icons.check_circle_outline_rounded,
        tint: AppDataTint.teal,
        onTap: () => _filter.setView('resolved'),
      ),
      _fourthTile(summary, student: student, school: school),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(learningIssueSummaryProvider);
    final summary = async.valueOrNull;
    final filter = ref.watch(learningIssueFilterProvider);
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final student = role == 'student';
    final school = role == 'principal' || role == 'admin';
    final title = student ? '老师提出的问题' : '学生问题';

    final Widget content;
    if (summary == null) {
      content = async.hasError
          ? AppCard(
              child: SizedBox(
                height: 320,
                child: isForbiddenError(async.error)
                    ? const AppForbiddenState()
                    : AppErrorState(
                        title: '问题列表加载失败',
                        description: '请检查网络后重试',
                        onRetry: _refresh,
                      ),
              ),
            )
          : const _Skeleton();
    } else {
      final focus = _focusIssue(summary);
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _IssuesHero(
            title: title,
            line: _summaryLine(summary, student: student),
            rate: summary.resolutionRate,
            ratio: summary.total == 0
                ? 0.0
                : summary.resolvedCount / summary.total,
            total: summary.total,
            student: student,
            focus: focus,
            refreshing: async.isLoading,
            onRefresh: _refresh,
            onOpenFocus: focus == null
                ? null
                : () => _open(focus, student: student),
          ),
          const SizedBox(height: _gap),
          AppDataTiles(
            items: _tiles(summary, student: student, school: school),
          ),
          const SizedBox(height: _gap),
          LayoutBuilder(
            builder: (context, box) {
              final sideWidth = box.maxWidth >= 900 ? 340.0 : 300.0;
              final main = AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ListHeader(
                      summary: summary,
                      view: filter.view,
                      onView: _filter.setView,
                      search: student || summary.total == 0
                          ? null
                          : AppSearchField(
                              controller: _search,
                              hint: school ? '搜索学生、问题、老师' : '搜索学生、问题',
                              size: AppControlSize.sm,
                              onChanged: _filter.setKeyword,
                              onCleared: _clearSearch,
                            ),
                    ),
                    const SizedBox(height: AppSpace.s8),
                    _list(
                      summary,
                      filter,
                      student: student,
                      school: school,
                    ),
                  ],
                ),
              );
              final side = AppCard(
                child: _IssueSide(
                  summary: summary,
                  student: student,
                  school: school,
                ),
              );
              if (box.maxWidth - _gap - sideWidth < 480) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    main,
                    const SizedBox(height: _gap),
                    side,
                  ],
                );
              }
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
      );
    }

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

  Widget _list(
    LearningIssueSummary summary,
    LearningIssueFilter filter, {
    required bool student,
    required bool school,
  }) {
    final rows = ref.watch(visibleLearningIssuesProvider);
    if (rows.isEmpty) return _empty(summary, filter, student: student);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final issue in rows) ...[
          const AppRule(),
          LearningIssueRow(
            issue: issue,
            showStudent: !student,
            showTeacher: student || school,
            onTap: () => _open(issue, student: student),
          ),
        ],
        const AppRule(),
        const SizedBox(height: AppSpace.s16),
        Text('已显示全部 ${rows.length} 个问题', style: AppText.caption12),
      ],
    );
  }

  Widget _empty(
    LearningIssueSummary summary,
    LearningIssueFilter filter, {
    required bool student,
  }) {
    final keyword = filter.keyword.trim();
    final (title, description, action, onAction) = keyword.isNotEmpty
        ? (
            '没有找到与「$keyword」相关的问题',
            '换个学生姓名或问题再搜。',
            '清除搜索',
            _clearSearch,
          )
        : summary.total == 0
        ? (
            student ? '老师还没有给你提出问题' : '还没有提出过问题',
            student
                ? '老师点评作品或讲评试卷时提出的问题，会出现在这里。'
                : '点评作品、讲评月考试卷时，点「提出学生问题」给学生留一个学习目标。',
            null,
            null,
          )
        : filter.view == 'open'
        ? (
            '问题都解决了',
            student ? '新的问题会出现在这里，也会出现在「今日学习」里。' : '复查后标记为已解决的问题在「已解决」里。',
            '查看已解决',
            () => _filter.setView('resolved'),
          )
        : (
            '还没有已解决的问题',
            '复查后标记为已解决的问题会出现在这里。',
            '查看待解决',
            () => _filter.setView('open'),
          );
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: AppEmptyState(
        icon: Icons.track_changes_outlined,
        title: title,
        description: description,
        actionLabel: action,
        onAction: onAction,
      ),
    );
  }
}

/// 渐变头图：标题、待解决摘要、解决率环、右侧焦点卡。
class _IssuesHero extends StatelessWidget {
  const _IssuesHero({
    required this.title,
    required this.line,
    required this.rate,
    required this.ratio,
    required this.total,
    required this.student,
    required this.focus,
    required this.refreshing,
    required this.onRefresh,
    required this.onOpenFocus,
  });

  final String title;
  final String line;
  final int rate;
  final double ratio;
  final int total;
  final bool student;
  final LearningIssue? focus;
  final bool refreshing;
  final VoidCallback onRefresh;
  final VoidCallback? onOpenFocus;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final issue = focus;
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                AppDataHeroPill(
                  icon: Icons.calendar_today_outlined,
                  label: todayDateLabel(now),
                ),
                const SizedBox(width: AppSpace.s8),
                AppDataGlassIconButton(
                  icon: Icons.refresh_rounded,
                  label: '刷新问题列表',
                  enabled: !refreshing,
                  onTap: onRefresh,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.title24.copyWith(color: AppColors.onBrand),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              line,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.body14.copyWith(
                color: AppColors.onBrand.withValues(alpha: 0.86),
              ),
            ),
          ],
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: '解决率',
          primary: '$rate',
          secondary: '%',
          ratio: ratio,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel: '解决率 $rate%，共提出 $total 个问题',
        ),
        focus: (_) {
          if (issue == null) {
            return AppDataFocusCard(
              empty: true,
              icon: total == 0
                  ? Icons.event_available_outlined
                  : Icons.check_rounded,
              tint: AppDataTint.teal,
              title: total == 0
                  ? (student ? '还没有老师提出的问题' : '还没有提出过问题')
                  : '待解决的问题都处理完了',
              reason: total == 0
                  ? (student
                        ? '老师点评或讲评时提出的问题会出现在这里。'
                        : '点评作品、讲评试卷时可以提出。')
                  : '可以看看已解决，或去点评时再提出。',
            );
          }
          final due = issue.due;
          final who = student || issue.studentName.isEmpty
              ? issue.title
              : '${issue.studentName} · ${issue.title}';
          final reason = due
              ? (issue.reviewAt.isEmpty
                    ? '已到复查时间'
                    : '${issueDate(issue.reviewAt)}复查')
              : (issue.suggestion.isEmpty
                    ? '待解决'
                    : issue.suggestion);
          return AppDataFocusCard(
            tag: due
                ? (student ? '到复查' : '先复查')
                : (student ? '先看这条' : '下一条'),
            urgent: due && !student,
            icon: due
                ? Icons.event_available_outlined
                : Icons.track_changes_outlined,
            tint: due ? AppDataTint.amber : AppDataTint.pink,
            title: who,
            reason: reason,
            primaryLabel: '打开详情',
            onPrimary: onOpenFocus,
          );
        },
      ),
    );
  }
}

/// 左卡标题行：「问题清单」、待解决 / 已解决 / 全部，右侧搜索。窄时搜索换到下一行。
class _ListHeader extends StatelessWidget {
  const _ListHeader({
    required this.summary,
    required this.view,
    required this.onView,
    this.search,
  });

  final LearningIssueSummary summary;
  final String view;
  final ValueChanged<String> onView;
  final Widget? search;

  static const double _searchMaxWidth = 240;

  /// 标题 + 三个页签约 240，加上搜索框最窄 180。
  static const double _oneRowWidth = 460;

  @override
  Widget build(BuildContext context) {
    final tabs = AppViewTabs<String>(
      dense: true,
      items: [
        AppViewTab(value: 'open', label: '待解决', count: summary.openCount),
        AppViewTab(
          value: 'resolved',
          label: '已解决',
          count: summary.resolvedCount,
        ),
        AppViewTab(value: 'all', label: '全部', count: summary.total),
      ],
      value: view,
      onChanged: onView,
    );
    final heading = Semantics(
      header: true,
      child: Text('问题清单', style: AppText.title16),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final field = search;
        if (field == null || box.maxWidth >= _oneRowWidth) {
          return Row(
            children: [
              heading,
              const SizedBox(width: AppSpace.s24),
              tabs,
              if (field != null) ...[
                const SizedBox(width: AppSpace.s16),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: _searchMaxWidth,
                      ),
                      child: field,
                    ),
                  ),
                ),
              ],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                heading,
                const SizedBox(width: AppSpace.s24),
                tabs,
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            field,
          ],
        );
      },
    );
  }
}

/// 侧栏只放说明与入口：校长看各位老师；老师看在哪里提出；学生看怎么解决。
class _IssueSide extends StatelessWidget {
  const _IssueSide({
    required this.summary,
    required this.student,
    required this.school,
  });

  final LearningIssueSummary summary;
  final bool student;
  final bool school;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (school) ...[
          const AppSectionTitle(title: '各位老师', note: '已解决 / 提出'),
          const SizedBox(height: AppSpace.s4),
          for (final teacher in summary.teachers)
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(child: Text(teacher.name, style: AppText.body14)),
                  Text(
                    '${teacher.resolved} / ${teacher.total}',
                    style: AppText.number(size: 14),
                  ),
                ],
              ),
            ),
        ] else if (student) ...[
          const AppSectionTitle(title: '怎么解决'),
          const SizedBox(height: AppSpace.s8),
          for (final (index, line) in const [
            '先看清老师写的具体表现。',
            '按学习建议完成课程或练习。',
            '练好后请老师复查，老师确认后标记为已解决。',
          ].indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.s8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 20,
                    child: Text(
                      '${index + 1}',
                      style: AppText.number(
                        size: 13,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                  Expanded(child: Text(line, style: AppText.body13)),
                ],
              ),
            ),
        ] else ...[
          const AppSectionTitle(title: '在哪里提出'),
          const SizedBox(height: AppSpace.s8),
          Text(
            '点评作品或讲评月考试卷时，选中一位学生，点「提出学生问题」。',
            style: AppText.body13,
          ),
          const SizedBox(height: AppSpace.s4),
          Transform.translate(
            offset: const Offset(-AppSpace.s12, 0),
            child: Row(
              children: [
                AppPlainButton(
                  label: '去作品点评',
                  onTap: () =>
                      Navigator.of(context).pushNamed(RoutePaths.artworks),
                ),
                AppPlainButton(
                  label: '去班级学情',
                  onTap: () =>
                      Navigator.of(context).pushNamed(RoutePaths.studyCenter),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// 首次加载占位：头图 + 四张卡 + 左右栏。
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSkeleton(height: 168, radius: AppRadius.card),
        SizedBox(height: AppSpace.s16),
        Row(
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
        SizedBox(height: AppSpace.s16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: AppCard(child: AppSkeleton(height: 260))),
            SizedBox(width: AppSpace.s16),
            SizedBox(
              width: 300,
              child: AppCard(child: AppSkeletonText(lines: 8, lineHeight: 20)),
            ),
          ],
        ),
      ],
    );
  }
}
