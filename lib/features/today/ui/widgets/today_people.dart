import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/ui.dart';
import '../../data/today_models.dart';
import '../today_select.dart';
import '../today_style.dart';

typedef _PeopleView = ({TodayPeople? people, List<String> busy});

/// 需要跟进的人或事：点一行看详情，跟进后标记一下，下次一眼知道哪些还没管。
class TodayPeopleSection extends ConsumerWidget {
  const TodayPeopleSection({
    required this.onOpen,
    required this.onFollow,
    super.key,
  });

  final ValueChanged<TodayAction> onOpen;
  final ValueChanged<TodayPerson> onFollow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref
        .watch(
          todaySlice<_PeopleView>(
            (state) {
              final people = state.board?.people;
              return (
                people: people,
                busy: [
                  for (final row in people?.rows ?? const <TodayPerson>[])
                    if (state.busy.contains('person:${row.id}')) row.id,
                ],
              );
            },
            (a, b) =>
                a.busy.join('|') == b.busy.join('|') &&
                sameTodayPeople(a.people, b.people),
          ),
        )
        .value;
    final people = view.people;
    if (people == null) return const SizedBox.shrink();
    final rows = people.rows;
    final followed = rows.where((row) => row.followed).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpace.s24),
        const AppRule(),
        const SizedBox(height: AppSpace.s24),
        AppSectionTitle(
          title: people.title,
          note: rows.isEmpty
              ? ''
              : '${people.followLabel} $followed / ${rows.length}',
        ),
        const SizedBox(height: AppSpace.s8),
        if (rows.isEmpty)
          Text(people.empty, style: AppText.body13)
        else
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const AppRule(),
            _PersonRow(
              person: rows[i],
              followLabel: people.followLabel,
              busy: view.busy.contains(rows[i].id),
              onOpen: onOpen,
              onFollow: () => onFollow(rows[i]),
            ),
          ],
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.person,
    required this.followLabel,
    required this.busy,
    required this.onOpen,
    required this.onFollow,
  });

  final TodayPerson person;
  final String followLabel;
  final bool busy;
  final ValueChanged<TodayAction> onOpen;
  final VoidCallback onFollow;

  @override
  Widget build(BuildContext context) {
    final action = person.action;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Row(
        children: [
          Expanded(
            child: AppPressable(
              onTap: action == null ? null : () => onOpen(action),
              semanticLabel:
                  '${person.name}，${person.value}，${person.detail}'
                  '${person.followed ? '，$followLabel' : ''}',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: person.name,
                        children: [
                          if (person.value.isNotEmpty)
                            TextSpan(
                              text: '  ${person.value}',
                              style: AppText.caption12,
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: person.followed
                          ? AppText.body14.copyWith(
                              color: AppColors.textSecondary,
                            )
                          : AppText.body14Strong,
                    ),
                    if (person.detail.isNotEmpty)
                      Text(
                        person.detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body13,
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Transform.translate(
            offset: const Offset(AppSpace.s12, 0),
            child: AppPlainButton(
              label: person.followed ? followLabel : '标记$followLabel',
              icon: person.followed ? Icons.check_rounded : null,
              color: person.followed ? AppColors.textTertiary : AppColors.ink,
              enabled: !busy,
              onTap: onFollow,
            ),
          ),
        ],
      ),
    );
  }
}

/// 快捷入口：这个身份常去的几个地方，一行一个，图标都是中性的墨色线性图标。
class TodayShortcuts extends ConsumerWidget {
  const TodayShortcuts({required this.onOpen, super.key});

  final ValueChanged<TodayAction> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shortcuts =
        ref
            .watch(todayBoardSlice((b) => b.shortcuts, sameTodayShortcuts))
            ?.value ??
        const <TodayShortcut>[];
    if (shortcuts.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpace.s24),
        const AppRule(),
        const SizedBox(height: AppSpace.s24),
        const AppSectionTitle(title: '快捷入口'),
        const SizedBox(height: AppSpace.s8),
        LayoutBuilder(
          builder: (context, box) {
            final columns = box.maxWidth >= 480 ? 3 : 2;
            const gap = AppSpace.s24;
            final width = (box.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              children: [
                for (final shortcut in shortcuts)
                  SizedBox(
                    width: width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AppRule(),
                        AppPressable(
                          onTap: () => onOpen(shortcut.action),
                          semanticLabel: shortcut.label,
                          child: SizedBox(
                            height: 48,
                            child: Row(
                              children: [
                                Icon(
                                  todayIcon(shortcut.icon),
                                  size: 18,
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(width: AppSpace.s8),
                                Expanded(
                                  child: Text(
                                    shortcut.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.body14,
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: AppColors.textTertiary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
