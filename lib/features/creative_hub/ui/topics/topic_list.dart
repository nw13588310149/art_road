import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../../shell/state/shell_controller.dart';
import '../../data/creative_models.dart';
import '../../state/creative_controllers.dart';
import '../creative_widgets.dart';
import 'topic_row.dart';

/// 优秀课件的入口屏：与校长端「今日工作」同一套数据页版式，自铺 [AppColors.page]。
///
/// 渐变头图（覆盖科目环 + 焦点卡：学生是推荐的一份课件，老师是「新增课件」）、
/// 四张数字卡，下面一张卡片里是视图、搜索、科目筛选和一行一份的课件列表。
class TopicList extends ConsumerStatefulWidget {
  const TopicList({
    required this.onOpen,
    required this.onCreate,
    this.onBack,
    super.key,
  });
  final ValueChanged<LearningTopic> onOpen;
  final VoidCallback onCreate;

  /// 从别的页面带着科目、知识点进来时才有。
  final VoidCallback? onBack;

  @override
  ConsumerState<TopicList> createState() => _TopicListState();
}

class _TopicListState extends ConsumerState<TopicList> {
  late final _search = TextEditingController(
    text: ref.read(learningTopicsProvider).keyword,
  );

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _favorite(LearningTopic topic) async {
    final error = await ref
        .read(learningTopicsProvider.notifier)
        .favorite(topic.id);
    if (mounted && error != null) AppToast.showError(context, error);
  }

  List<AppDataTile> _tiles(
    List<LearningTopic> items,
    LearningTopicsController controller,
  ) {
    String short(String subject) => subject == '美术常识' ? '常识' : subject;
    final bySubject = [
      for (final subject in creativeSubjects)
        if (items.any((topic) => topic.subject == subject))
          '${short(subject)} ${items.where((topic) => topic.subject == subject).length}',
    ];
    final resources = {
      for (final topic in items)
        for (final resource in topic.resources) resource.id,
    };
    final minutes = items.fold<int>(0, (sum, topic) => sum + topic.minutes);
    final saved = items.where((topic) => topic.favorite).length;
    final mine = items.where((topic) => topic.mine).length;
    return [
      AppDataTile(
        label: '全部课件',
        value: '${items.length}',
        unit: '份',
        caption: bySubject.isEmpty ? '还没有课件' : bySubject.join('、'),
        icon: Icons.co_present_outlined,
        tint: AppDataTint.purple,
        onTap: () => controller.filter(view: 'all', subject: ''),
      ),
      AppDataTile(
        label: '我的收藏',
        value: '$saved',
        unit: '份',
        caption: saved > 0 ? '点书签可取消收藏' : '在课件右侧点书签收藏',
        icon: Icons.bookmark_border_rounded,
        tint: AppDataTint.pink,
        onTap: () => controller.filter(view: 'saved', subject: ''),
      ),
      AppDataTile(
        label: '我的发布',
        value: '$mine',
        unit: '份',
        caption: mine > 0 ? '发布后所有人都能打开' : '把一个知识点整理成课件',
        icon: Icons.upload_file_outlined,
        tint: AppDataTint.teal,
        onTap: () => controller.filter(view: 'mine', subject: ''),
      ),
      AppDataTile(
        label: '阅读资料',
        value: '${resources.length}',
        unit: '份',
        caption: minutes > 0 ? '课件建议时长合计约 $minutes 分钟' : '课件里附带的书刊和 PDF',
        icon: Icons.menu_book_outlined,
        tint: AppDataTint.amber,
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(learningTopicsProvider.select((state) => state.keyword), (
      _,
      keyword,
    ) {
      if (_search.text != keyword) _search.text = keyword;
    });
    final state = ref.watch(learningTopicsProvider);
    final controller = ref.read(learningTopicsProvider.notifier);
    final student =
        ref.watch(shellControllerProvider.select((shell) => shell.user.role)) ==
        'student';
    final items = state.items;
    final firstLoad = state.loading && items.isEmpty;

    final list = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ListHeader(
            view: state.view,
            onView: (view) => controller.filter(view: view),
            search: AppSearchField(
              controller: _search,
              hint: '搜索课件、知识点',
              size: AppControlSize.sm,
              onChanged: (keyword) => controller.filter(keyword: keyword),
            ),
            // 老师的「新增课件」在头图焦点卡上，学生的放在这里。
            create: student
                ? AppPlainButton(
                    label: '新增课件',
                    icon: Icons.add_rounded,
                    onTap: widget.onCreate,
                  )
                : null,
          ),
          const SizedBox(height: AppSpace.s4),
          AppFilterBar<String>(
            items: [
              const AppFilterItem(value: '', label: '全部'),
              for (final subject in creativeSubjects)
                AppFilterItem(
                  value: subject,
                  label: topicSubjectLabel(subject),
                ),
            ],
            value: state.subject,
            onChanged: (subject) => controller.filter(subject: subject),
          ),
          const SizedBox(height: AppSpace.s8),
          _body(state, controller, student: student),
        ],
      ),
    );

