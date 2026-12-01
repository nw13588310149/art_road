import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/art/art_subject.dart';
import '../../../core/ui/ui.dart';
import '../state/teaching_student_query.dart';
import 'report_parts.dart';
import 'teaching_student_drawer.dart';

/// 名单的跟进状态筛选：放在页头下面，全部 / 待跟进 / 跟进中 / 已记录处理。
class TeachingFollowFilter extends ConsumerWidget {
  const TeachingFollowFilter({required this.scope, super.key});

  final TeachingStudentScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(
      teachingStudentQueryProvider(scope).select((query) => query.status),
    );
    return AppFilterBar<String>(
      items: [
        const AppFilterItem(value: '', label: '全部状态'),
        for (final entry in teachingFollowStatuses.entries)
          AppFilterItem(value: entry.key, label: entry.value),
      ],
      value: status,
      onChanged: ref
          .read(teachingStudentQueryProvider(scope).notifier)
          .setStatus,
    );
  }
}

/// 名单的搜索框：页头右侧，宽屏 260、窄屏 220。
class TeachingStudentSearch extends ConsumerStatefulWidget {
  const TeachingStudentSearch({
    required this.scope,
    required this.wide,
    super.key,
  });

  final TeachingStudentScope scope;
  final bool wide;

  @override
  ConsumerState<TeachingStudentSearch> createState() =>
      _TeachingStudentSearchState();
}

class _TeachingStudentSearchState extends ConsumerState<TeachingStudentSearch> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      teachingStudentQueryProvider(widget.scope).select((q) => q.keyword),
      (_, keyword) {
        if (keyword != _controller.text) _controller.text = keyword;
      },
    );
    final query = ref.read(teachingStudentQueryProvider(widget.scope).notifier);
    return SizedBox(
      width: widget.wide ? 260 : 220,
      child: AppSearchField(
        controller: _controller,
        hint: '搜索学生、班级或老师',
        size: AppControlSize.sm,
        onChanged: query.setKeyword,
        onCleared: () => query.setKeyword(''),
      ),
    );
  }
}

/// 名单的分区标题：人数和排序口径，右边是班级、科目、排序三个菜单。
class TeachingStudentHeading extends ConsumerWidget {
  const TeachingStudentHeading({
    required this.scope,
    required this.title,
    this.showClasses = true,
    super.key,
  });

