import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/route_paths.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/ui/ui.dart';
import '../../shell/state/shell_controller.dart';
import '../data/learning_issue_models.dart';
import '../state/learning_issue_controller.dart';
import 'learning_issue_drawer.dart';
import 'learning_issue_parts.dart';

/// 学生问题（`/learning-issues`）：老师看自己提出的、校长看全校的，学生看「老师提出的问题」。
/// 从「今日」的常用入口进来；问题本身在作品点评和月考讲评里提出。
class LearningIssuesPage extends ConsumerStatefulWidget {
  const LearningIssuesPage({super.key});

  @override
  ConsumerState<LearningIssuesPage> createState() => _LearningIssuesPageState();
}

class _LearningIssuesPageState extends ConsumerState<LearningIssuesPage> {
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

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(learningIssueSummaryProvider);
    final summary = async.valueOrNull;
    final filter = ref.watch(learningIssueFilterProvider);
    final role = ref.watch(shellControllerProvider.select((s) => s.user.role));
    final student = role == 'student';
    final school = role == 'principal' || role == 'admin';
    return AppPageBody(
      builder: (context, wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTitleBar(
            title: student ? '老师提出的问题' : '学生问题',
            tabs: AppViewTabs<String>(
              items: const [
                AppViewTab(value: 'open', label: '待解决'),
                AppViewTab(value: 'resolved', label: '已解决'),
                AppViewTab(value: 'all', label: '全部'),
              ],
              value: filter.view,
              onChanged: _filter.setView,
            ),
            actions: [
              if (!student && summary != null && summary.total > 0)
                SizedBox(
                  width: wide ? 260 : 220,
                  child: AppSearchField(
                    controller: _search,
                    hint: school ? '搜索学生、问题、老师' : '搜索学生、问题',
                    onChanged: _filter.setKeyword,
                    onCleared: _clearSearch,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpace.s24),
          if (summary == null)
            async.hasError
                ? Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: isForbiddenError(async.error)
                        ? const AppForbiddenState()
                        : AppErrorState(
                            title: '问题列表加载失败',
                            description: '请检查网络后重试',
                            onRetry: () =>
                                ref.invalidate(learningIssueSummaryProvider),
                          ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < 4; i++) ...[
                        const AppRule(),
                        const LearningIssueRowSkeleton(),
                      ],
                    ],
                  )
          else
            _Columns(
              wide: wide,
              main: _list(summary, filter, student: student, school: school),
              side: _IssueSide(
                summary: summary,
                student: student,
                school: school,
              ),
            ),
        ],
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
            onTap: () => showLearningIssueDrawer(
              context,
              issueId: issue.id,
              student: student,
            ),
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
      padding: const EdgeInsets.only(top: 40, bottom: 24),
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

/// 侧栏：解决率和几个数；校长看各位老师；老师看在哪里提出；学生看怎么解决。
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
        Row(
          children: [
            AppProgressRing(
              value: summary.total == 0
                  ? 0
                  : summary.resolvedCount / summary.total,
              size: 64,
              semanticLabel: '解决率',
              child: Text(
                '${summary.resolutionRate}%',
                style: AppText.number(size: 14),
              ),
            ),
            const SizedBox(width: AppSpace.s16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('解决率', style: AppText.body14),
                  Text(
                    student
                        ? '老师一共提出 ${summary.total} 个'
                        : (school
                              ? '全校老师一共提出 ${summary.total} 个'
                              : '你一共提出 ${summary.total} 个'),
                    style: AppText.caption12,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s12),
        const AppRule(),
        AppStatRow(
          label: '待解决',
          value: '${summary.openCount}',
          unit: '个',
          caption: summary.dueCount > 0
              ? '其中 ${summary.dueCount} 个到了复查时间'
              : '都还没到复查时间',
        ),
        const AppRule(),
        AppStatRow(
          label: '已解决',
          value: '${summary.resolvedCount}',
          unit: '个',
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
          child: AppRule(),
        ),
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
        final width = AppPageBody.sideWidth(wide);
        if (box.maxWidth - gap - width < 480) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              main,
              const Padding(
                padding: EdgeInsets.symmetric(vertical: AppSpace.s24),
                child: AppRule(),
              ),
              side,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: main),
            SizedBox(width: gap),
            SizedBox(width: width, child: side),
          ],
        );
      },
    );
  }
}