    return AppDataPageScaffold(
      padding: const EdgeInsets.only(bottom: AppSpace.s16),
      onRefresh: controller.load,
      children: [
        if (firstLoad) ...[
          const AppSkeleton(height: 168, radius: AppRadius.card),
          const AppSkeleton(height: 104, radius: AppRadius.card),
        ] else ...[
          _TopicsHero(
            items: items,
            student: student,
            refreshing: state.loading,
            onRefresh: controller.load,
            onBack: widget.onBack,
            onOpen: widget.onOpen,
            onCreate: widget.onCreate,
          ),
          AppDataTiles(items: _tiles(items, controller)),
        ],
        list,
      ],
    );
  }

  Widget _body(
    CreativeState<LearningTopic> state,
    LearningTopicsController controller, {
    required bool student,
  }) {
    if (state.loading && state.items.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < 6; i++) ...[
            const AppRule(),
            const TopicRowSkeleton(),
          ],
        ],
      );
    }
    if (state.error.isNotEmpty && state.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: AppErrorState(
          title: '课件加载失败',
          description: state.error,
          onRetry: controller.load,
        ),
      );
    }
    final rows = controller.visible;
    if (rows.isEmpty) return _empty(state, controller, student: student);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final topic in rows) ...[
          const AppRule(),
          TopicRow(
            topic: topic,
            withSubject: state.subject.isEmpty,
            onTap: () => widget.onOpen(topic),
            onFavorite: () => _favorite(topic),
          ),
        ],
        const AppRule(),
        const SizedBox(height: AppSpace.s16),
        Text(
          rows.length == state.items.length
              ? '已显示全部课件'
              : '筛选出 ${rows.length} 份课件',
          style: AppText.caption12,
        ),
      ],
    );
  }

  Widget _empty(
    CreativeState<LearningTopic> state,
    LearningTopicsController controller, {
    required bool student,
  }) {
    final keyword = state.keyword.trim();
    final inView = state.items.where(
      (topic) =>
          (state.view != 'saved' || topic.favorite) &&
          (state.view != 'mine' || topic.mine),
    );
    final scope = switch (state.view) {
      'saved' => '收藏的课件',
      'mine' => '发布的课件',
      _ => '课件',
    };
    final (title, description, action, onAction) = keyword.isNotEmpty
        ? (
            '没有找到与「$keyword」相关的课件',
            '换一个知识点或绘画技巧再搜。',
            '清除搜索',
            () => controller.filter(keyword: ''),
          )
        : state.subject.isNotEmpty && inView.isNotEmpty
        ? (
            '${topicSubjectLabel(state.subject)}还没有$scope',
            '换个科目看看。',
            '查看全部科目',
            () => controller.filter(subject: ''),
          )
        : state.view == 'saved'
        ? (
            '还没有收藏的课件',
            '在课件右侧点书签收藏，之后在这里就能找到。',
            '去看全部课件',
            () => controller.filter(view: 'all', subject: ''),
          )
        : state.view == 'mine'
        ? (
            '还没有发布过课件',
            student ? '把一个知识点整理成几页资料，发布后会出现在这里。' : '点头图上的「新增课件」，发布后会出现在这里。',
            null,
            null,
          )
        : ('还没有课件', '老师和同学发布的课件会出现在这里。', null, null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: AppEmptyState(
        title: title,
        description: description,
        actionLabel: action,
        onAction: onAction,
      ),
    );
  }
}

/// 渐变头图：标题、一句说明、覆盖科目环，右边焦点卡。
class _TopicsHero extends StatelessWidget {
  const _TopicsHero({
    required this.items,
    required this.student,
    required this.refreshing,
    required this.onRefresh,
    required this.onBack,
    required this.onOpen,
    required this.onCreate,
  });

  final List<LearningTopic> items;
  final bool student;
  final bool refreshing;
  final Future<void> Function() onRefresh;
  final VoidCallback? onBack;
  final ValueChanged<LearningTopic> onOpen;
  final VoidCallback onCreate;