  final TeachingStudentScope scope;
  final String title;
  final bool showClasses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(teachingStudentViewProvider(scope));
    final query = ref.watch(teachingStudentQueryProvider(scope));
    final notifier = ref.read(teachingStudentQueryProvider(scope).notifier);
    final count = view.lines.length;
    final note = [
      if (query.filtered) '$count / ${view.total} 人' else '${view.total} 人',
      '点一行查看学情与作品',
    ].join(' · ');
    if (view.total == 0) {
      return AppSectionTitle(title: title, note: '0 人');
    }
    return AppSectionTitle(
      title: title,
      note: note,
      trailing: Transform.translate(
        offset: const Offset(AppSpace.s12, 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showClasses && view.classes.length > 1)
              _MenuButton(
                label: query.className.isEmpty ? '全部班级' : query.className,
                semanticLabel: '按班级筛选',
                value: query.className,
                options: [
                  ('', '全部班级'),
                  for (final name in view.classes) (name, name),
                ],
                onChanged: notifier.setClass,
              ),
            _MenuButton(
              label: query.subject.isEmpty ? '全部科目' : query.subject,
              semanticLabel: '按科目筛选',
              value: query.subject,
              options: [
                ('', '全部科目'),
                for (final subject in ArtSubject.values)
                  (subject.label, subject.label),
              ],
              onChanged: notifier.setSubject,
            ),
            _MenuButton(
              label: query.sort == 'recent' ? '最近提交优先' : '关注事项优先',
              semanticLabel: '排序',
              value: query.sort,
              options: const [('risk', '关注事项优先'), ('recent', '最近提交优先')],
              onChanged: notifier.setSort,
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({
    required this.label,
    required this.semanticLabel,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String semanticLabel;
  final String value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Builder(
      builder: (anchor) => AppPlainButton(
        label: label,
        icon: Icons.unfold_more_rounded,
        semanticLabel: '$semanticLabel，当前$label',
        onTap: () async {
          final picked = await showAppMenu<String>(
            context: anchor,
            selected: value,
            items: [
              for (final (key, text) in options)
                AppMenuItem(value: key, label: text),
            ],
          );
          if (picked != null) onChanged(picked);
        },
      ),
    );
  }
}

/// 名单（Sliver）：一行一位学生，按需构建，整行点开学情与作品；能跟进时行尾是「记录跟进」。
class TeachingStudentListSliver extends ConsumerWidget {
  const TeachingStudentListSliver({
    required this.scope,
    required this.allowFollowUp,
    required this.emptyTitle,
    required this.emptyDescription,
    super.key,
  });

  final TeachingStudentScope scope;
  final bool allowFollowUp;
  final String emptyTitle;
  final String emptyDescription;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(teachingStudentViewProvider(scope));
    final query = ref.watch(teachingStudentQueryProvider(scope));
    final notifier = ref.read(teachingStudentQueryProvider(scope).notifier);
    if (view.lines.isEmpty) {
      final keyword = query.keyword.trim();
      return SliverToBoxAdapter(
        child: SizedBox(
          height: 240,
          child: view.total == 0
              ? AppEmptyState(
                  icon: Icons.person_search_outlined,
                  title: emptyTitle,
                  description: emptyDescription,
                )
              : keyword.isNotEmpty
              ? AppEmptyState(
                  icon: Icons.person_search_outlined,
                  title: '没有找到与「$keyword」相关的学生',
                  description: '换个姓名、班级或老师试试',
                  actionLabel: '清除搜索',
                  onAction: () => notifier.setKeyword(''),
                )
              : AppEmptyState(
                  icon: Icons.person_search_outlined,
                  title: '没有符合筛选的学生',
                  description: '换个班级、科目或跟进状态看看',
                  actionLabel: '清除筛选',
                  onAction: notifier.clear,
                ),
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        const SliverToBoxAdapter(child: AppRule()),
        SliverList.builder(
          itemCount: view.lines.length,
          itemBuilder: (context, index) => TeachingStudentRow(
            line: view.lines[index],
            scope: scope,
            allowFollowUp: allowFollowUp,
          ),
        ),
        if (view.focused)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s8),
              child: Row(
                children: [
                  Expanded(
                    child: Text('只显示从提醒点进来的这位学生', style: AppText.caption12),
                  ),
                  Transform.translate(
                    offset: const Offset(AppSpace.s12, 0),
                    child: AppPlainButton(
                      label: '查看完整名单',
                      onTap: notifier.showAll,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 名单里的一行：头像、姓名和出处、要点、最近提交与跟进记录；右边是跟进状态。
class TeachingStudentRow extends StatelessWidget {
  const TeachingStudentRow({
    required this.line,
    required this.scope,
    required this.allowFollowUp,
    super.key,
  });

  final TeachingStudentLine line;
  final TeachingStudentScope scope;
  final bool allowFollowUp;

  @override
  Widget build(BuildContext context) {
    final student = line.student;
    final follow = student.followUp;
    final status = teachingFollowStatuses[student.followStatus] ?? '待跟进';
    final statusColor = switch (student.followStatus) {
      'following' => AppColors.brand,
      'resolved' => AppColors.success,
      _ => AppColors.textPlaceholder,
    };
    final inClass = scope.classId.isNotEmpty;
    final source = [
      if (!inClass) student.className,
      if (!inClass) student.campus,
      if (student.teacher.isNotEmpty) '负责老师 ${student.teacher}',
    ].where((part) => part.isNotEmpty).join(' · ');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppPressable(
                onTap: () => showTeachingStudentDrawer(context, student),
                semanticLabel: '查看${student.name}的学情与作品',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppAvatar(name: student.name, size: 32),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text.rich(
                              TextSpan(
                                text: student.name,
                                style: AppText.body14Strong,
                                children: [
                                  TextSpan(
                                    text: '   $source',
                                    style: AppText.caption12,
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: AppSpace.s4),
                            Text(
                              line.summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.body14,
                            ),
                            const SizedBox(height: AppSpace.s4),
                            Text(
                              student.latestWork.isEmpty
                                  ? '还没有提交作品'
                                  : '最近提交 ${reportShortTime(student.latestWork)} · 已提交 ${student.workCount} 份作品',
                              style: AppText.caption12,
                            ),
                            if (follow != null && follow.note.isNotEmpty) ...[
                              const SizedBox(height: AppSpace.s4),
                              Text(
                                '${follow.owner} ${reportShortTime(follow.updatedAt)} 跟进：${follow.note}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.body13,
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (allowFollowUp) ...[
                        const SizedBox(width: AppSpace.s16),
                        SizedBox(
                          width: 96,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: ReportStatus(
                              label: status,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ] else ...[
                        const SizedBox(width: AppSpace.s16),
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: ReportChevron(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (allowFollowUp)
              Transform.translate(
                offset: const Offset(AppSpace.s12, 0),
                child: AppIconAction(
                  icon: Icons.edit_note_rounded,
                  semanticLabel: '记录跟进：${student.name}',
                  onTap: () =>
                      showTeachingFollowUpDrawer(context, scope, student),
                ),
              ),
          ],
        ),
        const AppRule(),
      ],
    );
  }
}
