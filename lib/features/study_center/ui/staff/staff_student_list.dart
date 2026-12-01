import 'package:flutter/material.dart';

import '../../../../core/art/art_tokens.dart';
import '../../../../core/ui/ui.dart';
import '../../data/study_logic.dart';
import '../../data/study_models.dart';

/// 成绩排名（Sliver）：分区标题右边搜索姓名 / 准考证号，整行点开学生的成绩报告。
///
/// 和 `AppDataTable` 同一个样子（12 号表头、行间细线、数字右对齐），行是按需构建的，
/// 二百人也不卡。
class StaffStudentListSliver extends StatelessWidget {
  const StaffStudentListSliver({
    required this.rows,
    required this.subjectName,
    required this.totalCount,
    required this.keyword,
    required this.onKeywordChanged,
    required this.onOpen,
    required this.wide,
    this.overflowCount = 0,
    super.key,
  });

  /// 已排序、已过滤的行。
  final List<ScoreQueryRow> rows;

  /// 空串表示总分。
  final String subjectName;
  final int totalCount;

  /// 超出统计上限、未加载的人数。
  final int overflowCount;
  final String keyword;
  final ValueChanged<String> onKeywordChanged;
  final ValueChanged<ScoreQueryRow> onOpen;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final note = [
      keyword.trim().isEmpty
          ? '共 $totalCount 人'
          : '匹配 ${rows.length} / $totalCount 人',
      if (overflowCount > 0) '仅统计前 $totalCount 名',
      '点一行查看成绩报告',
    ].join(' · ');
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: AppSectionTitle(
            title: subjectName.isEmpty ? '总分排名' : '$subjectName排名',
            note: note,
            trailing: SizedBox(
              width: wide ? 260 : 220,
              child: _SearchField(
                initial: keyword,
                onChanged: onKeywordChanged,
              ),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpace.s8)),
        if (rows.isEmpty)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 200,
              child: keyword.trim().isEmpty
                  ? const AppEmptyState(
                      icon: Icons.person_search_outlined,
                      title: '暂无成绩',
                      description: '本场考试出分后会按名次列出学生',
                    )
                  : AppEmptyState(
                      icon: Icons.person_search_outlined,
                      title: '没有找到与「${keyword.trim()}」相关的学生',
                      description: '换个姓名或准考证号试试',
                      actionLabel: '清除搜索',
                      onAction: () => onKeywordChanged(''),
                    ),
            ),
          )
        else ...[
          SliverToBoxAdapter(
            child: _ListHead(showGrade: subjectName.isNotEmpty),
          ),
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) => _StudentRow(
              row: rows[index],
              subjectName: subjectName,
              onTap: () => onOpen(rows[index]),
            ),
          ),
        ],
      ],
    );
  }
}

const _rankWidth = 44.0;
const _avatarSize = 32.0;
const _scoreWidth = 96.0;
const _gradeWidth = 64.0;
const _chevronWidth = 24.0;
const _gap = AppSpace.s16;

class _ListHead extends StatelessWidget {
  const _ListHead({required this.showGrade});

  final bool showGrade;

  @override
  Widget build(BuildContext context) {
    final style = AppText.caption12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: AppDataTable.headerHeight,
          child: Row(
            children: [
              SizedBox(
                width: _rankWidth,
                child: Text('名次', style: style),
              ),
              const SizedBox(width: _avatarSize + AppSpace.s12),
              Expanded(flex: 4, child: Text('学生', style: style)),
              const SizedBox(width: _gap),
              Expanded(flex: 3, child: Text('校区', style: style)),
              const SizedBox(width: _gap),
              SizedBox(
                width: _scoreWidth,
                child: Text('成绩', textAlign: TextAlign.right, style: style),
              ),
              if (showGrade) ...[
                const SizedBox(width: _gap),
                SizedBox(
                  width: _gradeWidth,
                  child: Text('档位', textAlign: TextAlign.right, style: style),
                ),
              ],
              const SizedBox(width: _chevronWidth),
            ],
          ),
        ),
        const AppRule(),
      ],
    );
  }
}

class _StudentRow extends StatelessWidget {
  const _StudentRow({
    required this.row,
    required this.subjectName,
    required this.onTap,
  });

  final ScoreQueryRow row;
  final String subjectName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rank = rowRanking(row, subjectName);
    final score = rowScore(row, subjectName);
    final grade = subjectName.isEmpty
        ? ''
        : row.subjectNamed(subjectName)?.grade ?? '';
    final organizationRank = row.organizationRanking;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPressable(
          onTap: onTap,
          semanticLabel: '查看${row.studentName}的成绩报告',
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
              child: Row(
                children: [
                  SizedBox(
                    width: _rankWidth,
                    child: Text(
                      rank == null ? '—' : '$rank',
                      style: AppText.number(
                        size: 14,
                        color: rank == null
                            ? AppColors.textTertiary
                            : AppColors.ink,
                      ),
                    ),
                  ),
                  AppAvatar(
                    name: row.studentName,
                    url: row.avatarUrl,
                    size: _avatarSize,
                  ),
                  const SizedBox(width: AppSpace.s12),
                  Expanded(
                    flex: 4,
                    child: _TwoLines(
                      title: row.studentName,
                      caption: row.admissionNo.isEmpty
                          ? ''
                          : '准考证号 ${row.admissionNo}',
                      strong: true,
                    ),
                  ),
                  const SizedBox(width: _gap),
                  Expanded(
                    flex: 3,
                    child: _TwoLines(
                      title: row.organizationName,
                      caption: subjectName.isEmpty && organizationRank != null
                          ? '校区第 $organizationRank 名'
                          : '',
                    ),
                  ),
                  const SizedBox(width: _gap),
                  SizedBox(
                    width: _scoreWidth,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: formatScore(score),
                            style: AppText.number(
                              size: 16,
                              color: score == null
                                  ? AppColors.textTertiary
                                  : AppColors.ink,
                            ),
                          ),
                          if (score != null)
                            TextSpan(text: ' 分', style: AppText.caption12),
                        ],
                      ),
                      textAlign: TextAlign.right,
                      maxLines: 1,
                    ),
                  ),
                  if (subjectName.isNotEmpty) ...[
                    const SizedBox(width: _gap),
                    SizedBox(
                      width: _gradeWidth,
                      child: Text(
                        grade.isEmpty ? '—' : '$grade 档',
                        textAlign: TextAlign.right,
                        style: grade.isEmpty
                            ? AppText.body14.copyWith(
                                color: AppColors.textTertiary,
                              )
                            : AppText.body14,
                      ),
                    ),
                  ],
                  const SizedBox(
                    width: _chevronWidth,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.textPlaceholder,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const AppRule(),
      ],
    );
  }
}

class _TwoLines extends StatelessWidget {
  const _TwoLines({
    required this.title,
    required this.caption,
    this.strong = false,
  });

  final String title;
  final String caption;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: strong ? AppText.body14Strong : AppText.body14,
        ),
        if (caption.isNotEmpty)
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption12,
          ),
      ],
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void didUpdateWidget(covariant _SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initial != oldWidget.initial &&
        widget.initial != _controller.text) {
      _controller.text = widget.initial;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppSearchField(
      controller: _controller,
      hint: '搜索姓名 / 准考证号',
      size: AppControlSize.sm,
      onChanged: widget.onChanged,
      onCleared: () => widget.onChanged(''),
    );
  }
}