  /// 学生的推荐：列表里第一份不是自己发布、还没收藏的课件。
  LearningTopic? get _pick {
    LearningTopic? fallback;
    for (final topic in items) {
      if (topic.mine) continue;
      fallback ??= topic;
      if (!topic.favorite) return topic;
    }
    return fallback ?? items.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final covered = [
      for (final subject in creativeSubjects)
        if (items.any((topic) => topic.subject == subject)) subject,
    ];
    final missing = [
      for (final subject in creativeSubjects)
        if (!covered.contains(subject)) subject,
    ];
    final all = creativeSubjects.length;
    return AppDataHero(
      child: AppDataHeroRow(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (onBack != null) ...[
                  AppDataGlassIconButton(
                    icon: Icons.arrow_back_rounded,
                    label: '返回',
                    onTap: onBack!,
                  ),
                  const SizedBox(width: AppSpace.s8),
                ],
                const AppDataHeroPill(
                  icon: Icons.auto_stories_outlined,
                  label: '读资料 · 做练习 · 请老师点评',
                ),
                const SizedBox(width: AppSpace.s8),
                AppDataGlassIconButton(
                  icon: Icons.refresh_rounded,
                  label: '刷新课件',
                  enabled: !refreshing,
                  onTap: () => onRefresh(),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s12),
            Text(
              '优秀课件',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.title24.copyWith(color: AppColors.onBrand),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(
              '一个知识点配几页资料，读完做一次局部练习。',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.body14.copyWith(
                color: AppColors.onBrand.withValues(alpha: 0.86),
              ),
            ),
          ],
        ),
        ring: (narrow) => AppDataHeroRing(
          caption: '覆盖科目',
          primary: '${covered.length}',
          secondary: ' / $all',
          ratio: all == 0 ? 0 : covered.length / all,
          size: narrow ? AppDataLook.narrowRingSize : AppDataLook.wideRingSize,
          semanticLabel: missing.isEmpty
              ? '$all 个科目都有课件'
              : '$all 个科目里 ${covered.length} 个有课件，${missing.join('、')}还没有',
        ),
        focus: (_) {
          if (!student) {
            return AppDataFocusCard(
              tag: missing.isEmpty ? '整理课件' : '${missing.first}还缺课件',
              icon: Icons.post_add_rounded,
              tint: AppDataTint.teal,
              title: '新增一份课件',
              reason: '一个知识点配几页资料',
              primaryLabel: '新增课件',
              onPrimary: onCreate,
            );
          }
          final topic = _pick;
          if (topic == null) {
            return const AppDataFocusCard(
              empty: true,
              icon: Icons.co_present_outlined,
              tint: AppDataTint.purple,
              title: '还没有课件',
              reason: '老师和同学发布的课件会出现在这里',
            );
          }
          return AppPressable(
            onTap: () => onOpen(topic),
            semanticLabel: '打开课件：${topic.title}',
            child: AppDataFocusCard(
              tag: '推荐',
              icon: Icons.co_present_outlined,
              tint: AppDataTint.purple,
              title: topic.title,
              reason: [
                topicSubjectLabel(topic.subject),
                topic.level,
                '${topic.minutes} 分钟',
              ].where((part) => part.isNotEmpty).join(' · '),
              primaryLabel: '打开课件',
              onPrimary: () => onOpen(topic),
            ),
          );
        },
      ),
    );
  }
}

/// 卡片标题行：全部课件 / 我的收藏 / 我的发布，右边搜索（学生还有新增）。窄时换行。
class _ListHeader extends StatelessWidget {
  const _ListHeader({
    required this.view,
    required this.onView,
    required this.search,
    this.create,
  });

  final String view;
  final ValueChanged<String> onView;
  final Widget search;
  final Widget? create;

  @override
  Widget build(BuildContext context) {
    final tabs = AppViewTabs<String>(
      items: const [
        AppViewTab(value: 'all', label: '全部课件'),
        AppViewTab(value: 'saved', label: '我的收藏'),
        AppViewTab(value: 'mine', label: '我的发布'),
      ],
      value: view,
      onChanged: onView,
    );
    final tools = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: search,
          ),
        ),
        if (create != null) ...[const SizedBox(width: AppSpace.s8), create!],
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 560) {
          return Row(
            children: [
              tabs,
              const SizedBox(width: AppSpace.s16),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: tools),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [tabs, const SizedBox(height: AppSpace.s8), tools],
        );
      },
    );
  }
}
