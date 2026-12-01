import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/ui.dart';
import '../data/teaching_overview_repository.dart';
import '../data/teaching_report_models.dart';
import '../state/teaching_student_query.dart';
import 'teaching_student_list.dart';

/// 班级学生：右侧抽屉，上面搜索和排序，下面一行一位学生（按需构建），点一行看学情与作品。
Future<void> showTeachingClassStudents(
  BuildContext context, {
  required TeachingRequest request,
  required TeachingClassStat stat,
}) {
  return showAppDrawer<void>(
    context: context,
    builder: (_) => _ClassStudentsDrawer(
      scope: (request: request, classId: stat.id),
      stat: stat,
    ),
  );
}

class _ClassStudentsDrawer extends ConsumerWidget {
  const _ClassStudentsDrawer({required this.scope, required this.stat});

  final TeachingStudentScope scope;
  final TeachingClassStat stat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(teachingStudentViewProvider(scope));
    return AppDrawer(
      title: stat.name,
      subtitle: stat.campus,
      width: AppSize.drawerWide,
      scrollable: false,
      padding: const EdgeInsets.fromLTRB(
        AppSpace.s24,
        AppSpace.s16,
        AppSpace.s24,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (view.total > 0) ...[
            TeachingStudentSearch(scope: scope, wide: true),
            const SizedBox(height: AppSpace.s12),
          ],
          TeachingStudentHeading(
            scope: scope,
            title: '班级学生',
            showClasses: false,
          ),
          const SizedBox(height: AppSpace.s4),
          Expanded(
            child: CustomScrollView(
              slivers: [
                TeachingStudentListSliver(
                  scope: scope,
                  allowFollowUp: false,
                  emptyTitle: '这个班还没有学生',
                  emptyDescription: '学生分进这个班后会列在这里',
                ),
                const SliverToBoxAdapter(child: SizedBox(height: AppSpace.s24)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
